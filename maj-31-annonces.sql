-- =====================================================================
--  Collec' 23-151 : mise à jour n° 31
--  Annonces : l'admin envoie une notification avec son propre message à tous les joueurs
--  qui ont activé les notifications (ou seulement aux joueurs cochés).
--  Chaque joueur peut couper les annonces dans ses réglages de notifications.
--  L'onglet Joueurs montre qui a activé les notifications (colonne « Notifs »).
--  À coller dans Supabase > SQL Editor > New query, puis « Run ». Relançable sans danger.
--  (Nécessite la mise à jour n° 14, notifications.)
-- =====================================================================

-- Combien de joueurs et de téléphones recevraient une annonce
create or replace function public.admin_push_audience() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'reserve_admin'; end if;
  return jsonb_build_object(
    'players', (select count(distinct s.player_id) from public.push_subs s join public.players p on p.id = s.player_id
                 where not p.is_test and coalesce((s.prefs->>'annonce')::boolean, true)),
    'phones',  (select count(*) from public.push_subs s join public.players p on p.id = s.player_id
                 where not p.is_test and coalesce((s.prefs->>'annonce')::boolean, true)),
    'ids',     (select coalesce(jsonb_agg(distinct s.player_id), '[]'::jsonb) from public.push_subs s join public.players p on p.id = s.player_id
                 where not p.is_test and coalesce((s.prefs->>'annonce')::boolean, true)));
end $$;

-- Qui a activé les notifications : nombre de téléphones par joueur, et combien reçoivent les annonces
create or replace function public.admin_push_subs() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'reserve_admin'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', player_id, 'phones', n, 'annonces', a)) from (
    select player_id, count(*) as n, count(*) filter (where coalesce((prefs->>'annonce')::boolean, true)) as a
      from public.push_subs group by player_id) x), '[]'::jsonb);
end $$;

-- Envoi : p_ids = null pour tout le monde ; partira dans la minute (réveil des notifications)
create or replace function public.admin_push_announce(p_title text, p_body text, p_url text, p_ids uuid[]) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public.is_admin() then raise exception 'reserve_admin'; end if;
  if coalesce(btrim(p_title), '') = '' or coalesce(btrim(p_body), '') = '' then raise exception 'Il faut un titre et un message.'; end if;
  insert into public.push_queue (player_id, kind, title, body, url)
  select p.id, 'annonce', left(btrim(p_title), 80), left(btrim(p_body), 300),
         case when p_url in ('./', './#jeux', './#fams', './#collec', './#boosters') then p_url else './' end
    from public.players p
   where not p.is_test and exists (select 1 from public.push_subs s where s.player_id = p.id and coalesce((s.prefs->>'annonce')::boolean, true))
     and (p_ids is null or p.id = any(p_ids));
  get diagnostics n = row_count;
  return n;
end $$;

revoke execute on function public.admin_push_subs(), public.admin_push_audience(), public.admin_push_announce(text, text, text, uuid[]) from public, anon;
grant execute on function public.admin_push_subs(), public.admin_push_audience(), public.admin_push_announce(text, text, text, uuid[]) to authenticated;

select 'Mise à jour n° 31 installée : annonces' as resultat;
