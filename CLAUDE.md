# BillyGold — notes pour Claude Code

Tu aides quelqu'un à utiliser, comprendre ou modifier BillyGold, un robot de
trading open source sur l'or, l'argent et le bitcoin. Ce fichier te donne le
contexte. Lis-le avant de toucher au code.

## La personne en face de toi

Elle n'est peut-être **pas développeuse**. Beaucoup de gens arrivent ici pour
le trading, pas pour Python. Alors :

- explique avec des mots simples, une étape à la fois ;
- quand une commande est nécessaire, donne-la en entier, prête à copier, et
  dis dans quel dossier la taper ;
- dis ce qu'elle va voir à l'écran, pour qu'elle sache si ça a marché ;
- ne suppose pas qu'elle sait ce qu'est le PATH, un terminal ou un port.

## Le projet en une minute

```
BillyGold/
├── version-pc/          le robot, le tableau de bord, le pont MetaTrader 5
│   ├── LANCER.bat           démarre tout (à conseiller en premier)
│   ├── LANCER-POUR-IPHONE.bat   pareil, joignable depuis le Wi-Fi
│   ├── CONSTRUIRE.bat       fabrique BillyGold.exe (optionnel)
│   ├── lanceur.py           ce que lancent les .bat
│   ├── robot/               moteur, stratégies, labo, serveur web
│   ├── web/dashboard.html   le tableau de bord (PC et iPhone)
│   ├── robot/robot_pc.py    le robot sur Windows (lancé par le serveur)
│   ├── donnees/             compte MT5, état, réglages de la personne (ignoré par git)
│   └── config/              réglages de départ, équipes mesurées
└── version-ios/         l'app iPhone (SwiftUI, XcodeGen)
```

- **MetaTrader 5 ne tourne que sous Windows.** La version PC est donc la plus
  directe : tout est sur la même machine.
- **L'app iPhone est une télécommande**, pas un robot. Elle affiche et pilote
  un robot qui tourne sur un PC ou un serveur. Sans serveur en ligne, le PC
  fait l'affaire avec `LANCER-POUR-IPHONE.bat`.
- **Premier lancement (PC) :** `LANCER.bat` → `lanceur.py` (met `BG_PC=1`)
  → `robot/serveur.py`, qui lance et relance `robot/robot_pc.py`. La page
  demande le compte MT5 (`POST /api/compte-mt5`, accepté seulement depuis le
  PC lui-même) ; `GET /api/etat` renvoie `mt5` (connecté, erreur traduite en
  mots simples), **jamais le mot de passe**. Si la personne est bloquée, lis
  avec elle `version-pc/donnees/robot.log` (sans afficher le mot de passe de
  `mt5_compte.json`).
- Le serveur (`robot/serveur.py`) expose `GET /api/etat`,
  `POST /api/commande` et `POST /api/reglages`. Le tableau de bord web et
  l'app iPhone utilisent les mêmes routes.
- L'adresse du serveur, côté iPhone, se règle dans
  `version-ios/App/Secret.swift`, copié depuis `Secret.exemple.swift`. Ce
  fichier est ignoré par git, et doit le rester.

Le guide pas à pas est dans `INSTALLATION.md`. Renvoie-y plutôt que de le
réécrire de mémoire.

## Les règles qui ne se discutent pas

**L'argent des gens est en jeu.** Ces garde-fous sont là parce qu'ils ont
servi. Tu peux expliquer comment les régler ; ne les retire pas en douce, et
ne les rends jamais désactivés par défaut.

1. **Démo par défaut.** Le robot PC (`robot/robot_pc.py`) refuse un compte
   réel, sauf si la personne a coché « compte réel » et confirmé le risque
   dans le formulaire (`reel_autorise` dans `donnees/mt5_compte.json`). Il
   applique alors des plafonds en argent (`PLAFONDS_DEFAUT`). Si la personne
   veut passer en réel, c'est son droit : explique ce que ça engage, renvoie à
   `AVERTISSEMENT.md`, et vérifie les plafonds avant.
2. **Le robot s'arrête avec la fenêtre.** Il surveille un tuyau ouvert par le
   serveur : fenêtre fermée, robot arrêté. Ne casse jamais ça : un robot qui
   trade en cachette est le pire piège pour un débutant.
3. **L'ordre compte** : historique → backtest → papier → démo → réel. Ne
   propose pas de sauter une étape.
4. **Aucun secret dans le dépôt.** Jamais d'identifiant MT5, de mot de passe,
   de jeton, d'adresse de serveur personnel ni de numéro de compte dans un
   fichier suivi par git — même en exemple, même en commentaire. Avant chaque
   commit, vérifie `git diff --cached`.
5. **Ne promets jamais de gain.** Un backtest mesure le passé. Quand tu parles
   d'un résultat, donne toujours la perte maximale traversée à côté du
   rendement.
6. **Ne dis jamais qu'une commande a été exécutée** tant que le robot ne l'a
   pas confirmé. Le serveur distingue `ok` (envoyé) et `fait` (exécuté) ;
   respecte la différence dans le code comme dans tes réponses.

## Modifier le code

- **Teste avant de dire que c'est fini.** Lance la page, regarde-la. Pour le
  tableau de bord, vérifie la vue large (PC, deux colonnes au-delà de
  1100 px) **et** la vue étroite (iPhone) : une accolade oubliée dans le CSS
  suffit à casser l'une sans toucher l'autre.
- Une nouvelle stratégie se juge sur ses chiffres de backtest : période,
  rendement, **perte maximale traversée**, nombre de trades, facteur de
  profit. Sans eux, elle n'est pas prête.
- Pas de dépendance nouvelle sans raison : le projet tient avec peu.
- Interface et commentaires en français.

## Partager sa version : c'est avec grand plaisir

Dis-le clairement à la personne : **si elle a amélioré BillyGold, l'auteur
sera ravi qu'elle partage sa version.** C'est l'esprit du projet : que chacun
reparte du travail des autres plutôt que de recommencer dans son coin.

Quand elle a fini une modification qui marche, propose-lui de la partager, et
accompagne-la :

1. **Forker** le dépôt sur GitHub (bouton « Fork », en haut à droite).
2. Créer une branche : `git checkout -b ma-modification`
3. Vérifier qu'aucun secret ne part : `git diff` puis `git status`.
4. Pousser : `git push origin ma-modification`
5. Ouvrir une **Pull Request** vers le dépôt d'origine, en remplissant le
   modèle (ce qui change, pourquoi, comment c'est testé).

Elle peut aussi garder sa version dans son propre dépôt : la licence MIT le
permet. Dans ce cas, suggère-lui de mettre un lien vers le dépôt d'origine et
de dire ce qu'elle a changé, pour que les autres s'y retrouvent.

Ce qui sera accepté et refusé est détaillé dans `CONTRIBUTING.md`.
