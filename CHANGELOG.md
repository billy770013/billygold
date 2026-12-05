# Journal des versions

Les dates sont au format jour/mois/année.

## 05/12/2026

### Version PC

- `CONSTRUIRE.bat` fabrique `BillyGold.exe` sur ta machine. Aucun exécutable
  n'est distribué : tu lis le code et tu construis le tien.
- `lanceur.py` démarre le serveur et ouvre le tableau de bord.
- Le serveur trouve maintenant `dashboard.html` dans `web/`. Avant ce
  correctif, le dépôt publié répondait 404 et le tableau de bord était
  inaccessible.

### Le tableau de bord pilote le robot

Il ne faisait que l'afficher. Toutes les commandes de l'app iPhone sont
désormais sur la page :

- par position : stop à l'entrée, encaisser la moitié, fermer
- en général : mettre en pause ou reprendre, sécuriser les gains, tout fermer
- par tactique : lancer un achat ou une vente immédiatement
- réglages : échéance, mode, risque par trade, perte max par jour, pause avant
  annonce, encaissement à partir d'un montant, heures de trading, et les
  interrupteurs
- compte réel : perte max par trade, par jour, lot maximum, part du capital

« Tout fermer » et « lancer un trade » demandent confirmation.

### Mise en page

- Au-delà de 1100 px : deux colonnes, jusqu'à 1560 px de large, grande courbe.
- En dessous : une colonne, inchangée — c'est la page que sert aussi l'app
  iPhone.
- Un message explique quoi faire quand aucune donnée n'est encore arrivée.

### Compte réel

Il était refusé ; il est maintenant possible, jamais par défaut.

- `COMPTE_REEL = False` dans `pont_mt5_windows/mt5_pont.py`
- `COMPTE_REEL_BTC=1` pour le bitcoin
- le mode `dry` et les plafonds en euros restent le point de départ
