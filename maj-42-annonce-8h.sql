-- ============================================================================
--  Mise à jour n° 42 : la notification du nouveau chant de la semaine
--  arrive le lundi vers 8 h (heure de Paris) au lieu de minuit.
--  Le chant change toujours à minuit ; seule l'annonce sur les téléphones attend 8 h.
--  Peut être relancée sans risque.
-- ============================================================================

alter table public.game_weekly add column if not exists announced boolean not null default false;
update public.game_weekly set announced = true where week <= public._week_start();   -- déjà annoncées

create or replace function public._game_week_ensure(p_game text) returns public.game_weekly
language plpgsql security definer set search_path = public as $$
declare g record; w public.game_weekly; pod jsonb; pz jsonb; k int; songs jsonb; levels jsonb; s text; l text; best int; r record; win jsonb; nb int; ng int; nu int; ev jsonb;
begin
  select * into g from public.games where id = p_game;
  if g is null or g.settings->'weekly' is null then return null; end if;
  -- semaines passées pas encore réglées
  for w in select * from public.game_weekly where game = p_game and not settled and week < public._week_start() for update loop
    select max(b.score) into best from public.game_best b join public.players p on p.id = b.player_id
      where b.game = p_game and b.track = w.track and not p.is_test;
    win := '[]'::jsonb;
    ev := g.settings->'weekly_events'->(w.week::text);
    if best is not null and g.status = 'on' then
      nb := coalesce((ev->>'boosters')::int, (g.settings->'weekly'->>'boosters')::int, 5);
      ng := coalesce((ev->>'god')::int, (g.settings->'weekly'->>'god')::int, 1);
      nu := coalesce((ev->>'usinee')::int, 0);
      for r in select p.id, p.pseudo, b.accuracy from public.game_best b join public.players p on p.id = b.player_id
                where b.game = p_game and b.track = w.track and not p.is_test and b.score = best loop
        update public.players set gifts = gifts + nb, god_next = god_next + ng,
          rare_next = rare_next + nu,
          rare_tag = case when nu > 0 then ev->>'name' else rare_tag end,
          rare_tag_left = rare_tag_left + nu,
          gift_reason = g.name || case when nu > 0 then ' : ' || coalesce(ev->>'titre', 'chant de la semaine') || ' gagné ! Une usinée t''attend'
                                       else ' : chant de la semaine gagné !' end
         where id = r.id;
        win := win || jsonb_build_object('pseudo', r.pseudo, 'score', best, 'accuracy', r.accuracy);
      end loop;
    end if;
    -- 2e et 3e places (classement avec ex aequo : 1, 1, 3…) : boosters selon le réglage "podium" (3 puis 2 par défaut)
    pod := '[]'::jsonb;
    if best is not null and g.status = 'on' then
      pz := coalesce(ev->'podium', g.settings->'weekly'->'podium', '[3, 2]'::jsonb);
      for r in select x.* from (
                 select p.id, p.pseudo, b.score, b.accuracy, rank() over (order by b.score desc) as rk
                   from public.game_best b join public.players p on p.id = b.player_id
                  where b.game = p_game and b.track = w.track and not p.is_test) x
                where x.rk between 2 and 3 order by x.rk, x.pseudo loop
        k := coalesce((pz->>(r.rk::int - 2))::int, 0);
        if k > 0 then
          update public.players set gifts = gifts + k,
            gift_reason = g.name || ' : ' || r.rk || 'e du chant de la semaine !' where id = r.id;
        end if;
        pod := pod || jsonb_build_object('pseudo', r.pseudo, 'score', r.score, 'rank', r.rk, 'boosters', k);
      end loop;
    end if;
    update public.game_weekly set settled = true, winners = win, podium = pod where game = p_game and week = w.week;
  end loop;
  select * into w from public.game_weekly where game = p_game and week = public._week_start();
  if w.week is null then
    songs := g.settings->'weekly'->'songs'; levels := g.settings->'weekly'->'levels';
    s := songs->>(floor(random() * jsonb_array_length(songs)))::int;
    l := levels->>(floor(random() * jsonb_array_length(levels)))::int;
    insert into public.game_weekly (week, game, song, pos, level, track)
      values (public._week_start(), p_game, s, round(random()::numeric, 4), l, 'semaine/' || public._week_start()::text)
      on conflict do nothing;
    select * into w from public.game_weekly where game = p_game and week = public._week_start();
    ev := g.settings->'weekly_events'->(w.week::text);
  end if;
  return w;
end $$;
revoke all on function public._game_week_ensure(text) from public, anon, authenticated;

-- Annonce du chant de la semaine, à partir de 8 h le lundi
create or replace function public._game_week_announce(p_game text) returns void
language plpgsql security definer set search_path = public as $$
declare g record; w public.game_weekly; ev jsonb;
begin
  if (now() at time zone 'Europe/Paris') < (public._week_start()::timestamp + interval '8 hours') then return; end if;
  select * into g from public.games where id = p_game;
  select * into w from public.game_weekly where game = p_game and week = public._week_start() for update;
  if w.week is null or w.announced then return; end if;
  update public.game_weekly set announced = true where game = p_game and week = w.week;
  if g.status <> 'on' or to_regclass('public.push_queue') is null then return; end if;
  ev := g.settings->'weekly_events'->(w.week::text);
  execute 'insert into public.push_queue (player_id, kind, title, body) select id, ''echange'', $1, $2 from public.players where not is_test'
    using case when ev is null then '🎵 Nouveau chant de la semaine' else '🎄 ' || coalesce(ev->>'titre', 'Chant de la semaine') end,
          case when coalesce((ev->>'usinee')::int, 0) > 0 then g.name || ' : le meilleur score gagne une usinée !'
               else g.name || ' : à toi de faire le meilleur score !' end;
end $$;
revoke all on function public._game_week_announce(text) from public, anon, authenticated;

-- La tâche de chaque heure (à h 07) règle les semaines puis annonce le chant à partir de 8 h
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'collec-semaine';
    perform cron.schedule('collec-semaine', '7 * * * *',
      $c$select public._game_week_ensure('rythme'); select public._game_week_announce('rythme');$c$);
  end if;
exception when others then null; end $$;

select 'Mise à jour n° 42 installée : chant de la semaine annoncé le lundi vers 8 h' as resultat;
