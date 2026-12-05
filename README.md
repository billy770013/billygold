<p align="center">
  <img src="docs/images/banniere.png" alt="BillyGold : robot de trading sur l'or, l'argent et le bitcoin, avec son laboratoire de tests et son tableau de bord" width="100%">
</p>

<p align="center">
  <img alt="Python 3.11+" src="https://img.shields.io/badge/Python-3.11+-3776AB?style=for-the-badge&logo=python&logoColor=white">
  <img alt="MetaTrader 5" src="https://img.shields.io/badge/MetaTrader-5-0a7cff?style=for-the-badge">
  <img alt="Sans abonnement" src="https://img.shields.io/badge/sans%20abonnement-gratuit-22c55e?style=for-the-badge">
  <a href="LICENSE"><img alt="Licence MIT" src="https://img.shields.io/badge/licence-MIT-f9a829?style=for-the-badge"></a>
</p>

<p align="center">
  <b>BillyGold</b> est un robot de trading sur <b>l'or</b>, <b>l'argent</b> et <b>le bitcoin</b>.<br>
  Il vient avec son laboratoire de tests sur données passées, son compte fictif, et un tableau de bord.<br>
  <b>Deux versions : PC (Windows) et iPhone.</b> Écrit en Python, sans dépendance lourde.
</p>

<p align="center">
  <a href="#lire-avant-tout">À lire avant tout</a> ·
  <a href="#en-bref">En bref</a> ·
  <a href="#tableau-de-bord">Les 2 versions</a> ·
  <a href="#comment-il-decide">Comment il décide</a> ·
  <a href="#garde-fous">Garde-fous</a> ·
  <a href="#demarrer">Démarrer</a> ·
  <a href="#version-pc">Installer</a> ·
  <a href="#dedans">Dedans</a> ·
  <a href="#ta-version">Ta version</a> ·
  <a href="#english">English</a>
</p>

---

<a name="lire-avant-tout"></a>

## ⚠️ À lire avant tout

> [!CAUTION]
> **Ce logiciel passe de vrais ordres de bourse.** Le trading automatique fait perdre de l'argent à la grande majorité de ceux qui s'y essaient, et ce dépôt ne promet **rien**.
>
> Les chiffres de performance que tu liras ici et dans `config/` sont des **mesures sur le passé**. Le passé ne dit rien de demain.
>
> Lis [AVERTISSEMENT.md](AVERTISSEMENT.md) **en entier** avant de lancer quoi que ce soit. N'engage jamais un argent dont tu as besoin.

<a name="en-bref"></a>

## ✨ En bref

- **Trois marchés** : or (XAU/USD), argent (XAG/USD) et bitcoin (BTC/USD).
- **Une équipe, pas une recette** : plusieurs tactiques indépendantes votent, au lieu de tout miser sur une seule idée.
- **Les pertes d'abord** : stop-loss et objectifs en multiples d'ATR, mise à l'équilibre, encaissement partiel, perte maximale par jour, pause automatique pendant les annonces économiques.
- **Un vrai laboratoire** : rejoue une stratégie sur des années, sort rendement, perte maximale, nombre de trades et facteur de profit.
- **Un compte fictif** avant le vrai : `robot/papier.py` suit la stratégie en direct sans toucher au marché.
- **Deux versions** : PC (Windows, deux colonnes) et iPhone (une colonne). Même robot, même page, en français.
- **Sans abonnement, sans paiement, sans télémétrie.** Tout compte créé a accès à tout.

<a name="tableau-de-bord"></a>

## 📊 Les deux versions

Le même robot, la même page, deux mises en page. Ce n'est pas une page de
téléphone affichée en grand : au-delà de 1100 px, le tableau de bord passe en
**deux colonnes** et se sert de la largeur de l'écran.

### 🖥️ Sur PC — deux colonnes, plein écran

<p align="center">
  <img src="docs/images/vue-pc.png" alt="BillyGold sur PC : deux colonnes, cours et compte à gauche avec une grande courbe, position ouverte et derniers trades à droite" width="100%">
</p>

### 📱 Sur iPhone — une colonne

<p align="center">
  <img src="docs/images/vue-iphone.png" alt="BillyGold sur iPhone : une seule colonne, cartes empilées" width="270">
</p>

<p align="center"><i>Chiffres de démonstration. Le tableau de bord affiche le compte que tu branches.</i></p>

D'un coup d'œil, dans les deux cas : le cours en direct, le signal du moment et
sa confiance, le solde, le gain, la **perte maximale traversée**, la courbe, la
position ouverte avec son stop et son objectif, et les derniers trades avec
leur motif de sortie.

### Tu pilotes le robot depuis la page — tout, pas seulement le regarder

| Sur chaque position | Commandes | Sous chaque tactique |
|---|---|---|
| mettre le **stop à l'entrée** | **mettre en pause** / reprendre le robot | lancer un **achat** maintenant |
| **encaisser la moitié** | **sécuriser** les positions en gain | lancer une **vente** maintenant |
| **fermer** la position | **tout fermer** | |

Et les réglages, qui s'appliquent tout de suite :

- **échéance** 30 min / 1 h / 4 h, **mode** équipe ou simple
- **risque par trade** 0,5 / 1 / 2 %, **perte max par jour** 2 / 3 / 5 %
- **pause avant une annonce** 15 / 30 / 60 min
- **encaisser à partir de** X € (0 coupe la règle)
- **heures de trading** (de telle heure à telle heure)
- interrupteurs : robot en marche, pause pendant les annonces, horaires,
  sécuriser les gains, alertes, résumés
- sur un **compte réel**, les quatre plafonds : perte max par trade, perte max
  par jour, lot maximum, part maximum du capital

> [!NOTE]
> Ce sont exactement les commandes de l'app iPhone : les deux versions parlent
> au même robot, par la même API (`POST /api/commande` et `POST /api/reglages`).
> Ce que tu changes d'un côté est pris en compte de l'autre.

> [!WARNING]
> **Fermer tout** et **lancer un trade** demandent une confirmation : ces deux-là
> engagent de l'argent tout de suite. Le tableau de bord ne dit jamais qu'une
> commande a été exécutée tant que le robot ne l'a pas confirmé — s'il ne
> répond pas, il affiche « commande envoyée », pas « fait ».

| | 🖥️ PC (Windows) | 📱 iPhone |
|---|---|---|
| **Le dossier** | `version-pc/` | `version-ios/` |
| **Installation** | `CONSTRUIRE.bat` → `BillyGold.exe` | XcodeGen + Xcode, ou xtool |
| **Mise en page** | deux colonnes, grande courbe | une colonne, cartes empilées |
| **Le robot tourne** | ici | ailleurs : sur ton PC, ou sur un serveur |
| **MetaTrader 5** | sur la même machine | à distance |
| **Il te faut** | Python | un identifiant Apple (gratuit suffit) |

> [!TIP]
> **Pas de serveur en ligne ? Tu n'en as pas besoin.** Lance la version PC avec
> `BG_RESEAU=1` : ton PC devient le serveur, et l'app iPhone s'y connecte par
> le Wi-Fi de la maison. Tout est expliqué dans
> [INSTALLATION.md](INSTALLATION.md).

> [!NOTE]
> **MetaTrader 5 ne tourne que sous Windows.** C'est pour ça que la version PC
> est la plus directe : le robot, le pont MT5 et le tableau de bord sont sur la
> même machine. L'iPhone, lui, affiche un robot qui tourne ailleurs.

<a name="comment-il-decide"></a>

## 🧠 Comment il décide

<table>
<tr><td width="50%" valign="top">

### Le moteur

`robot/moteur.py` · `robot/strategie.py`

Écrits autour d'une idée simple : **réduire les pertes avant de chercher les gains**.

- stop-loss et objectifs en multiples d'**ATR**, pas en points fixes
- **mise à l'équilibre** dès que le trade respire
- **encaissement partiel** pour sécuriser une part
- **perte maximale par jour**, au-delà le robot s'arrête
- **pause automatique** pendant les annonces économiques

</td><td width="50%" valign="top">

### Les équipes

`robot/tactiques.py` · `robot/choisir_equipe.py`

Plutôt qu'une stratégie unique, une **équipe** de tactiques indépendantes qui votent.

Elles sont choisies sur plusieurs années de données, et le résultat est écrit dans `config/equipe.json` avec, pour chaque membre : rendement, perte maximale traversée, facteur de profit.

> Ces chiffres sont des mesures **sur le passé**.

</td></tr>
<tr><td valign="top">

### Le laboratoire

`robot/labo.py` · `robot/optimiseur.py` · `robot/optimise_tf.py`

Cherche les réglages, échéance par échéance et marché par marché.

`robot/backtest.py` rejoue une stratégie et sort rendement, perte maximale, nombre de trades et facteur de profit.

`robot/papier.py` la suit **en direct sur un compte fictif**, sans toucher au marché.

</td><td valign="top">

### Le serveur

`robot/serveur.py` · `robot/passerelle.py`

Le premier sert le tableau de bord d'un compte.

Le second gère **plusieurs utilisateurs**, chacun avec son MT5 et son robot.

**Pas d'abonnement, pas de paiement** : tout compte créé a accès.

</td></tr>
</table>

<a name="garde-fous"></a>

## 🛡️ Les garde-fous

**C'est toi qui décides, mais rien ne se fait tout seul.** Le compte réel est
possible : il n'est jamais le défaut. Chaque verrou se lève à la main, dans un
fichier que tu peux lire.

| Verrou | Où | Par défaut | Pour le lever |
|---|---|---|---|
| Compte réel (or) | formulaire du premier lancement | S'arrête devant un compte réel | Cocher « compte réel », puis confirmer le risque |
| Plafonds en argent | carte « Plafonds » du tableau de bord | 20 €/trade, 50 €/jour, 0,1 lot, 5 % du compte | Les changer dans la carte |
| Compte réel (bitcoin) | `robot/pont_btc.py` | S'arrête devant un compte réel | `COMPTE_REEL_BTC=1` dans l'environnement |
| Risques acceptés | `robot/support.py` | L'avertissement doit être accepté | — |

> [!WARNING]
> Lève-les **dans l'ordre** : backtest, papier, démo, et seulement ensuite le
> réel, avec une somme que tu peux perdre en entier sans que ça change ta vie.
> Le bitcoin bouge beaucoup plus vite que l'or : un réglage qui tenait sur
> XAUUSD ne tient pas forcément sur BTCUSD.

<a name="demarrer"></a>

## 🚀 Démarrer

**Version PC :** double-clic sur `version-pc/LANCER.bat`, puis connecte ton
compte MetaTrader 5 dans la page. C'est tout. Détails dans
**[INSTALLATION.md](INSTALLATION.md)**.

**Pour juger la stratégie avant de lui confier un compte** (facultatif, mais
conseillé) :

```
1.  récupérer l'historique →  python robot/recup_rapide.py
2.  BACKTESTER           →  python robot/backtest.py     (sur le passé)
3.  PAPIER               →  python robot/papier.py       (en direct, argent fictif)
4.  démo, plusieurs semaines
5.  réel seulement ensuite, avec des plafonds
```

> [!TIP]
> Ne saute pas les étapes 2 et 3. Elles ne coûtent rien et elles t'apprendront plus sur la stratégie que n'importe quel tableau de chiffres.

<a name="version-pc"></a>

## 🖥️ Installer

Il te faut **Python** et **MetaTrader 5**, deux programmes gratuits.

1. Ouvre le dossier **`version-pc`** et double-clique **`LANCER.bat`**.
2. Ton navigateur s'ouvre et te demande ton compte **MetaTrader 5** : numéro,
   mot de passe, serveur. Comme dans l'app iPhone.
3. Clique **Connecter mon compte**. Le robot démarre tout seul.

<p align="center"><img src="docs/images/premier-lancement.png" width="560" alt="Premier lancement : connecter son compte MetaTrader 5"></p>

**Aucun fichier à modifier, aucune commande à taper.** Pas encore de compte
démo ? La page explique comment en ouvrir un en six étapes. Tout reste sur ta
machine : le serveur écoute sur `127.0.0.1`, c'est-à-dire toi et personne
d'autre, et ton mot de passe ne quitte jamais ton PC.

Le pas à pas complet, avec les erreurs possibles : **[INSTALLATION.md](INSTALLATION.md)**.

| Fichier | Quand |
|---|---|
| **`LANCER.bat`** | **commence par là** — démarre tout de suite, ne crée aucun exe |
| `LANCER-POUR-IPHONE.bat` | pareil, mais joignable depuis ton iPhone par le Wi-Fi |
| `CONSTRUIRE.bat` | fabrique `BillyGold.exe`, si tu veux une icône à double-cliquer |

> [!NOTE]
> **Pourquoi aucun `.exe` à télécharger ?** Parce qu'un exe téléchargé,
> personne ne peut savoir ce qu'il contient — et les antivirus s'en méfient à
> juste titre. Ici tu lis tout avant de lancer quoi que ce soit, et c'est ta
> machine qui fabrique ton exe, si tu en veux un.
>
> Et si tu en fabriques un : **ton antivirus peut le supprimer tout seul**.
> C'est arrivé pendant nos essais. Les exe PyInstaller sont des faux positifs
> classiques. `LANCER.bat` évite complètement le problème.

Tu peux aussi t'en passer complètement :

```
cd version-pc
python lanceur.py
```

### 📱 Et l'app iPhone

Le code est dans **`version-ios/`**. Il lui faut XcodeGen et Xcode (ou
[xtool](https://github.com/xtool-org/xtool) sous Linux et Windows), et un
identifiant Apple — un compte gratuit suffit pour l'installer sur ton propre
iPhone. Les étapes sont dans [INSTALLATION.md](INSTALLATION.md).

<a name="dedans"></a>

## 📦 Ce qu'il y a dedans

```
BillyGold/
├── version-pc/      🖥️  le robot, le tableau de bord, le pont MT5
│   ├── CONSTRUIRE.bat     fabrique BillyGold.exe sur ta machine
│   ├── lanceur.py         démarre tout et ouvre le navigateur
│   ├── robot/             le moteur, les stratégies, le labo, le serveur
│   ├── web/               le tableau de bord
│   └── config/            réglages de départ et équipes mesurées
│
└── version-ios/     📱  l'app iPhone (SwiftUI)
    ├── App/               les écrans
    ├── Widget/            le widget et l'écran verrouillé
    ├── Partage/           ce que l'app et le widget partagent
    └── project.yml        le projet, pour XcodeGen
```

**Le code des deux versions est là, en entier.** L'app iPhone n'est pas un
robot : c'est une télécommande. Le robot tourne dans `version-pc/`.

### Ce que le dépôt ne contient pas — et ne doit pas contenir

Les données vivantes ont été retirées : **comptes utilisateurs, mots de passe, jetons, identifiants d'appareils, identifiants MT5, journaux**. Le `.gitignore` les tient à l'écart — ne le contourne pas.

L'historique des cours n'est pas livré non plus : il est lourd, et se retélécharge en une commande.

<a name="ta-version"></a>

## 🔧 Fais-en ta version, et repartage-la

**Ce dépôt est fait pour être modifié.** Si tu changes une stratégie, ajoutes
un marché, corriges un bug, traduis l'interface ou branches un autre courtier :
publie-le. Que chacun reprenne le travail des autres plutôt que de recommencer
dans son coin.

**Si tu veux que ça revienne ici :**

```bash
# 1. Fork le dépôt sur GitHub (bouton "Fork", en haut à droite)
git clone https://github.com/TON-NOM/billygold.git
cd billygold
git checkout -b ma-modification

# 2. Modifie, teste sur le PASSÉ et en PAPIER avant de proposer
python robot/backtest.py
python robot/papier.py

# 3. Pousse et ouvre une Pull Request
git push origin ma-modification
```

> [!TIP]
> **Tu travailles avec Claude Code ?** Le fichier [`CLAUDE.md`](CLAUDE.md) lui
> explique tout le projet, les règles de sécurité, et comment t'aider à
> partager ta version. Ouvre simplement le dossier avec Claude Code.

**Si tu préfères garder ta version à part :** fais-le, c'est la licence MIT.
Mets juste un lien vers ce dépôt pour que les gens retrouvent l'original, et
dis clairement ce que tu as changé.

### Ce qui sera accepté volontiers

- des corrections de bugs, avec la façon de reproduire le problème
- une stratégie **avec ses chiffres de backtest** : période testée, rendement,
  perte maximale traversée, nombre de trades, facteur de profit
- un nouveau courtier ou un nouveau marché
- des traductions, de la documentation, des exemples

### Ce qui sera refusé

- **une stratégie sans chiffres**, ou testée sur quelques semaines
- tout ce qui retire les plafonds de perte ou les rend contournables par défaut
- une promesse de gain, dans le code ou dans le texte
- un identifiant, un mot de passe, un jeton, un numéro de compte — même en
  exemple, même commenté

> [!IMPORTANT]
> Une stratégie qui a bien marché sur le passé n'a rien prouvé. Si tu proposes
> la tienne, dis sur quelle période tu l'as testée **et** ce qu'elle a perdu
> dans son pire moment. C'est ce chiffre-là qui intéresse les gens sérieux.

## 📄 Licence

[MIT](LICENSE). Fourni **sans aucune garantie**, et sans aucun conseil en investissement.

---

<a name="english"></a>

## 🇬🇧 English

**BillyGold** is a trading robot for **gold**, **silver** and **bitcoin**, with a backtesting lab, a paper-trading mode and a web dashboard. Written in Python, no heavy dependencies.

> [!CAUTION]
> **This software places real orders.** Automated trading loses money for most people who try it, and this repository promises **nothing**. Every performance figure here is a measurement **of the past**. Read [AVERTISSEMENT.md](AVERTISSEMENT.md) (French) before running anything, and never risk money you need.

- **Risk first**: ATR-based stops and targets, break-even, partial take-profit, daily loss cap, automatic pause during economic news.
- **A team, not a recipe**: independent tactics vote, instead of betting everything on one idea.
- **Safety rails, not walls**: live trading is possible but never the default. The robot stops at a non-demo account unless you tick « compte réel » and confirm the risk in the first-launch form; the bitcoin bridge needs `COMPTE_REEL_BTC=1`; live accounts also carry per-trade, per-day and lot-size caps.
- **No subscription, no payment, no telemetry.**

**Windows build**: double-click `CONSTRUIRE.bat`. It checks Python, installs what it needs and builds `BillyGold.exe` next to it, which serves the dashboard on `http://127.0.0.1:8772`. No prebuilt exe is shipped on purpose — you read the source and build it yourself.

**Fork it and share it back.** Bug fixes, new brokers, new markets, translations are all welcome. A new strategy must come **with its backtest numbers** — tested period, return, maximum drawdown, number of trades, profit factor. Anything that removes the loss caps by default, or promises gains, will be turned down.

Getting started: see [INSTALLATION.md](INSTALLATION.md). Order matters — install, fetch history, **backtest**, **paper-trade**, and only then a demo account.

Interface and documentation are in French.
