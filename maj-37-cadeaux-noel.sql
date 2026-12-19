-- ============================================================================
--  Mise à jour n° 37 : Noël dans Monome Hero
--  Pendant la période de Noël, le traîneau du père Noël passe dans le ciel des
--  chants et lâche un cadeau dans une des 3 colonnes. Le cadeau attrapé donne
--  1 booster. Un essai par chant joué, au plus 5 cadeaux par jour (heure de Paris).
--  Les dates et le plafond se règlent dans l'admin, onglet Jeux, réglages (JSON) :
--    noel_debut / noel_fin     : neige et traîneau (décor de Noël)
--    cadeau_debut / cadeau_fin : cadeaux à attraper (dates incluses)
--    cadeau_jour               : nombre de cadeaux par jour et par joueur
--  Les comptes test voient Noël tout de suite, mais leurs cadeaux ne donnent rien.
--  Peut être relancée sans risque.
-- ============================================================================

create table if not exists public.game_gift_claims (
  id        bigserial primary key,
  player_id uuid not null references public.players(id) on delete cascade,
  game      text not null,
  track     text,
  at        timestamptz not null default now()
);
create index if not exists game_gift_claims_player on public.game_gift_claims (player_id, at);
alter table public.game_gift_claims enable row level security;   -- lu seulement par les fonctions ci-dessous

-- Réglages par défaut (sans écraser ceux déjà changés dans l'admin)
update public.games set settings = jsonb_build_object(
    'noel_debut', '2026-12-21', 'noel_fin', '2027-01-03',
    'cadeau_debut', '2026-12-21', 'cadeau_fin', '2026-12-31', 'cadeau_jour', 5)
  || coalesce(settings, '{}'::jsonb) || jsonb_build_object('version', 'noel26')
 where id = 'rythme';

create or replace function public._gift_info(me uuid, p_game text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare g record; pl record; today date := (now() at time zone 'Europe/Paris')::date; d1 date; d2 date; cap int; n int; act boolean;
begin
  select * into g from public.games where id = p_game;
  select * into pl from public.players where id = me;
  if g.id is null or pl.id is null then return jsonb_build_object('active', false, 'left', 0); end if;
  d1 := coalesce(nullif(g.settings->>'cadeau_debut', ''), '2026-12-21')::date;
  d2 := coalesce(nullif(g.settings->>'cadeau_fin', ''), '2026-12-31')::date;
  cap := coalesce((g.settings->>'cadeau_jour')::int, 5);
  act := pl.is_test or (today between d1 and d2 and (g.status = 'on' or pl.game_tester));
  select count(*) into n from public.game_gift_claims
   where player_id = me and game = p_game and (at at time zone 'Europe/Paris')::date = today;
  return jsonb_build_object('active', act, 'left', case when pl.is_test then cap else greatest(0, cap - n) end,
    'cap', cap, 'test', pl.is_test);
end $$;

-- Combien de cadeaux il me reste aujourd'hui
create or replace function public.game_gift_status(p_token uuid, p_game text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  return public._gift_info(public._player(p_token), p_game);
end $$;

-- Cadeau attrapé : 1 booster (dans la limite du jour)
create or replace function public.game_gift_claim(p_token uuid, p_game text, p_track text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := public._player(p_token); info jsonb; pl record;
begin
  perform pg_advisory_xact_lock(hashtext('gift:' || me::text));
  info := public._gift_info(me, p_game);
  if not (info->>'active')::boolean then raise exception 'Le père Noël est reparti : plus de cadeaux.'; end if;
  select * into pl from public.players where id = me;
  if pl.is_test then return info || jsonb_build_object('ok', true); end if;
  if (info->>'left')::int <= 0 then raise exception 'Tu as déjà attrapé tous les cadeaux du jour.'; end if;
  if exists (select 1 from public.game_gift_claims where player_id = me and at > now() - interval '45 seconds') then
    raise exception 'Un seul cadeau par chant.';
  end if;
  insert into public.game_gift_claims (player_id, game, track) values (me, p_game, left(p_track, 60));
  update public.players set gifts = gifts + 1, gift_reason = 'Cadeau du père Noël' where id = me;
  return public._gift_info(me, p_game) || jsonb_build_object('ok', true, 'state', public._state(me));
end $$;

revoke all on function public._gift_info(uuid, text) from public, anon, authenticated;
grant execute on function public.game_gift_status(uuid, text), public.game_gift_claim(uuid, text, text) to anon, authenticated;

select 'Mise à jour n° 37 installée : cadeaux de Noël dans Monome Hero' as resultat;
