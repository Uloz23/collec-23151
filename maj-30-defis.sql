-- =====================================================================
--  Collec' 23-151 : mise à jour n° 30
--  Défis entre joueurs dans les jeux (Monome Hero) : un gadz en défie un autre sur une version d'un chant.
--  Le défié a 48 h pour accepter ; ensuite chacun a 48 h pour jouer son unique essai.
--  Le gagnant reçoit des boosters neufs (1 en version courte, 3 en version entière, réglable),
--  au plus 10 boosters de défis par jour et par joueur (réglable). Égalité : 1 booster chacun.
--  Celui qui n'a pas joué à temps perd. Défi refusé ou pas accepté à temps : rien.
--  Un seul défi à la fois entre deux mêmes joueurs (même lancés au même moment l'un contre l'autre).
--  À coller dans Supabase > SQL Editor > New query, puis « Run ». Relançable sans danger.
--  (Nécessite les mises à jour n° 21 et 23 ; la n° 14 pour les notifications.)
-- =====================================================================

create table if not exists public.game_defis (
  id           bigserial primary key,
  game         text not null references public.games(id) on delete cascade,
  from_id      uuid not null references public.players(id) on delete cascade,
  to_id        uuid not null references public.players(id) on delete cascade,
  track        text not null,                 -- chant/version/difficulté, ex. boquette/entier/tres
  boosters     int not null,                  -- en jeu pour le gagnant
  status       text not null default 'attente', -- attente, refuse, expire, encours, fini
  created_at   timestamptz not null default now(),
  accepted_at  timestamptz,
  deadline     timestamptz,                   -- fin du temps pour jouer (48 h après l'acceptation)
  from_started timestamptz, from_at timestamptz, from_score int, from_acc numeric,
  to_started   timestamptz, to_at   timestamptz, to_score   int, to_acc   numeric,
  result       text,                          -- from, to, egal, aucun
  from_gain    int not null default 0,
  to_gain      int not null default 0,
  ended_at     timestamptz
);
create index if not exists game_defis_from on public.game_defis (from_id, status);
create index if not exists game_defis_to on public.game_defis (to_id, status);
alter table public.game_defis enable row level security;
revoke all on public.game_defis from anon, authenticated;

-- Notification sur le téléphone (si les notifications sont installées)
create or replace function public._defi_push(p_player uuid, p_title text, p_body text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if to_regclass('public.push_queue') is not null then
    execute 'insert into public.push_queue (player_id, kind, title, body, url) values ($1, ''defi'', $2, $3, ''./#jeux'')'
      using p_player, p_title, p_body;
  end if;
exception when others then null;
end $$;
revoke all on function public._defi_push(uuid, text, text) from public, anon, authenticated;

-- Nom lisible d'une piste pour les notifications
create or replace function public._defi_label(p_game text, p_track text) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select g.settings->'labels'->>split_part(p_track, '/', 1) from public.games g where g.id = p_game), split_part(p_track, '/', 1))
    || case split_part(p_track, '/', 2) when 'court' then ', version courte' else ', version entière' end
    || case split_part(p_track, '/', 3) when 'tres' then ', très difficile' else ', ' || split_part(p_track, '/', 3) end;
$$;
revoke all on function public._defi_label(text, text) from public, anon, authenticated;

-- Le joueur a-t-il débloqué cette version ? (d'après sa progression dans le jeu)
-- « très difficile » : version entière seulement, quand la version courte en difficile est réussie à 70 %
create or replace function public._defi_ok(p_player uuid, p_game text, p_track text) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare d text := split_part(p_track, '/', 1); v text := split_part(p_track, '/', 2); f text := split_part(p_track, '/', 3); pg jsonb;
begin
  select data into pg from public.game_progress where player_id = p_player and game = p_game;
  if pg is null then return false; end if;
  if f = 'tres' then
    return v = 'entier' and coalesce((pg->'acc'->>(d || '|court|difficile'))::numeric, 0) >= 70;
  end if;
  return (d || '|' || v || '|' || f) = 'bordels|court|facile' or coalesce((pg->'u'->>(d || '|' || v || '|' || f))::boolean, false);
end $$;
revoke all on function public._defi_ok(uuid, text, text) from public, anon, authenticated;

-- Fin d'un défi : résultat, boosters, notifications
create or replace function public._defi_end(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare d public.game_defis; g record; a text; b text; fp boolean; tp boolean; res text; cap int; n int;
        gf int := 0; gt int := 0; lbl text;
begin
  select * into d from public.game_defis where id = p_id for update;
  if d.id is null or d.status <> 'encours' then return; end if;
  select * into g from public.games where id = d.game;
  select pseudo into a from public.players where id = d.from_id;
  select pseudo into b from public.players where id = d.to_id;
  fp := d.from_started is not null; tp := d.to_started is not null;   -- un essai commencé compte (0 s'il n'a pas été terminé)
  res := case when fp and tp then case when coalesce(d.from_score, 0) > coalesce(d.to_score, 0) then 'from'
                                       when coalesce(d.from_score, 0) < coalesce(d.to_score, 0) then 'to' else 'egal' end
              when fp then 'from' when tp then 'to' else 'aucun' end;
  if g.status = 'on' and res <> 'aucun' then
    cap := coalesce((g.settings->>'defi_daily_cap')::int, 10);
    n := case when res = 'egal' then least(1, d.boosters) else d.boosters end;
    -- plafond du jour (heure de Paris) : boosters déjà gagnés en défis aujourd'hui
    if res in ('from', 'egal') then
      gf := greatest(0, least(n, cap - coalesce((select sum(case when x.from_id = d.from_id then x.from_gain else x.to_gain end) from public.game_defis x
              where x.game = d.game and x.status = 'fini' and d.from_id in (x.from_id, x.to_id)
                and (x.ended_at at time zone 'Europe/Paris')::date = (now() at time zone 'Europe/Paris')::date), 0)));
    end if;
    if res in ('to', 'egal') then
      gt := greatest(0, least(n, cap - coalesce((select sum(case when x.from_id = d.to_id then x.from_gain else x.to_gain end) from public.game_defis x
              where x.game = d.game and x.status = 'fini' and d.to_id in (x.from_id, x.to_id)
                and (x.ended_at at time zone 'Europe/Paris')::date = (now() at time zone 'Europe/Paris')::date), 0)));
    end if;
  end if;
  update public.game_defis set status = 'fini', result = res, from_gain = gf, to_gain = gt, ended_at = now(),
    from_score = case when fp then coalesce(from_score, 0) end, to_score = case when tp then coalesce(to_score, 0) end
   where id = p_id;
  if gf > 0 then update public.players set gifts = gifts + gf, gift_reason = 'Défi gagné contre ' || b where id = d.from_id; end if;
  if gt > 0 then update public.players set gifts = gifts + gt, gift_reason = 'Défi gagné contre ' || a where id = d.to_id; end if;
  if res = 'aucun' then return; end if;
  lbl := public._defi_label(d.game, d.track);
  perform public._defi_push(d.from_id,
    case res when 'from' then '⚔ Défi gagné !' when 'to' then '⚔ Défi perdu' else '⚔ Égalité' end,
    case res when 'from' then 'Tu as battu ' || b when 'to' then b || ' t''a battu' else 'Égalité avec ' || b end || ' (' || lbl || ')'
      || case when gf > 0 then ' : +' || gf || ' booster' || case when gf > 1 then 's' else '' end else '' end || '.');
  perform public._defi_push(d.to_id,
    case res when 'to' then '⚔ Défi gagné !' when 'from' then '⚔ Défi perdu' else '⚔ Égalité' end,
    case res when 'to' then 'Tu as battu ' || a when 'from' then a || ' t''a battu' else 'Égalité avec ' || a end || ' (' || lbl || ')'
      || case when gt > 0 then ' : +' || gt || ' booster' || case when gt > 1 then 's' else '' end else '' end || '.');
end $$;
revoke all on function public._defi_end(bigint) from public, anon, authenticated;

-- Fait avancer les défis dont le temps est passé (appelée à chaque consultation et par le minuteur)
create or replace function public._defi_settle() returns void
language plpgsql security definer set search_path = public as $$
declare r record; lim interval := interval '30 minutes';  -- temps maximum pour finir un essai commencé
begin
  update public.game_defis set status = 'expire', ended_at = now()
   where status = 'attente' and created_at < now() - interval '48 hours';
  for r in select id from public.game_defis
            where status = 'encours'
              and (deadline < now()
                   or ((from_at is not null or from_started < now() - lim) and (to_at is not null or to_started < now() - lim))) loop
    perform public._defi_end(r.id);
  end loop;
end $$;
revoke all on function public._defi_settle() from public, anon, authenticated;

-- ---------- Côté joueur ----------
-- Adversaires possibles pour une version : joueurs du jeu qui l'ont débloquée
create or replace function public.game_defi_rivals(p_token uuid, p_game text, p_track text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := public._player(p_token); g record;
begin
  select * into g from public.games where id = p_game;
  perform public._defi_settle();
  return coalesce((select jsonb_agg(jsonb_build_object('pseudo', p.pseudo, 'busy', exists (select 1 from public.game_defis x
           where x.game = p_game and x.status in ('attente', 'encours')
             and ((x.from_id = me and x.to_id = p.id) or (x.from_id = p.id and x.to_id = me)))) order by lower(p.pseudo)) from public.players p
     where p.id <> me and not p.is_test and (g.status = 'on' or p.game_tester)
       and public._defi_ok(p.id, p_game, p_track)), '[]'::jsonb);
end $$;

create or replace function public.game_defi_create(p_token uuid, p_game text, p_track text, p_rival text) returns bigint
language plpgsql security definer set search_path = public as $$
declare me uuid := public._player(p_token); pl record; g record; r record; nb int; nid bigint;
begin
  select * into pl from public.players where id = me;
  select * into g from public.games where id = p_game;
  if pl.is_test then raise exception 'Les comptes test ne peuvent pas lancer de défi.'; end if;
  if g.id is null or not public._game_open(p_game, pl.game_tester) then raise exception 'Ce jeu est fermé.'; end if;
  if p_track !~ '^[a-z]+/(court|entier)/(facile|normal|difficile|tres)$' or p_track ~ '/court/tres$' then raise exception 'Version inconnue.'; end if;
  if not public._defi_ok(me, p_game, p_track) then raise exception 'Tu n''as pas encore débloqué cette version.'; end if;
  select * into r from public.players where lower(pseudo) = lower(btrim(p_rival)) and not is_test;
  if r.id is null or r.id = me then raise exception 'Adversaire introuvable.'; end if;
  if g.status <> 'on' and not r.game_tester then raise exception 'Ce joueur ne voit pas encore le jeu.'; end if;
  if not public._defi_ok(r.id, p_game, p_track) then raise exception 'Ce joueur n''a pas débloqué cette version.'; end if;
  perform public._defi_settle();
  -- verrou sur la paire de joueurs : deux défis lancés au même instant l'un contre l'autre ne passent pas tous les deux
  perform pg_advisory_xact_lock(hashtext('defi:' || p_game || ':' || least(me::text, r.id::text) || ':' || greatest(me::text, r.id::text)));
  if (select count(*) from public.game_defis where from_id = me and status in ('attente', 'encours')) >= 10 then
    raise exception 'Tu as déjà 10 défis en cours : attends qu''ils se terminent.'; end if;
  if exists (select 1 from public.game_defis where game = p_game and status in ('attente', 'encours') and from_id = r.id and to_id = me) then
    raise exception '% t''a déjà lancé un défi : réponds-lui d''abord.', r.pseudo; end if;
  if exists (select 1 from public.game_defis where game = p_game and status in ('attente', 'encours') and from_id = me and to_id = r.id) then
    raise exception 'Un défi est déjà en cours contre %.', r.pseudo; end if;
  nb := case when split_part(p_track, '/', 2) = 'court' then coalesce((g.settings->>'defi_court')::int, 1)
             else coalesce((g.settings->>'defi_entier')::int, 3) end;
  insert into public.game_defis (game, from_id, to_id, track, boosters) values (p_game, me, r.id, p_track, nb) returning id into nid;
  perform public._defi_push(r.id, '⚔ ' || pl.pseudo || ' te défie !',
    public._defi_label(p_game, p_track) || ' : ' || nb || ' booster' || case when nb > 1 then 's' else '' end || ' en jeu. Tu as 48 h pour accepter.');
  return nid;
end $$;

create or replace function public.game_defi_answer(p_token uuid, p_id bigint, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := public._player(p_token); d public.game_defis; b text;
begin
  perform public._defi_settle();
  select * into d from public.game_defis where id = p_id and to_id = me for update;
  if d.id is null or d.status <> 'attente' then raise exception 'Ce défi n''est plus en attente.'; end if;
  select pseudo into b from public.players where id = me;
  if p_accept then
    update public.game_defis set status = 'encours', accepted_at = now(), deadline = now() + interval '48 hours' where id = p_id;
    perform public._defi_push(d.from_id, '⚔ Défi accepté', b || ' relève ton défi (' || public._defi_label(d.game, d.track) || '). Vous avez 48 h pour jouer.');
  else
    update public.game_defis set status = 'refuse', ended_at = now() where id = p_id;
    perform public._defi_push(d.from_id, 'Défi refusé', b || ' a refusé ton défi (' || public._defi_label(d.game, d.track) || ').');
  end if;
end $$;

-- Début de l'essai : il compte dès maintenant (quitter en cours de route = 0)
create or replace function public.game_defi_start(p_token uuid, p_id bigint) returns text
language plpgsql security definer set search_path = public as $$
declare me uuid := public._player(p_token); d public.game_defis;
begin
  perform public._defi_settle();
  select * into d from public.game_defis where id = p_id and me in (from_id, to_id) for update;
  if d.id is null or d.status <> 'encours' then raise exception 'Ce défi est terminé.'; end if;
  if (me = d.from_id and d.from_started is not null) or (me = d.to_id and d.to_started is not null) then raise exception 'Tu as déjà joué ce défi.'; end if;
  if me = d.from_id then update public.game_defis set from_started = now(), from_score = 0 where id = p_id;
  else update public.game_defis set to_started = now(), to_score = 0 where id = p_id; end if;
  return d.track;
end $$;

create or replace function public.game_defi_submit(p_token uuid, p_id bigint, p_score int, p_accuracy numeric) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := public._player(p_token); d public.game_defis; g record; mine timestamptz; other_at timestamptz; other_started timestamptz; a text;
begin
  select * into d from public.game_defis where id = p_id and me in (from_id, to_id) for update;
  if d.id is null or d.status <> 'encours' then raise exception 'Ce défi est terminé.'; end if;
  select * into g from public.games where id = d.game;
  if p_score is null or p_score < 0 or p_score > coalesce((g.settings->>'max_score')::int, 10000000)
     or (p_accuracy is not null and (p_accuracy < 0 or p_accuracy > 100)) then raise exception 'Score invalide.'; end if;
  if me = d.from_id then mine := d.from_started; other_at := d.to_at; other_started := d.to_started;
    if d.from_at is not null then raise exception 'Tu as déjà joué ce défi.'; end if;
  else mine := d.to_started; other_at := d.from_at; other_started := d.from_started;
    if d.to_at is not null then raise exception 'Tu as déjà joué ce défi.'; end if;
  end if;
  if mine is null or mine < now() - interval '30 minutes' then raise exception 'Essai trop ancien : il compte pour 0.'; end if;
  if me = d.from_id then update public.game_defis set from_score = p_score, from_acc = p_accuracy, from_at = now() where id = p_id;
  else update public.game_defis set to_score = p_score, to_acc = p_accuracy, to_at = now() where id = p_id; end if;
  if other_at is not null or other_started < now() - interval '30 minutes' then
    perform public._defi_end(p_id);
  elsif other_started is null then
    select pseudo into a from public.players where id = me;
    perform public._defi_push(case when me = d.from_id then d.to_id else d.from_id end, '⚔ À toi de jouer',
      a || ' a joué son essai (' || public._defi_label(d.game, d.track) || '). À toi avant la fin du temps !');
  end if;
  select * into d from public.game_defis where id = p_id;
  return jsonb_build_object('status', d.status, 'result', d.result,
    'gain', case when me = d.from_id then d.from_gain else d.to_gain end, 'state', public._state(me));
end $$;

-- Mes défis : en cours, puis les 15 derniers terminés. Le score adverse n'est montré qu'à la fin.
create or replace function public.game_defis(p_token uuid, p_game text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := public._player(p_token);
begin
  perform public._defi_settle();
  return coalesce((select jsonb_agg(x order by x.ord, x.t desc) from (
    select case when d.status in ('attente', 'encours') then 0 else 1 end as ord, coalesce(d.ended_at, d.accepted_at, d.created_at) as t,
      d.id, d.track, d.boosters, d.status, d.result, d.created_at, d.deadline,
      (d.from_id = me) as mine,                                            -- c'est moi qui ai lancé le défi
      (select pseudo from public.players where id = case when d.from_id = me then d.to_id else d.from_id end) as rival,
      case when d.from_id = me then d.from_started is not null else d.to_started is not null end as played,
      case when d.from_id = me then d.to_started is not null else d.from_started is not null end as rival_played,
      case when d.from_id = me then d.from_score else d.to_score end as score,
      case when d.from_id = me then d.from_acc else d.to_acc end as accuracy,
      case when d.status = 'fini' then case when d.from_id = me then d.to_score else d.from_score end end as rival_score,
      case when d.status = 'fini' then case when d.from_id = me then d.to_acc else d.from_acc end end as rival_accuracy,
      case when d.status <> 'fini' then null when d.result = 'egal' then 'egal'
           when d.result = 'aucun' then 'aucun' when (d.result = 'from') = (d.from_id = me) then 'gagne' else 'perdu' end as issue,
      case when d.from_id = me then d.from_gain else d.to_gain end as gain
    from public.game_defis d
    where d.game = p_game and me in (d.from_id, d.to_id)
      and (d.status in ('attente', 'encours') or d.id in (
        select y.id from public.game_defis y where y.game = p_game and me in (y.from_id, y.to_id) and y.status not in ('attente', 'encours')
        order by y.ended_at desc nulls last limit 15))
  ) x), '[]'::jsonb);
end $$;

grant execute on function public.game_defi_rivals(uuid, text, text), public.game_defi_create(uuid, text, text, text),
  public.game_defi_answer(uuid, bigint, boolean), public.game_defi_start(uuid, bigint),
  public.game_defi_submit(uuid, bigint, int, numeric), public.game_defis(uuid, text) to anon, authenticated;

-- Le minuteur de la base fait avancer les défis toutes les 10 minutes (si pg_cron est installé)
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'collec-defis';
    perform cron.schedule('collec-defis', '*/10 * * * *', $c$select public._defi_settle()$c$);
  end if;
exception when others then null; end $$;

select 'Mise à jour n° 30 installée : défis' as resultat;
