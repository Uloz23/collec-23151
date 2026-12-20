-- ============================================================================
--  Mise à jour n° 41 : carte de profondeur pour les usinées
--  Chaque carte peut recevoir une image « relief » (niveaux de gris, blanc = proche),
--  téléversée depuis l'admin (Import en masse, fichiers nommés 012-relief.png).
--  Les usinées des cartes qui en ont une sont rendues comme un vrai bas-relief.
--  Peut être relancée sans risque.
-- ============================================================================

alter table public.cards add column if not exists photo_relief text;

select 'Mise à jour n° 41 installée : relief des usinées' as resultat;
