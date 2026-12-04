# Installation

Testé sur Debian 13. Compte **démo** d'abord — voir [AVERTISSEMENT.md](AVERTISSEMENT.md).

## 1. Ce qu'il te faut

- Un serveur Linux (2 Go de RAM suffisent pour un robot)
- Python 3.11 ou plus
- Un compte **démo** MetaTrader 5 (gratuit, chez MetaQuotes Ltd)
- Wine, uniquement si tu fais tourner MT5 sur le serveur Linux

MetaTrader 5 n'existe qu'en version Windows. Deux montages possibles :

- **MT5 sur ton PC Windows** (le plus simple) : le dossier
  `pont_mt5_windows/` s'en charge. Rien à installer sur le serveur.
- **MT5 sur le serveur, via Wine** : `robot/pont_serveur.py`. Plus de travail,
  mais le robot tourne sans ton PC.

## 2. Installer

```bash
git clone <ce-dépôt> billygold && cd billygold
python3 -m venv .venv && . .venv/bin/activate
pip install requests
cp .env.exemple .env      # puis remplis-le
mkdir -p comptes histo bougies
```

Les réglages de départ sont dans `config/`. Copie-les à la racine du dossier
de travail, le code les cherche à côté de lui :

```bash
cp config/*.json .
```

## 3. Récupérer l'historique des cours

Rien n'est livré avec le dépôt (c'est lourd, et ça se retéléchargeait de toute
façon).

```bash
python3 robot/donnees.py        # or et argent, chez le courtier
python3 robot/donnees_btc.py    # bitcoin, données publiques Binance
```

## 4. Essayer SANS risque

```bash
python3 robot/backtest.py       # résultats sur le passé
python3 robot/papier.py         # suit la stratégie sur un compte fictif
```

C'est l'étape qu'il ne faut pas sauter. Regarde les pertes, pas seulement les
gains : la ligne `dd` est la plus grosse perte traversée.

## 5. Lancer pour de vrai (en démo)

```bash
python3 robot/serveur.py        # tableau de bord sur http://127.0.0.1:8772
```

Pour le laisser tourner en permanence, `billygold.service` est un exemple de
service systemd : adapte `WorkingDirectory` et `ExecStart`, puis
`systemctl enable --now billygold`.

## 6. Plusieurs utilisateurs (facultatif)

`robot/passerelle.py` ajoute des comptes séparés, chacun avec son MT5 et son
robot. C'est la partie la plus liée à l'installation d'origine (systemd, nginx,
notifications iPhone) : attends-toi à devoir l'adapter.

**Il n'y a pas d'abonnement ni de paiement.** Tout compte créé a accès. Le seul
verrou est « bloqué », posé à la main par l'administrateur.
