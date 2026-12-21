# Collec' 23-151 : fiche du projet

À lire en premier par toute conversation qui reprend le travail sur ce dépôt.
Elle résume l'organisation, les règles décidées avec Mathieu et la façon de travailler.

## Qui, quoi

- **Mathieu** (bucque **Uloz²**), gadzarts de Bordel's, fam's 23-151, promo 211. Prof de maths, débutant en programmation :
  lui expliquer simplement, en français, sans jargon. C'est lui qui lance les mises à jour SQL dans Supabase.
- **Collec' 23-151** : appli web de cartes à collectionner pour un petit cercle autour de la fam's
  (boosters, album, versions, échanges, jeux). Lancée pour le week's fam's de novembre 2026.
- Respecter l'argadz de Bordel's (voir plus bas) : on « fait partie » d'une fam's, P1 n'existe pas (c'est le .onscrit),
  P2 = ancien, P3 = 3e génération… Pas de « période sombre » (fusion 23-151-33) dans les contenus.

## Organisation du travail

- **Une seule conversation modifie le code à un moment donné** (pas de modifications en parallèle).
  Une conversation par chantier (la Collec', Monome Hero, un nouveau jeu…), l'une après l'autre.
- La réflexion sur les nouveaux jeux se fait dans des discussions à part, qui fournissent un récapitulatif (ex. `jeux/rythme/CONCEPTION.md`).
- **Ne jamais mettre en ligne un prototype de jeu pour les joueurs** sans son accord : passer par l'état « test » des jeux.
- Toujours `git pull --rebase` avant de pousser. Messages de commit en français.
- Après une mise à jour SQL : donner le fichier à Mathieu (et le texte en ligne s'il est sur téléphone), avec ce qu'il doit voir
  (« Mise à jour n° X installée »). Une mise à jour doit être **relançable sans danger** et ne pas dépendre d'une mise à jour
  non installée (piège déjà rencontré : la n° 12 n'était pas installée ; la n° 19 inclut désormais `_variant`).

## Hébergement

- Site statique sur GitHub Pages : https://uloz23.github.io/collec-23151/ (dépôt `Uloz23/collec-23151`, branche `main`).
  Les déploiements peuvent rester bloqués : vérifier avec `gh run list -R Uloz23/collec-23151`.
- Base **Supabase** (Postgres, RLS, fonctions `security definer`, stockage `medias`, pg_cron, fonction Edge `notifs` pour les notifications).
  Adresse et clé publique dans `config.js`. Les secrets (clé VAPID privée, secret du cron) sont **uniquement dans Supabase**, jamais dans le dépôt.
- Ne jamais demander de mot de passe à Mathieu. Son adresse e-mail est privée : ne pas la transmettre à un service extérieur sans son accord.
- `sw.js` : service worker sans cache pour les fichiers du site (pas besoin de vider le cache), notifications.

## Fichiers

| Fichier | Rôle |
|---|---|
| `index.html` | L'appli des joueurs : connexion par pseudo et code, boosters, album, La fam's (classement, échanges, recherche de version, propositions), onglet Jeux |
| `admin.html` | Administration : joueurs (cadeaux, god packs, test, testeur jeux, droit d'offrir), cartes, import, réglages, propositions, bilan, stats, jeux |
| `carte.js`, `carte.css` | Dessin des cartes, partagé par l'appli, l'admin (aperçu) et le duel. Fabrique `window.CarteRendu(ctx)` |
| `jeux/` | Les jeux (voir `jeux/README.md` pour brancher un jeu) |
| `duel.html`, `jeu/` | Prototype du jeu de cartes (page cachée, mis en pause ; une refonte « plus fun » est envisagée) |
| `maj-N-*.sql` | Mises à jour de la base, dans l'ordre |
| `supabase/functions/notifs` | Envoi des notifications sur téléphone |

## Règles de la collection

- Raretés : gadz, commune, peu-commune, rare, mythique. Versions : normale, brillante, full art (`textless`), dorée,
  et **Maître** (`maitre`, gagnée dans Monome Hero, seulement pour 5 cartes Chant).
- Les boosters sont tirés **côté serveur** (`open_booster`), selon les « slots » des réglages (JSON de l'admin).
  Quand une carte sort en dorée ou en full art, elle est retirée au hasard parmi toutes les cartes (réglage `special_any_card`, `maj-33`) :
  le nombre de dorées et de full art ne change pas, seule la carte qui les porte change.
- **God packs** : au moins une dorée et une full art, communes et peu communes forcément dorées ou full art.
  Ceux qui ont le droit d'offrir (et l'admin) peuvent garantir que le prochain booster d'un joueur sera un god pack, avec un message ou en discrétion.
- **Cartes hors-série** (case dans l'admin) : jamais dans les boosters ni les échanges, section à part dans l'album, hors des totaux.
- **Version Maître** et hors-série : non échangeables, hors du classement des collections.
- Échanges : par groupes de rareté (réglage), dorées et full art libres entre elles, même version obligatoire (réglage).
- Carte dépubliée : invisible et hors classement, mais conservée par ses propriétaires.
- **Compte test** : tout débloqué, invisible des autres, et **sans trace** (rien n'est enregistré ; sa réserve revient à l'identique en repassant en normal).
- **Testeur jeux** : joueur normal qui voit aussi les jeux en état « test ».
- Cartes Gadz : génération Pn (P1 = .onscrit, P2 = Ancien), case Viscrit, plusieurs fam's possibles ; « // » dans un nom force un retour à la ligne.
- Police **Zagots** (`assets/zagots.ttf`) : Ä/ä = Za, Ö/ö = Zi, | = AM stylisé, Ý ou Þ = Pi, § = t transposée, & = é.

## Jeux

- Onglet **« À venir »** (icône ?) qui n'affiche que « Tu verras » tant qu'aucun jeu n'est ouvert à tous ; devient « Jeux » ensuite.
  Les comptes test et testeurs voient les jeux en test.
- États d'un jeu (admin, onglet Jeux) : désactivé, à venir, test, ouvert à tous. **Aucune récompense tant qu'un jeu est en test.**
  Le jour de l'ouverture : « Tout remettre à zéro », puis « Ouvert à tous ».
- **Mode invité** : page publique `jeux/` (lien « Juste jouer aux jeux, sans compte » sur l'écran de connexion). Seulement les jeux ouverts à tous ;
  progression sur l'appareil (`gh_prog`), ni classement, ni chant de la semaine, ni récompense. À la création ou connexion d'un compte,
  l'appli propose de récupérer les déblocages (pas les scores). Dans Monome Hero, l'api invité a `guest: true`.
- Classements, progression et récompenses passent par le socle (`maj-21` et suivantes) ; voir `jeux/README.md`.

### Monome Hero (`jeux/rythme/`)

- Prototype d'origine repris tel quel dans `jeux/rythme/index.html`, chargé dans un cadre par `jeu.js`. Conception : `jeux/rythme/CONCEPTION.md`.
- 5 chants (Bordel's, Chalon's, Boquette, Clun's, Birse), version courte (coupes refaites par Mathieu, fondu de 2 s) et entière,
  facile / normal / difficile, plus « très difficile » (versions entières, pour le chant de la semaine).
- Partitions générées avec les scripts de `jeux/rythme/outils/` (librosa). Pas de notes longues en facile (retirées par le jeu).
- Déblocages : 70 % en version courte ouvre la version entière de la même difficulté, la difficulté suivante (courte et entière),
  et en facile le chant suivant. En état test, tous les chants sont ouverts en courte facile (sans être enregistré).
- Le monôme garde toujours sa tête ; les gadz arrivent en marchant et repartent en se dispersant.
- Récompenses : 1 booster par version réussie à 70 % (30 au total, sans plafond) ; **version Maître** d'une carte Chant quand ses 6 versions sont à 90 % ;
  carte hors-série pour un sans-faute sur les 30 versions (`fc_card` dans les réglages du jeu) ;
  **chant de la semaine** : extrait d'une minute tiré chaque lundi, toujours en très difficile, 80 % = 1 booster, meilleur score = 5 boosters dont un god pack (ex aequo tous gagnants, sans l'afficher).
- **1 VS 1** (défis, `maj-30`) : un joueur en défie un autre (seul le lanceur doit avoir débloqué la version) sur chant / version / difficulté (très difficile possible en version entière si la courte difficile est réussie à 70 %) ; un seul défi à la fois entre deux joueurs.
  48 h pour accepter (sinon rien), puis 48 h pour jouer **un seul essai** chacun (commencé = compté, quitter = 0) ; celui qui n'a pas joué perd.
  Le gagnant reçoit des boosters créés : 1 (courte) ou 3 (entière), égalité 1 chacun, au plus 10 par jour (réglages `defi_court`, `defi_entier`, `defi_daily_cap`).
  Scores adverses cachés jusqu'à la fin ; notifications ; pas de boosters tant que le jeu est en test ; le très difficile en défi ne compte pas pour les classements.
- Menus : Jouer (choix puis Valider), Défis, Chant de la semaine, Classements (chant → version → les 3 difficultés), Ma progression (précision, rang, sans-faute), Réglages.
  Touche retour du téléphone : pause en partie, remonte les menus.
- Pistes : `chant/version/difficulté` (ex. `bordels/court/facile`), `semaine/AAAA-MM-JJ` pour le chant de la semaine.
- Pièges connus : certains téléphones renvoient une latence audio absurde (ignorée) ; Opera GX bloquait sur `navigator.vibrate` (vibrations seulement sur écran tactile).

## Mises à jour SQL

| N° | Fichier | Contenu |
|---|---|---|
| 1 | maj-1-offrir | Droit d'offrir des boosters depuis l'appli |
| 2 | maj-2-voir-albums | Voir l'album des autres |
| 3 | maj-3-compte-test | Comptes test |
| 4 | maj-4-proches | Cartes de proches d'un gadz |
| 5 | maj-5-couleurs | Couleurs des illustrations sans photo |
| 6 | maj-6-cadeau | Booster gratuit entre joueurs |
| 7 | maj-7-reinitialiser | Remise à zéro de comptes |
| 8 | maj-8-echanges | Échanges |
| 9 | maj-9-groupes-echange | Groupes de rareté pour les échanges |
| 10 | maj-10-bilan | Bilan admin |
| 11 | maj-11-stats | Stats admin |
| 12 | maj-12-variantes-rarete | Multiplicateur de versions par rareté |
| 13 | maj-13-propositions | Propositions de cartes |
| 14 | maj-14-notifications | Notifications sur téléphone |
| 15 | maj-15-cartes-masquees | Cartes dépubliées hors classement |
| 16 | maj-16-chercher-version | « Qui a cette version ? » |
| 17 | maj-17-echanges-dorees | Dorées et full art échangeables entre elles |
| 18 | maj-18-viscrits | Case Viscrit |
| 19 | maj-19-god-packs | God packs renforcés, god pack garanti à offrir |
| 20 | maj-20-test-sans-trace | Mode test sans trace |
| 21 | maj-21-jeux | Socle des jeux |
| 22 | maj-22-monome-hero | Réglages de Monome Hero, records de la fam's |
| 23 | maj-23-testeurs-jeux | Testeurs de jeux |
| 24 | maj-24-remise-a-zero-jeu | Remise à zéro d'un jeu |
| 25 | maj-25-recompenses-monome-hero | Récompenses, chant de la semaine, version Maître, hors-série |
| 26 | maj-26-rangs-jeux | Rang dans la fam's par piste |
| 27 | maj-27-bilan-god-packs | Bilan des god packs (admin, Stats) |
| 28 | maj-28-jeux-invites | Liste publique des jeux pour la page invité |
| 29 | maj-29-frequentation-jeux | Fréquentation des jeux (parties par jour et par heure, invités anonymes) |
| 30 | maj-30-defis | Défis entre joueurs (Monome Hero) |
| 31 | maj-31-annonces | Annonces : notification avec un message perso (admin, onglet Joueurs) |
| 32 | maj-32-admin-defis | Suivi des défis 1 VS 1 dans l'admin (onglet Jeux) |
| 33 | maj-33-dorees-toutes-cartes | Dorées et full art tirées parmi toutes les cartes, sans distinction de rareté |
| 34 | maj-34-series | Numéro de série des cartes (colonne `serie`, 1 = première fournée), affiché entouré en Zagots en bas à droite de la carte ; à l'installation, les brouillons passent en série 2 |
| 35 | maj-35-rarissimes | Cartes rarissimes : table `rare_copies` (un exemplaire par ligne : numéro de tirage, qui l'a tirée, date, propriétaire), tirage dans `open_booster` (`rare_rate`, 1/300 par défaut), même carte bloquée `rare_lock_days` jours (30), échanges qui déplacent l'exemplaire, `rare_list()` |
| 36 | maj-36-usinee-garantie | Usinée garantie (`players.rare_next`, `admin_rare_bless`), chance d'usinée plus forte dans un god pack (`rare_god_rate`, 1/20), indice temporaire (`rare_teaser_until`) |

| 37 | maj-37-cadeaux-noel | Noël dans Monome Hero : cadeau lâché par le traîneau, 1 booster s'il est attrapé, 5 par jour (`game_gift_claims`, `game_gift_status`, `game_gift_claim`) ; dates dans les réglages du jeu (`noel_debut`, `noel_fin`, `cadeau_debut`, `cadeau_fin`, `cadeau_jour`) |

| 38 | maj-38-usinee-noel | Semaines événement du chant de la semaine (`weekly_events`) : usinée garantie pour le ou les vainqueurs à la place du god pack, signée du nom de l'événement à l'encre dorée (`rare_copies.tag`, `players.rare_tag`, `rare_tag_left`) |

| 39 | maj-39-noel-testeurs | Aperçu de Noël pour les testeurs jeux avant la date (cadeau sans booster) ; `game_gift_status` renvoie `preview` |

| 40 | maj-40-podium | Chant de la semaine : 2e et 3e récompensés (3 et 2 boosters, réglage `weekly.podium`), colonne `game_weekly.podium` |

| 41 | maj-41-relief-usinees | `cards.photo_relief` : carte de profondeur (blanc = proche) utilisée pour le rendu des usinées ; export zip et import dans l'admin (Import en masse) |

| 42 | maj-42-annonce-8h | Notification du chant de la semaine le lundi vers 8 h (`game_weekly.announced`, `_game_week_announce`, tâche `collec-semaine`) |

| 43 | maj-43-notif-noel | Notification « C'est Noël sur Monome Hero » (une fois) ; plus de notification « Booster offert » pour les cadeaux attrapés en jeu |

La prochaine mise à jour sera la **n° 44**.

## Cartes usinées (nom technique : rarissime)

- Version « usinée » (variante technique `rarissime`) de n'importe quelle carte (variante `rarissime`), plus rare que la dorée : acier noir gravé, calculé en direct à partir de la photo full art (sinon photo normale, sinon le dessin par défaut), logo de la 23-151 frappé en bas, dédicace à l'encre rouge en Zagot's (pseudo de celui qui l'a tirée, « n° X · jj.mm.aa », trait de plume).
- La place de la dédicace est tirée au hasard à partir de l'identifiant de la carte et du numéro d'exemplaire (même endroit sur tous les téléphones), en évitant le centre haut de l'image.
- Rendu dans `carte.js` (`rareArtSVG`, `rareLive` pour la lumière qui suit le doigt, `rareWrite` pour la dédicace qui s'écrit).
- Hors objectif de collection (« variantes sur N »). En duel, même effet que la carte normale.
- Ouverture spéciale (`usinage.js`) : le booster devient un bloc d'acier, le joueur l'usine à la meuleuse (le doigt guide la meuleuse, étincelles, copeaux, sons générés, vibration), le couvercle tombe, le bloc se pose en bas et les cartes en sortent une par une ; l'usinée sort en dernier, chaude et fumante, puis se fait dédicacer.
- Admin : usinée garantie (menu « Offrir » des joueurs), chance en god pack, indice affiché jusqu'à une date.

## Tester

- Appli et jeux : serveur local (`python3 -m http.server`) + Playwright, en remplaçant `supabase.js` par un faux client qui renvoie des données de test.
  Le jeu Monome Hero expose `window.__mhDbg` (grow, shrink, combo, photo…) pour les essais automatiques.
- SQL : Postgres local avec des tables simplifiées, pour vérifier les fonctions avant de les donner à Mathieu.
- Toujours vérifier la syntaxe des scripts (`node --check`) et regarder des captures avant de pousser.

## Idées en attente

- Jeu de cartes (duel) : à repenser pour qu'il soit plus fun.
- Beer pong : idée de jeu à réfléchir.
- Chant de Kin, Siber's, Le facteur polonais : à ajouter à Monome Hero quand Mathieu aura les éléments.
