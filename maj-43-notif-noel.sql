-- ============================================================================
--  Mise à jour n° 43 : annonce de Noël dans Monome Hero
--  1) Envoie une notification à tous les joueurs (une seule fois, même si on relance).
--  2) Les cadeaux attrapés dans le jeu ne déclenchent plus la notification
--     « Booster offert » (on est en train de jouer, et ça pouvait en faire 5 par jour).
-- ============================================================================

create or replace function public._push_on_gift() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.gifts > old.gifts and not new.is_test and coalesce(new.gift_reason, '') <> 'Cadeau du père Noël' then
    insert into public.push_queue (player_id, kind, title, body)
      values (new.id, 'cadeau', '🎁 Booster offert', coalesce(nullif(new.gift_reason, ''), 'Un booster t''attend dans ta collec''.'));
  end if;
  return new;
end $$;

insert into public.push_queue (player_id, kind, title, body, url)
select id, 'echange', '🎄 C''est Noël sur Monome Hero !',
       'Attrape les cadeaux du père Noël en jouant et gagne des boosters.', './#jeux'
  from public.players
 where not is_test
   and not exists (select 1 from public.push_queue q where q.title = '🎄 C''est Noël sur Monome Hero !');

select 'Mise à jour n° 43 installée : annonce de Noël envoyée' as resultat;
