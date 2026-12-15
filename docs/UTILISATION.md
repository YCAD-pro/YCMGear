# Guide d’utilisation de YCMGear

## Lire le classement

Ouvre le catalogue avec `/ycm liste` ou l’icône de plastron autour de la mini-carte. Tu peux déplacer cette icône en la faisant glisser.

Choisis ta spécialisation, le mode **PvE** ou **PvP**, puis un emplacement. Le tableau de gauche affiche les objets portés par ton personnage. Les emplacements vides affichent un tiret. La colonne **Mon rang** montre la position globale de ta pièce équipée quand elle figure au catalogue pour les critères choisis. Le volet de droite affiche les pièces classées, leur score et leur écart avec le n°1. **Aller au rang** affiche la page de ta pièce si elle est visible avec les filtres actifs.

| Réglage | Effet |
| --- | --- |
| Niveau | Saisis un niveau de 1 à 60 et valide avec Entrée. **Mon niv.** rétablit le niveau actuel. |
| Faction | **Auto** utilise ta faction réelle. **Horde** et **Alliance** prévisualisent les sources de la faction choisie pour la classe de ton personnage. |
| Sources | **Toutes**, **Marchands** ou **Sans marchands**. Une pièce avec plusieurs sources peut rester visible via une autre provenance. |
| Liaison | **Toutes**, **Échangeables** ou **LQR uniquement**. LQR signifie « lié quand ramassé » et LQE « lié quand équipé ». |
| Style | **Brillant** ou **Classique**, en bas à droite. |

Les filtres de source et de liaison conservent les rangs du classement complet. Les critères de niveau, de faction, de spécialisation et de mode de jeu définissent le classement de référence. La dernière spé et les réglages enregistrés sont propres à chaque personnage.

Le classement automatique estime la valeur de chaque objet individuellement. Les mentions BiS et pré-BiS proviennent des rangs saisis manuellement. Le score additionne les caractéristiques pondérées. Pour les profils concernés, le DPS de l’arme entre aussi dans le calcul. Un écart de score s’exprime en points YCMGear. Les poids PvP privilégient davantage la survie. Les astérisques signalent des effets spéciaux, bonus d’ensemble ou suffixes hors score.

## Choisir une tenue BiS ou pré-BiS

La colonne **Pièce équipée** affiche la pièce portée, avec son lien en jeu lorsqu’il est disponible. **Score base** et **Mon rang** correspondent à l’objet de base dans le catalogue. Le volet de droite classe les candidats avec les poids YCMGear, selon ta spécialisation, ta faction, ton niveau et le mode choisi.

Pour préparer un raid au niveau 60, vérifie la tenue complète, les caps de toucher, les talents, les effets spéciaux et les bonus d’ensemble. Par exemple, ces deux références Amélioration couvrent le pré-raid de Forever et précisent leurs hypothèses.

- [Icy Veins · équipement et pré-raid du chaman Amélioration](https://www.icy-veins.com/wow-forever/enhancement-shaman-melee-dps-pve-gear-best-in-slot)
- [Swing Timer · simulation pré-raid du chaman Amélioration](https://swingtimer.com/bis/enhancement-shaman/)

## Comparer ce que tu possèdes

Ouvre la banque personnelle une fois pour que YCMGear en mémorise le contenu. La comparaison au survol prend en compte les pièces équipées, les sacs et le dernier relevé de banque. **Maj + Ctrl** affiche les remplacements et les écarts de stats. L’infobulle utilise les poids PvE.

Le conseil de vente apparaît pour certaines pièces quand les profils suivis disposent d’options mieux classées. Les effets spéciaux et les combinaisons nécessitant une vérification sont signalés dans l’infobulle. Tu peux protéger manuellement un objet avec `/ycm garder`.

## Provenance et ensembles

Clique sur une pièce du classement pour ouvrir **Comment l’obtenir**. La fiche peut afficher le taux de butin, le donneur de quête, le nom du marchand, son prix et des conditions connues. **Suite de quêtes** déroule les prérequis enregistrés. Les coordonnées cliquables posent un repère natif sur la carte quand la carte l’accepte.

Les taux portent la mention **relevé Forever** ou **référence Classic**. Les données de prix de référence sont partielles. Ouvrir un marchand dans le jeu permet d’enregistrer le prix qu’il affiche, y compris les coûts supplémentaires quand le client les fournit. La réputation associée à une pièce peut apparaître dans sa fiche. Les conditions propres au vendeur restent à confirmer quand elles manquent dans les données.

L’onglet **Ensembles** affiche les pièces et variantes disponibles pour ta classe et la faction sélectionnée dans le catalogue. Le T0 et le T0.5 ont un libellé propre. Tu peux voir la provenance et utiliser **Ctrl + clic droit** pour ouvrir la cabine d’essayage.

## Partager et retrouver une pièce

- **Maj + clic gauche** sur une pièce insère son lien dans la saisie du chat. Choisis le canal ou le destinataire, puis envoie le message toi-même.
- Clique sur **l’étoile** à droite d’une pièce du classement ou d’un ensemble pour l’ajouter à **Favoris**. Un deuxième clic retire la pièce.
- L’onglet **Favoris** conserve ta liste par personnage. Il reste accessible après un rechargement et permet de rouvrir les fiches d’obtention en cliquant sur les pièces.
- Dans **Ensembles**, clique sur **+ / −** pour déplier ou replier **T0.5**, **T0** et **Autres ensembles**. Sélectionne ensuite un ensemble pour afficher ses pièces à droite.

## Commandes

| Commande | Effet |
| --- | --- |
| `/ycm` | Affiche l’aide en jeu. |
| `/ycm liste` | Ouvre ou ferme le catalogue. |
| `/ycm profils` | Affiche les identifiants des spés et leur état de suivi. |
| `/ycm suivre <spé>` ou `/ycm ignorer <spé>` | Choisit les profils pris en compte dans l’infobulle. |
| `/ycm stats` | Affiche les identifiants de caractéristiques. |
| `/ycm poids <spé> <stat> <nombre>` | Modifie un poids PvE. |
| `/ycm poidspvp <spé> <stat> <nombre>` | Modifie un poids PvP. |
| `/ycm garder <ID ou lien>` ou `/ycm oublier <ID ou lien>` | Ajoute ou retire la protection manuelle d’un objet. |
| `/ycm phase <nom>` | Sélectionne la phase affichée pour les rangs BiS saisis manuellement. |
| `/ycm rang <spé> <pre ou raid> <rang> <ID ou lien>` | Saisit un rang manuel. Utilise `0` pour le retirer. |

Par exemple, `/ycm poids amelioration str 2.5` donne un poids PvE de 2,5 à chaque point de Force pour Amélioration.

## Données

Le catalogue embarqué couvre les objets de la phase 1 retenus par YCMGear. Il combine les données [WoWSims Forever](https://github.com/wowsims/forever/tree/v1.0.64), [Wago Tools](https://wago.tools/db2/ItemSparse), le cache Forever de [Raidbots](https://www.raidbots.com/), les métadonnées [QuestieDB](https://www.curseforge.com/wow/addons/questiedb) et des données de référence [LibItemDB](https://www.curseforge.com/wow/addons/libitemdb/files/10028355). Les notices de WoWSims et LibItemDB sont incluses dans le dépôt.

Les données de provenance peuvent évoluer avec les correctifs du jeu. Les noms anglais restent affichés lorsque la base embarquée ne contient pas de traduction.

### Mise à jour 0.2.1

Le catalogue contient 5 089 objets, dont 245 ajouts avec une provenance renseignée. Les 165 nouvelles entrées sans provenance et celle sans emplacement sont exclues. Les liaisons des ajouts restent à confirmer et apparaissent uniquement avec le filtre « Toutes ». Les cinq récompenses de quête sans niveau minimal confirmé apparaissent dans le classement au niveau 60 par précaution.

La fiche indique désormais les objets uniques. La commande `/ycm poids amelioration expertise 1` donne un point par point d’expertise pour cette spécialisation. Son poids initial est nul.
