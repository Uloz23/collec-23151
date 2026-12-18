-- =====================================================================
--  Collec' 23-151 : mise à jour n° 35
--  Cartes RARISSIMES : une version en acier noir gravé, plus rare que la dorée, possible pour toutes les cartes.
--  - Chaque exemplaire est enregistré un par un : qui l'a tiré, son numéro de tirage, la date (la dédicace).
--  - Quand une carte sort en rarissime, elle ne peut plus sortir en rarissime pendant 30 jours, pour personne.
--  - Réglages : "rare_rate" (chance par booster, 1/300 par défaut) et "rare_lock_days" (30).
--  - Elles s'échangent (rarissime contre rarissime, toutes raretés confondues) ; l'exemplaire garde sa dédicace.
--  À coller dans Supabase > SQL Editor > New query, puis « Run ». Relançable sans danger.
--  (Reprend la fonction de la mise à jour n° 33, qui doit être installée.)
-- =====================================================================

-- Les exemplaires rarissimes, un par ligne
create table if not exists public.rare_copies (
  id           bigserial primary key,
  card_id      int not null references public.cards(id) on delete cascade,
  num          int not null,                 -- numéro de tirage de cette carte (1, 2, 3…)
  owner_id     uuid references public.players(id) on delete cascade,  -- qui l'a aujourd'hui
  drawn_by     uuid references public.players(id) on delete set null, -- qui l'a tiré
  drawn_pseudo text not null,                -- son pseudo au moment du tirage (la dédicace)
  drawn_at     timestamptz not null default now(),
  unique (card_id, num)
);
create index if not exists rare_copies_owner on public.rare_copies(owner_id);
alter table public.rare_copies enable row level security;
revoke all on public.rare_copies from anon, authenticated;

-- Au cas où d'anciennes contraintes limiteraient les noms de versions
alter table public.pulls drop constraint if exists pulls_variant_check;
alter table public.trades drop constraint if exists trades_give_variant_check;
alter table public.trades drop constraint if exists trades_want_variant_check;

-- Réglages par défaut (s'ils n'existent pas) ; la rarissime s'échange toutes raretés confondues, comme les dorées
update public.settings set data = data
  || case when data ? 'rare_rate' then '{}'::jsonb else '{"rare_rate": 0.00333}'::jsonb end
  || case when data ? 'rare_lock_days' then '{}'::jsonb else '{"rare_lock_days": 30}'::jsonb end
  || case when jsonb_typeof(data->'trade_free_variants') = 'array' and data->'trade_free_variants' ? 'doree'
           and not data->'trade_free_variants' ? 'rarissime'
          then jsonb_build_object('trade_free_variants', (data->'trade_free_variants') || '["rarissime"]'::jsonb) else '{}'::jsonb end
  where id = 1;

create or replace function public.open_booster(p_token uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare pid uuid := public._player(p_token); s jsonb; sv jsonb; gp jsonb; p record; god boolean; slots jsonb; slot jsonb;
        r text; cid int; v text; taken int[] := '{}'; vars text[] := '{}'; rars text[] := '{}';
        res jsonb := '[]'; is_new boolean; is_newv boolean; i int; n int; nspec int; k int; t text; m int;
        rk int := 0; rnum int; rcopy jsonb;
begin
  perform public._accrue(pid);
  select data into s from public.settings where id = 1;
  select * into p from public.players where id = pid for update;
  if p.stock + p.gifts < 1 then raise exception 'pas_de_booster'; end if;
  -- un god pack garanti passe en premier, sinon le hasard
  god := p.god_next > 0 or random() < (s->>'god_rate')::numeric;
  slots := case when god then s->'god_slots' else s->'slots' end;
  gp := coalesce(s->'god_pack', '{}'::jsonb);
  -- dans un god pack, les probabilités de dorée / full art sont remplacées par celles de "god_pack"
  sv := case when god then s || jsonb_build_object('variants', coalesce(s->'variants', '{}'::jsonb) || coalesce(gp->'variants', '{}'::jsonb)) else s end;

  -- 1. Tirage des cartes et de leurs versions
  for slot in select * from jsonb_array_elements(slots) loop
    r := public._pick(slot);
    select id into cid from public.cards where published and not hors_serie and rarity = r and id <> all(taken) order by random() limit 1;
    if cid is null then select id into cid from public.cards where published and not hors_serie and rarity = r order by random() limit 1; end if;
    if cid is null then select id into cid from public.cards where published and not hors_serie order by random() limit 1; end if;
    r := (select rarity from public.cards where id = cid);
    v := public._variant(sv, r);
    -- Dorée ou full art : la carte est retirée au hasard parmi toutes les cartes, sans distinction de rareté
    if v in ('doree', 'textless') and coalesce((s->>'special_any_card')::boolean, true) then
      select id, rarity into cid, r from public.cards where published and not hors_serie and id <> all(taken) order by random() limit 1;
      if cid is null then select id, rarity into cid, r from public.cards where published and not hors_serie order by random() limit 1; end if;
    end if;
    if god then
      if coalesce(gp->'forced', '[]'::jsonb) ? r and v not in ('doree', 'textless') then v := public._god_special(gp); end if;
      if v = 'normale' then v := 'brillante'; end if;
    end if;
    taken := taken || cid; vars := vars || v; rars := rars || r;
  end loop;
  n := coalesce(array_length(taken, 1), 0);

  -- 2. God pack : minimum garanti de chaque version spéciale ("min" : {"doree": 1, "textless": 1})
  if god and n > 0 then
    for t, m in select key, value::int from jsonb_each_text(
        case when jsonb_typeof(gp->'min') = 'object' then gp->'min'
             else jsonb_build_object('textless', coalesce((gp->>'min')::int, 1)) end)
        order by case key when 'doree' then 0 else 1 end loop
      select count(*) into nspec from unnest(vars) x where x = t;
      while nspec < m loop
        -- on améliore d'abord une carte qui n'est ni dorée ni full art
        select i0 into k from generate_subscripts(vars, 1) i0 where vars[i0] not in ('doree', 'textless') order by random() limit 1;
        -- sinon une carte d'une autre version spéciale déjà au-delà de son minimum
        if k is null then
          select i0 into k from generate_subscripts(vars, 1) i0
           where vars[i0] in ('doree', 'textless') and vars[i0] <> t
             and (select count(*) from unnest(vars) y where y = vars[i0]) > coalesce((gp->'min'->>vars[i0])::int, 0)
           order by random() limit 1;
        end if;
        exit when k is null;
        vars[k] := t;
        nspec := nspec + 1;
      end loop;
    end loop;
  end if;

  -- 3. Rarissime : très rarement, une carte du booster devient un exemplaire rarissime d'une carte tirée
  --    au hasard parmi TOUTES les cartes. Une carte tirée en rarissime ne peut plus sortir en rarissime
  --    pendant "rare_lock_days" jours (30 par défaut), pour personne.
  if n > 0 and random() < coalesce((s->>'rare_rate')::numeric, 1.0 / 300) then
    select c.id, c.rarity into cid, r from public.cards c
     where c.published and not c.hors_serie and c.id <> all(taken)
       and not exists (select 1 from public.rare_copies x where x.card_id = c.id
                        and x.drawn_at > now() - make_interval(days => coalesce((s->>'rare_lock_days')::int, 30)))
     order by random() limit 1;
    if cid is not null then
      -- on remplace de préférence une carte qui n'est ni dorée ni full art
      select i0 into rk from generate_subscripts(vars, 1) i0 order by (vars[i0] in ('doree', 'textless')), random() limit 1;
      taken[rk] := cid; vars[rk] := 'rarissime'; rars[rk] := r;
    end if;
  end if;

  -- 4. Enregistrement
  for i in 1 .. n loop
    cid := taken[i]; v := vars[i];
    is_new  := not exists (select 1 from public.owned where player_id = pid and card_id = cid);
    is_newv := v <> 'normale' and not exists (select 1 from public.owned where player_id = pid and card_id = cid and variant = v);
    -- compte en mode test : on montre le tirage, mais rien n'est enregistré
    if not p.is_test then
      insert into public.owned (player_id, card_id, variant) values (pid, cid, v)
        on conflict (player_id, card_id, variant) do update set count = public.owned.count + 1;
      insert into public.pulls (player_id, card_id, variant, god) values (pid, cid, v, god);
    end if;
    rcopy := null;
    if v = 'rarissime' then
      -- numéro de tirage de cette carte (verrou : deux tirages simultanés n'ont pas le même numéro)
      perform pg_advisory_xact_lock(235151, cid);
      select coalesce(max(num), 0) + 1 into rnum from public.rare_copies where card_id = cid;
      if not p.is_test then
        insert into public.rare_copies (card_id, num, owner_id, drawn_by, drawn_pseudo)
          values (cid, rnum, pid, pid, p.pseudo);
      end if;
      rcopy := jsonb_build_object('num', rnum, 'by', p.pseudo, 'at', now());
    end if;
    res := res || jsonb_build_object('card_id', cid, 'variant', v, 'new_card', is_new, 'new_variant', is_newv, 'copy', rcopy);
  end loop;

  -- les boosters offerts partent en premier
  if p.gifts > 0 then
    update public.players set gifts = gifts - 1,
      gift_reason = case when gifts - 1 < 1 then null else gift_reason end where id = pid;
  else
    update public.players set stock = stock - 1, tick = case when stock >= (s->>'cap')::int then now() else tick end where id = pid;
  end if;
  -- journal des god packs (offert ou tiré au hasard)
  if god then
    insert into public.god_log (player_id, offered, msg) values (pid, p.god_next > 0, case when p.god_next > 0 then p.god_msg end);
  end if;
  -- le god pack garanti est consommé ; son message n'est montré qu'une fois
  if p.god_next > 0 then update public.players set god_next = god_next - 1, god_msg = null where id = pid; end if;
  return jsonb_build_object('god', god, 'god_msg', case when p.god_next > 0 then p.god_msg end,
                            'pulls', res, 'state', public._state(pid));
end $$;

-- Échanges : un exemplaire rarissime change de propriétaire (le plus petit numéro que l'on possède)
create or replace function public.trade_answer(p_token uuid, p_id bigint, p_accept boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := public._player(p_token); x public.trades%rowtype; ga bigint; wa bigint;
begin
  perform public._trades_expire();
  select * into x from public.trades where id = p_id for update;
  if x.id is null or x.to_id <> me then raise exception 'echange_introuvable'; end if;
  if x.status <> 'attente' then raise exception 'echange_termine'; end if;
  if not p_accept then
    update public.trades set status = 'refusee', decided_at = now() where id = x.id;
    return public._state(me);
  end if;
  -- on verrouille les deux collections, puis on vérifie que chacun a toujours sa carte
  perform 1 from public.players where id in (x.from_id, x.to_id) order by id for update;
  if not public._owns(x.from_id, x.give_card, x.give_variant) or not public._owns(x.to_id, x.want_card, x.want_variant) then
    update public.trades set status = 'impossible', decided_at = now() where id = x.id;
    raise exception 'carte_plus_la';
  end if;
  -- la carte de celui qui propose part chez moi
  update public.owned set count = count - 1 where player_id = x.from_id and card_id = x.give_card and variant = x.give_variant;
  insert into public.owned (player_id, card_id, variant) values (x.to_id, x.give_card, x.give_variant)
    on conflict (player_id, card_id, variant) do update set count = public.owned.count + 1;
  -- ma carte part chez lui
  update public.owned set count = count - 1 where player_id = x.to_id and card_id = x.want_card and variant = x.want_variant;
  insert into public.owned (player_id, card_id, variant) values (x.from_id, x.want_card, x.want_variant)
    on conflict (player_id, card_id, variant) do update set count = public.owned.count + 1;
  -- les exemplaires rarissimes suivent (choisis avant de bouger quoi que ce soit)
  ga := case when x.give_variant = 'rarissime' then (select id from public.rare_copies
          where owner_id = x.from_id and card_id = x.give_card order by num limit 1) end;
  wa := case when x.want_variant = 'rarissime' then (select id from public.rare_copies
          where owner_id = x.to_id and card_id = x.want_card order by num limit 1) end;
  if ga is not null then update public.rare_copies set owner_id = x.to_id where id = ga; end if;
  if wa is not null then update public.rare_copies set owner_id = x.from_id where id = wa; end if;
  delete from public.owned where player_id in (x.from_id, x.to_id) and count <= 0;
  update public.trades set status = 'acceptee', decided_at = now() where id = x.id;
  return public._state(me);
end $$;

-- Remise à zéro d'un compte (ou de tous) : ses exemplaires rarissimes disparaissent aussi,
-- ce qui libère leur numéro et le blocage de 30 jours
create or replace function public._rare_on_owned_delete() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.variant = 'rarissime' then
    delete from public.rare_copies where owner_id = old.player_id and card_id = old.card_id;
  end if;
  return old;
end $$;
drop trigger if exists owned_rare_delete on public.owned;
create trigger owned_rare_delete after delete on public.owned for each row execute function public._rare_on_owned_delete();
revoke all on function public._rare_on_owned_delete() from public, anon, authenticated;

-- Tous les exemplaires rarissimes (pour les dédicaces et l'album des autres)
create or replace function public.rare_list() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('card_id', x.card_id, 'num', x.num, 'owner', o.pseudo,
           'by', x.drawn_pseudo, 'at', x.drawn_at) order by x.card_id, x.num), '[]'::jsonb)
    from public.rare_copies x join public.players o on o.id = x.owner_id
   where not o.is_test;
$$;
grant execute on function public.rare_list() to anon, authenticated;

select 'Mise à jour n° 35 installée : cartes rarissimes' as resultat;
