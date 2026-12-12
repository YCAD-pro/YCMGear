# YCMGear

YCMGear est un add-on pour **World of Warcraft: Forever** qui compare les pièces d’équipement et indique où les obtenir.

- Consulte un classement par spécialisation, niveau, faction et mode PvE ou PvP.
- Retrouve tes pièces équipées dans le tableau de gauche et compare-les aux suggestions du catalogue à droite.
- Ouvre les fiches de provenance pour trouver un boss, un marchand ou une suite de quêtes.
- Parcours les ensembles du catalogue, dont les T0 et T0.5, et essaie les pièces dans la cabine du jeu.

Le classement automatique donne un **score estimé par pièce**. Le [guide d’utilisation](docs/UTILISATION.md#choisir-une-tenue-bis-ou-pré-bis) indique comment le lire et où consulter des références pré-raid.

## Installation

Clone le dépôt dans le dossier `Interface/AddOns` du client `_forever_`.

```sh
git clone https://github.com/YCAD-pro/YCMGear.git YCMGear
```

Tu peux aussi copier le dossier `YCMGear` depuis une archive. Le jeu doit trouver `Interface/AddOns/YCMGear/YCMGear.toc`. Relance WoW, active YCMGear dans la liste des add-ons, puis clique sur le plastron de la mini-carte ou tape **`/ycm liste`**.

## Démarrage rapide

- **Maj + survol** d’un objet dans le jeu pour comparer ses stats à ton équipement. **Maj + Ctrl + survol** affiche le détail.
- **Clic gauche** sur une ligne du tableau pour ouvrir son classement. Clique ensuite sur une pièce à droite pour voir sa provenance.
- **Ctrl + clic droit** sur une pièce du catalogue pour l’essayer.
- **Maj + clic gauche** insère le lien de la pièce dans le chat. Clique sur l’étoile d’une pièce pour la retrouver dans **Favoris**.
- **Suite de quêtes** déroule les étapes précédentes. Clique sur les coordonnées connues d’un donneur ou d’un marchand pour poser un repère.

Consulte le [guide d’utilisation](docs/UTILISATION.md) pour les commandes, les filtres et les sources de données.
