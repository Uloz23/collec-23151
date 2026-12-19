-- ============================================================================
--  Mise à jour n° 40 : tout le podium du chant de la semaine est récompensé
--  1er : comme avant (5 boosters dont un god pack, ou l'usinée d'une semaine événement)
--  2e : 3 boosters, 3e : 2 boosters (réglage "podium" de weekly, par défaut [3, 2]).
--  Classement avec ex aequo : deux premiers ex aequo, le suivant est 3e.
--  Peut être relancée sans risque.
-- ============================================================================

alter table public.game_weekly add column if not exists podium jsonb;
update public.games set settings = jsonb_set(settings, '{weekly}',
    jsonb_build_object('podium', '[3, 2]'::jsonb) || (settings->'weekly'))
 where id = 'rythme' and settings->'weekly' is not null;
update public.games set settings = settings || jsonb_build_object('version', 'noel26c') where id = 'rythme';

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
    -- annonce sur les téléphones
    if g.status = 'on' and to_regclass('public.push_queue') is not null then
      execute 'insert into public.push_queue (player_id, kind, title, body) select id, ''echange'', $1, $2 from public.players where not is_test'
        using case when ev is null then '🎵 Nouveau chant de la semaine' else '🎄 ' || coalesce(ev->>'titre', 'Chant de la semaine') end,
              case when coalesce((ev->>'usinee')::int, 0) > 0 then g.name || ' : le meilleur score gagne une usinée !'
                   else g.name || ' : à toi de faire le meilleur score !' end;
    end if;
  end if;
  return w;
end $$;
revoke all on function public._game_week_ensure(text) from public, anon, authenticated;

create or replace function public.game_weekly(p_token uuid, p_game text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := public._player(p_token); w public.game_weekly; last public.game_weekly; ev jsonb;
begin
  w := public._game_week_ensure(p_game);
  if w.week is null then return null; end if;
  select settings->'weekly_events' into ev from public.games where id = p_game;
  select * into last from public.game_weekly where game = p_game and week < w.week order by week desc limit 1;
  return jsonb_build_object(
    'week', w.week, 'song', w.song, 'pos', w.pos, 'level', w.level, 'track', w.track,
    'event', ev->(w.week::text),
    'ends_at', ((w.week + 7)::timestamp at time zone 'Europe/Paris'),
    'board', coalesce((select jsonb_agg(jsonb_build_object('pseudo', p.pseudo, 'score', b.score, 'accuracy', b.accuracy, 'me', p.id = me) order by b.score desc, b.at)
                       from (select * from public.game_best where game = p_game and track = w.track order by score desc, at limit 50) b
                       join public.players p on p.id = b.player_id where not p.is_test), '[]'::jsonb),
    'last', case when last.week is null then null else jsonb_build_object('week', last.week, 'song', last.song, 'level', last.level,
             'event', ev->(last.week::text), 'winners', coalesce(last.winners, '[]'::jsonb), 'podium', coalesce(last.podium, '[]'::jsonb)) end);
end $$;


select 'Mise à jour n° 40 installée : récompenses pour tout le podium du chant de la semaine' as resultat;
