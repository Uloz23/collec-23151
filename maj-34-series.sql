-- Mise à jour n° 34 : numéro de série des cartes (1 = première fournée, 2 = deuxième…)
-- Le numéro s'affiche entouré, en Zagots, dans le coin bas de chaque carte.
-- À la première installation : les cartes déjà publiées restent en série 1,
-- les brouillons (hors hors-série) passent en série 2 : c'est la nouvelle fournée.
-- Peut être relancé sans risque.

do $$
begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'cards' and column_name = 'serie') then
    alter table public.cards add column serie smallint not null default 1;
    update public.cards set serie = 2 where not published and not hors_serie;
  end if;
end $$;

alter table public.cards drop constraint if exists cards_serie_ok;
alter table public.cards add constraint cards_serie_ok check (serie between 1 and 99);

select 'Mise à jour n° 34 installée : séries des cartes ('
  || (select count(*) from public.cards where serie = 1) || ' en série 1, '
  || (select count(*) from public.cards where serie = 2) || ' en série 2)' as resultat;
