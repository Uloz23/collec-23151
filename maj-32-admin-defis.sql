-- =====================================================================
--  Collec' 23-151 : mise à jour n° 32
--  Admin : suivi des défis 1 VS 1 (onglet Jeux, sous la fréquentation).
--  À coller dans Supabase > SQL Editor > New query, puis « Run ». Relançable sans danger.
--  (Nécessite la mise à jour n° 30, défis.)
-- =====================================================================

create or replace function public.admin_defis(p_game text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'reserve_admin'; end if;
  perform public._defi_settle();
  return jsonb_build_object(
    'total',     (select count(*) from public.game_defis where game = p_game),
    'en_cours',  (select count(*) from public.game_defis where game = p_game and status in ('attente', 'encours')),
    'joues',     (select count(*) from public.game_defis where game = p_game and status = 'fini'),
    'refuses',   (select count(*) from public.game_defis where game = p_game and status in ('refuse', 'expire')),
    'boosters',  (select coalesce(sum(from_gain + to_gain), 0) from public.game_defis where game = p_game),
    'joueurs',   (select count(distinct x) from public.game_defis, lateral (values (from_id), (to_id)) v(x) where game = p_game),
    'liste', coalesce((select jsonb_agg(r order by r.t desc) from (
      select d.id, coalesce(d.ended_at, d.accepted_at, d.created_at) as t, d.created_at, d.deadline, d.ended_at,
             a.pseudo as de, b.pseudo as contre, d.track, d.boosters, d.status, d.result,
             d.from_started is not null as de_joue, d.to_started is not null as contre_joue,
             d.from_score as de_score, d.from_acc as de_acc, d.to_score as contre_score, d.to_acc as contre_acc,
             d.from_gain as de_gain, d.to_gain as contre_gain
        from public.game_defis d join public.players a on a.id = d.from_id join public.players b on b.id = d.to_id
       where d.game = p_game order by coalesce(d.ended_at, d.accepted_at, d.created_at) desc limit 80) r), '[]'::jsonb));
end $$;
revoke execute on function public.admin_defis(text) from public, anon;
grant execute on function public.admin_defis(text) to authenticated;

select 'Mise à jour n° 32 installée : suivi des défis' as resultat;
