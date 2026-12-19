-- ============================================================================
--  Mise à jour n° 38 : usinée pour le chant de la semaine de Noël
--  Certaines semaines sont des « événements » (réglage weekly_events du jeu).
--  Le ou les vainqueurs (ex aequo compris) gagnent une usinée garantie, à la place
--  du god pack, en plus des 5 boosters. La première usinée qu'ils tirent ensuite
--  porte la signature de l'événement (ex. « Noël 26 »), à l'encre dorée.
--  Réglage dans l'admin, onglet Jeux, réglages (JSON), par exemple :
--    "weekly_events": {"2026-12-21": {"name": "Noël 26", "titre": "Chant de Noël", "usinee": 1, "god": 0}}
--  (la clé est le lundi de la semaine)
--  Peut être relancée sans risque.
-- ============================================================================

alter table public.rare_copies add column if not exists tag text;
alter table public.players add column if not exists rare_tag text;
alter table public.players add column if not exists rare_tag_left int not null default 0;

-- Semaine de Noël par défaut (sans écraser un réglage déjà fait)
update public.games set settings = settings || jsonb_build_object('weekly_events',
    jsonb_build_object('2026-12-21', jsonb_build_object('name', 'Noël 26', 'titre', 'Chant de Noël', 'usinee', 1, 'god', 0))
    || coalesce(settings->'weekly_events', '{}'::jsonb))
 where id = 'rythme';
update public.games set settings = settings || jsonb_build_object('version', 'noel26b') where id = 'rythme';

-- Une usinée tirée par un joueur qui a une signature en attente la reçoit
create or replace function public._rare_tag() returns trigger
language plpgsql security definer set search_path = public as $$
declare p record;
begin
  select rare_tag, rare_tag_left into p from public.players where id = new.owner_id for update;
  if coalesce(p.rare_tag_left, 0) > 0 and new.tag is null then
    new.tag := p.rare_tag;
    update public.players set rare_tag_left = rare_tag_left - 1,
      rare_tag = case when rare_tag_left - 1 > 0 then rare_tag end where id = new.owner_id;
  end if;
  return new;
end $$;
drop trigger if exists rare_copies_tag on public.rare_copies;
create trigger rare_copies_tag before insert on public.rare_copies for each row execute function public._rare_tag();

-- Réglement des semaines : comme avant, avec les semaines événement
create or replace function public._game_week_ensure(p_game text) returns public.game_weekly
language plpgsql security definer set search_path = public as $$
declare g record; w public.game_weekly; songs jsonb; levels jsonb; s text; l text; best int; r record; win jsonb; nb int; ng int; nu int; ev jsonb;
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
    update public.game_weekly set settled = true, winners = win where game = p_game and week = w.week;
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

-- L'écran « Chant de la semaine » reçoit aussi l'événement de la semaine (et de la précédente)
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
             'event', ev->(last.week::text), 'winners', coalesce(last.winners, '[]'::jsonb)) end);
end $$;

-- La liste des usinées donne aussi leur signature
create or replace function public.rare_list() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('card_id', x.card_id, 'num', x.num, 'owner', o.pseudo,
           'by', x.drawn_pseudo, 'at', x.drawn_at, 'tag', x.tag) order by x.card_id, x.num), '[]'::jsonb)
    from public.rare_copies x join public.players o on o.id = x.owner_id
   where not o.is_test;
$$;
grant execute on function public.rare_list() to anon, authenticated;

select 'Mise à jour n° 38 installée : usinée du chant de Noël' as resultat;
