-- ============================================================================
--  Mise à jour n° 39 : les testeurs jeux voient Noël avant les autres
--  Avant la date de début, un testeur jeux (comme un compte test) voit les décors
--  de Noël, la neige, le traîneau et le cadeau, mais le cadeau ne donne pas de booster.
--  À partir du début de la période, il a les vrais cadeaux comme tout le monde.
--  Peut être relancée sans risque.
-- ============================================================================

create or replace function public._gift_info(me uuid, p_game text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare g record; pl record; today date := (now() at time zone 'Europe/Paris')::date; d1 date; d2 date; cap int; n int; real boolean; prev boolean;
begin
  select * into g from public.games where id = p_game;
  select * into pl from public.players where id = me;
  if g.id is null or pl.id is null then return jsonb_build_object('active', false, 'left', 0); end if;
  d1 := coalesce(nullif(g.settings->>'cadeau_debut', ''), '2026-12-21')::date;
  d2 := coalesce(nullif(g.settings->>'cadeau_fin', ''), '2026-12-31')::date;
  cap := coalesce((g.settings->>'cadeau_jour')::int, 5);
  real := not pl.is_test and today between d1 and d2 and (g.status = 'on' or pl.game_tester);
  prev := pl.is_test or (pl.game_tester and today < d1);   -- aperçu : on voit tout, sans booster
  select count(*) into n from public.game_gift_claims
   where player_id = me and game = p_game and (at at time zone 'Europe/Paris')::date = today;
  return jsonb_build_object('active', real or prev, 'preview', pl.is_test or pl.game_tester,
    'left', case when real then greatest(0, cap - n) else cap end, 'cap', cap, 'test', not real);
end $$;

create or replace function public.game_gift_claim(p_token uuid, p_game text, p_track text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := public._player(p_token); info jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('gift:' || me::text));
  info := public._gift_info(me, p_game);
  if not (info->>'active')::boolean then raise exception 'Le père Noël est reparti : plus de cadeaux.'; end if;
  if (info->>'test')::boolean then return info || jsonb_build_object('ok', true); end if;
  if (info->>'left')::int <= 0 then raise exception 'Tu as déjà attrapé tous les cadeaux du jour.'; end if;
  if exists (select 1 from public.game_gift_claims where player_id = me and at > now() - interval '45 seconds') then
    raise exception 'Un seul cadeau par chant.';
  end if;
  insert into public.game_gift_claims (player_id, game, track) values (me, p_game, left(p_track, 60));
  update public.players set gifts = gifts + 1, gift_reason = 'Cadeau du père Noël' where id = me;
  return public._gift_info(me, p_game) || jsonb_build_object('ok', true, 'state', public._state(me));
end $$;

revoke all on function public._gift_info(uuid, text) from public, anon, authenticated;
grant execute on function public.game_gift_claim(uuid, text, text) to anon, authenticated;

select 'Mise à jour n° 39 installée : aperçu de Noël pour les testeurs jeux' as resultat;
