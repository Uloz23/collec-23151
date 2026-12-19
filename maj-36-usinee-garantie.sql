-- =====================================================================
--  Collec' 23-151 : mise à jour n° 36
--  Usinée garantie (comme le god pack garanti) : l'admin peut faire en sorte que le prochain booster
--  d'un joueur contienne une usinée. Plus de chances d'usinée dans un god pack ("rare_god_rate").
--  Et un indice temporaire affiché aux joueurs ("rare_teaser_until").
--  À coller dans Supabase > SQL Editor > New query, puis « Run ». Relançable sans danger.
--  (Nécessite la mise à jour n° 35.)
-- =====================================================================

alter table public.players add column if not exists rare_next int not null default 0;

-- Dans un god pack, la chance d'usinée monte à 1 sur 20 (modifiable dans l'admin)
update public.settings set data = data || '{"rare_god_rate": 0.05}'::jsonb where id = 1 and not (data ? 'rare_god_rate');

-- Indice affiché sur la page des boosters pendant 14 jours (modifiable dans l'admin)
update public.settings set data = data || jsonb_build_object('rare_teaser_until', to_char((now() + interval '14 days') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'))
  where id = 1 and not (data ? 'rare_teaser_until');

-- L'admin garantit une usinée dans les N prochains boosters des joueurs choisis (sans les prévenir)
create or replace function public.admin_rare_bless(p_ids uuid[], p_count int) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public.is_admin() then raise exception 'reserve_admin'; end if;
  if p_count < 1 or p_count > 20 then raise exception 'nombre_invalide'; end if;
  update public.players set rare_next = rare_next + p_count where p_ids is null or id = any(p_ids);
  get diagnostics n = row_count; return n;
end $$;
revoke execute on function public.admin_rare_bless(uuid[], int) from public, anon;
grant execute on function public.admin_rare_bless(uuid[], int) to authenticated;

-- Mode test : l'usinée garantie est mise de côté comme le god pack garanti
create or replace function public._test_save() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.is_test and not old.is_test then
    new.test_saved := jsonb_build_object('stock', old.stock, 'gifts', old.gifts, 'gift_reason', old.gift_reason,
                                         'tick', old.tick, 'god_next', old.god_next, 'god_msg', old.god_msg, 'rare_next', old.rare_next);
  elsif old.is_test and not new.is_test and old.test_saved is not null then
    new.stock := (old.test_saved->>'stock')::int;
    new.gifts := (old.test_saved->>'gifts')::int;
    new.gift_reason := old.test_saved->>'gift_reason';
    new.tick := (old.test_saved->>'tick')::timestamptz;
    new.god_next := coalesce((old.test_saved->>'god_next')::int, 0);
    new.god_msg := old.test_saved->>'god_msg';
    new.rare_next := coalesce((old.test_saved->>'rare_next')::int, 0);
    new.test_saved := null;
  end if;
  return new;
end $$;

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
  -- dans un god pack, la chance d'usinée est plus forte ("rare_god_rate", 1 sur 20 par défaut)
  if n > 0 and (coalesce(p.rare_next, 0) > 0 or random() < case when god then coalesce((s->>'rare_god_rate')::numeric, 0.05)
                                                                  else coalesce((s->>'rare_rate')::numeric, 1.0 / 300) end) then
    select c.id, c.rarity into cid, r from public.cards c
     where c.published and not c.hors_serie and c.id <> all(taken)
       and not exists (select 1 from public.rare_copies x where x.card_id = c.id
                        and x.drawn_at > now() - make_interval(days => coalesce((s->>'rare_lock_days')::int, 30)))
     order by random() limit 1;
    -- usinée garantie : si toutes les cartes sont bloquées, on en prend une quand même
    if cid is null and coalesce(p.rare_next, 0) > 0 then
      select c.id, c.rarity into cid, r from public.cards c where c.published and not c.hors_serie and c.id <> all(taken) order by random() limit 1;
    end if;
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
  -- l'usinée garantie est consommée quand elle est sortie
  if coalesce(p.rare_next, 0) > 0 and 'rarissime' = any(vars) then update public.players set rare_next = rare_next - 1 where id = pid; end if;
  return jsonb_build_object('god', god, 'god_msg', case when p.god_next > 0 then p.god_msg end,
                            'pulls', res, 'state', public._state(pid));
end $$;

select 'Mise à jour n° 36 installée : usinée garantie et indice' as resultat;
