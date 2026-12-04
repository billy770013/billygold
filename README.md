# BillyGold

Un robot de trading sur **or**, **argent** et **bitcoin**, avec son laboratoire
de tests sur données passées et un tableau de bord web. Écrit en Python, sans
dépendance lourde : la bibliothèque standard, `requests`, et `MetaTrader5`
côté Windows.

> ⚠️ **Lis [AVERTISSEMENT.md](AVERTISSEMENT.md) avant de lancer quoi que ce
> soit.** Ce logiciel passe de vrais ordres. Le trading automatique fait perdre
> de l'argent, et ce dépôt ne promet rien.

## Ce qu'il y a dedans

| Dossier | Quoi |
|---|---|
| `robot/` | Le moteur, les stratégies, le laboratoire, le serveur |
| `web/` | Tableau de bord et page d'installation iPhone |
| `pont_mt5_windows/` | Le pont vers MetaTrader 5 sur un PC Windows |
| `config/` | Réglages de départ et équipes de stratégies mesurées |

### Le moteur

`robot/moteur.py` et `robot/strategie.py` sont écrits autour d'une idée :
**réduire les pertes avant de chercher les gains**. Stop-loss et objectifs en
multiples d'ATR, mise à l'équilibre, encaissement partiel, perte maximale par
jour, et pause automatique pendant les annonces économiques.

### Les équipes de stratégies

Plutôt qu'une stratégie unique, BillyGold fait tourner une **équipe** : des
tactiques indépendantes (`robot/tactiques.py`) qui votent. Elles sont choisies
par `robot/choisir_equipe.py` sur plusieurs années de données, et le résultat
est dans `config/equipe.json`, avec le rendement, la perte maximale traversée
et le facteur de profit de chaque membre.

Ces chiffres sont des **mesures sur le passé**. Ils ne disent rien de demain.

### Le laboratoire

`robot/labo.py`, `robot/optimiseur.py`, `robot/optimise_tf.py` cherchent les
réglages, échéance par échéance et marché par marché. `robot/backtest.py`
rejoue une stratégie et sort rendement, perte maximale, nombre de trades et
facteur de profit. `robot/papier.py` suit la stratégie en direct sur un compte
fictif, sans toucher au marché.

### Le serveur

`robot/serveur.py` : tableau de bord d'un compte.
`robot/passerelle.py` : plusieurs utilisateurs, chacun avec son MT5 et son
robot. **Pas d'abonnement, pas de paiement** — tout compte créé a accès.

## Garde-fous déjà dans le code

- Le pont MT5 **refuse de tourner** si le compte n'est pas un compte démo
  (`pont_mt5_windows/mt5_pont.py`), et démarre en mode `dry` : il écrit ce
  qu'il ferait sans rien envoyer.
- Le robot bitcoin **refuse tout compte réel** (`robot/pont_btc.py`).
- Le compte réel (`robot/pont_compte.py`) demande une autorisation explicite et
  des plafonds en euros : par trade, par jour, et taille de lot maximale.
- L'avertissement sur les risques doit être accepté avant de brancher un compte
  (`robot/support.py`).

Garde-les. Ils sont là parce qu'ils ont servi.

## Démarrer

Voir [INSTALLATION.md](INSTALLATION.md). En résumé : installer, récupérer
l'historique, **backtester**, **papier**, et seulement ensuite la démo.

## Ce que le dépôt ne contient pas

Les données vivantes ont été retirées, et doivent le rester : comptes
utilisateurs, mots de passe, jetons, identifiants d'appareils, identifiants
MT5, journaux. Le `.gitignore` les tient à l'écart — ne le contourne pas.

L'historique des cours n'est pas livré non plus : il est lourd et se
retélécharge en une commande.

## Licence

MIT, voir [LICENSE](LICENSE). Fourni **sans aucune garantie**.
