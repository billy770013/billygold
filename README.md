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
  Il vient avec son laboratoire de tests sur données passées, son compte fictif, et un tableau de bord web.<br>
  Écrit en Python, sans dépendance lourde.
</p>

<p align="center">
  <a href="#lire-avant-tout">À lire avant tout</a> ·
  <a href="#en-bref">En bref</a> ·
  <a href="#tableau-de-bord">Tableau de bord</a> ·
  <a href="#comment-il-decide">Comment il décide</a> ·
  <a href="#garde-fous">Garde-fous</a> ·
  <a href="#demarrer">Démarrer</a> ·
  <a href="#dedans">Dedans</a> ·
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
- **Tableau de bord web** et page iPhone, en français.
- **Sans abonnement, sans paiement, sans télémétrie.** Tout compte créé a accès à tout.

<a name="tableau-de-bord"></a>

## 📊 Le tableau de bord

<p align="center">
  <img src="docs/images/tableau-de-bord.png" alt="Tableau de bord BillyGold : cours en direct, signal et confiance, solde et gain, courbe, position ouverte et derniers trades" width="92%">
</p>

<p align="center"><i>Chiffres de démonstration. Le tableau de bord affiche le compte que tu branches.</i></p>

D'un coup d'œil : le cours en direct, le signal du moment et sa confiance, le solde, le gain, la **perte maximale traversée**, la courbe, la position ouverte avec son stop et son objectif, et les derniers trades avec leur motif de sortie.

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

Ils sont dans le code, et ils y sont parce qu'ils ont servi. **Garde-les.**

| Garde-fou | Où | Ce qu'il fait |
|---|---|---|
| Démo obligatoire | `pont_mt5_windows/mt5_pont.py` | **Refuse de tourner** si le compte n'est pas un compte démo. Démarre en mode `dry` : il écrit ce qu'il ferait, sans rien envoyer |
| Bitcoin en démo seule | `robot/pont_btc.py` | **Refuse tout compte réel** |
| Plafonds en euros | `robot/pont_compte.py` | Le compte réel demande une autorisation explicite, puis des plafonds : par trade, par jour, et taille de lot maximale |
| Risques acceptés | `robot/support.py` | L'avertissement doit être accepté avant de brancher un compte |

<a name="demarrer"></a>

## 🚀 Démarrer

Tout est dans **[INSTALLATION.md](INSTALLATION.md)**. L'ordre compte :

```
1.  installer            →  dépendances et réglages
2.  récupérer l'historique →  robot/recup_rapide.py
3.  BACKTESTER           →  robot/backtest.py     (sur le passé)
4.  PAPIER               →  robot/papier.py       (en direct, argent fictif)
5.  démo seulement ensuite
```

> [!TIP]
> Ne saute pas les étapes 3 et 4. Elles ne coûtent rien et elles t'apprendront plus sur la stratégie que n'importe quel tableau de chiffres.

<a name="dedans"></a>

## 📦 Ce qu'il y a dedans

| Dossier | Quoi |
|---|---|
| `robot/` | Le moteur, les stratégies, le laboratoire, le serveur |
| `web/` | Tableau de bord et page d'installation iPhone |
| `pont_mt5_windows/` | Le pont vers MetaTrader 5 sur un PC Windows |
| `config/` | Réglages de départ et équipes de stratégies mesurées |

### Ce que le dépôt ne contient pas — et ne doit pas contenir

Les données vivantes ont été retirées : **comptes utilisateurs, mots de passe, jetons, identifiants d'appareils, identifiants MT5, journaux**. Le `.gitignore` les tient à l'écart — ne le contourne pas.

L'historique des cours n'est pas livré non plus : il est lourd, et se retélécharge en une commande.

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
- **Safety rails in the code**: the MT5 bridge **refuses non-demo accounts** and starts in `dry` mode; the bitcoin bridge refuses live accounts entirely; live accounts require explicit opt-in plus per-trade, per-day and lot-size caps.
- **No subscription, no payment, no telemetry.**

Getting started: see [INSTALLATION.md](INSTALLATION.md). Order matters — install, fetch history, **backtest**, **paper-trade**, and only then a demo account.

Interface and documentation are in French.
