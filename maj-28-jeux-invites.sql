-- =====================================================================
--  Collec' 23-151 : mise à jour n° 28
--  Page Jeux publique, en mode invité : la liste des jeux ouverts à tous, sans compte.
--  (Les invités ne peuvent rien enregistrer : ni score, ni progression, ni récompense.)
--  À coller dans Supabase > SQL Editor > New query, puis « Run ». Relançable sans danger.
--  (Nécessite la mise à jour n° 21.)
-- =====================================================================

create or replace function public.games_public() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'description', description, 'image', image,
           'status', status, 'settings', settings - 'rewards' - 'maitre' - 'fc_card') order by sort, name), '[]'::jsonb)
    from public.games where status in ('soon', 'on');
$$;
grant execute on function public.games_public() to anon, authenticated;

select 'Mise à jour n° 28 installée' as resultat;
