-- =====================================================================
--  Collec' 23-151 : mise à jour n° 29
--  Fréquentation des jeux pour l'admin (onglet « Jeux ») : chaque partie terminée est notée
--  (joueurs avec compte, et invités de façon anonyme), pour voir les parties par jour et par heure.
--  À coller dans Supabase > SQL Editor > New query, puis « Run ». Relançable sans danger.
--  (Nécessite les mises à jour n° 21 et 28.)
-- =====================================================================

create table if not exists public.game_plays (
  id         bigserial primary key,
  game       text not null references public.games(id) on delete cascade,
  player_id  uuid references public.players(id) on delete set null,   -- vide pour un invité
  track      text,
  at         timestamptz not null default now()
);
create index if not exists game_plays_game_at on public.game_plays (game, at);
alter table public.game_plays enable row level security;
revoke all on public.game_plays from anon, authenticated;

-- Une partie d'un joueur avec compte : notée à chaque score envoyé (les comptes test n'envoient rien)
create or replace function public._game_play_log() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.game_plays (game, player_id, track) values (new.game, new.player_id, new.track);
  return new;
end $$;
revoke all on function public._game_play_log() from public, anon, authenticated;
drop trigger if exists game_best_play_log on public.game_best;
create trigger game_best_play_log after insert or update on public.game_best
  for each row execute function public._game_play_log();

-- Une partie d'invité : signal anonyme envoyé par la page Jeux publique
create or replace function public.game_ping(p_game text, p_track text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.games where id = p_game and status = 'on') then return; end if;
  -- garde-fou : au plus 2000 parties d'invités par heure et par jeu
  if (select count(*) from public.game_plays where game = p_game and player_id is null and at > now() - interval '1 hour') >= 2000 then return; end if;
  insert into public.game_plays (game, player_id, track) values (p_game, null, left(p_track, 80));
end $$;
grant execute on function public.game_ping(text, text) to anon, authenticated;

-- Tableau de fréquentation (heure de Paris)
create or replace function public.admin_game_activity(p_game text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Europe/Paris')::date;
begin
  if not public.is_admin() then raise exception 'reserve_admin'; end if;
  return jsonb_build_object(
    'heures', coalesce((select jsonb_agg(jsonb_build_object('jour', j, 'heure', h, 'membres', m, 'invites', i) order by j, h) from (
        select (at at time zone 'Europe/Paris')::date j, extract(hour from at at time zone 'Europe/Paris')::int h,
               count(*) filter (where player_id is not null) m, count(*) filter (where player_id is null) i
          from public.game_plays where game = p_game and at > now() - interval '14 days' group by 1, 2) x), '[]'::jsonb),
    'total', (select count(*) from public.game_plays where game = p_game),
    'total_invites', (select count(*) from public.game_plays where game = p_game and player_id is null),
    'joueurs_jour', (select count(distinct player_id) from public.game_plays where game = p_game and (at at time zone 'Europe/Paris')::date = d),
    'joueurs_semaine', (select count(distinct player_id) from public.game_plays where game = p_game and at > now() - interval '7 days'),
    'joueurs_total', (select count(distinct player_id) from public.game_plays where game = p_game),
    'derniers', coalesce((select jsonb_agg(jsonb_build_object('pseudo', p.pseudo, 'quand', x.at, 'piste', x.track, 'parties', x.n) order by x.at desc) from (
        select distinct on (player_id) player_id, at, track, count(*) over (partition by player_id) n
          from public.game_plays where game = p_game and player_id is not null order by player_id, at desc) x
        join public.players p on p.id = x.player_id), '[]'::jsonb),
    'pistes', coalesce((select jsonb_agg(jsonb_build_object('piste', t, 'parties', n) order by n desc) from (
        select split_part(track, '/', 1) t, count(*) n from public.game_plays where game = p_game group by 1 order by 2 desc limit 10) y), '[]'::jsonb));
end $$;
revoke execute on function public.admin_game_activity(text) from public, anon;
grant execute on function public.admin_game_activity(text) to authenticated;

select 'Mise à jour n° 29 installée' as resultat;
