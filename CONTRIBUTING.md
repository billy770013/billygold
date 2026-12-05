# Contribuer à BillyGold

Merci de passer. Ce dépôt est fait pour être repris, modifié et repartagé.

## Avant d'ouvrir une Pull Request

1. **Teste sur le passé.** `python robot/backtest.py`
2. **Teste en direct sans risque.** `python robot/papier.py`
3. Explique en une phrase *pourquoi* ta modification est une amélioration.

## Proposer une stratégie

Une stratégie n'est recevable qu'avec ses chiffres. Donne, dans la PR :

| | |
|---|---|
| Période testée | du … au … (au moins deux ans) |
| Marché et échéance | XAUUSD / H1, par exemple |
| Rendement | en % |
| **Perte maximale traversée** | en % — **le chiffre le plus important** |
| Nombre de trades | moins de 50, ce n'est pas un résultat |
| Facteur de profit | |

Une courbe qui monte sur six mois ne prouve rien. Ce qui intéresse les gens
sérieux, c'est ce que la stratégie a perdu dans son pire moment.

## Ce qui sera refusé

- une stratégie sans chiffres, ou testée sur quelques semaines
- tout ce qui retire les plafonds de perte, ou les rend contournables par défaut
- une promesse de gain, dans le code comme dans le texte
- un identifiant, un mot de passe, un jeton, un numéro de compte — même en
  exemple, même en commentaire
- du code qui envoie des données ailleurs sans que ce soit écrit en clair

## Style

- du français dans l'interface et les commentaires
- des noms de variables qui se lisent
- pas de dépendance nouvelle sans raison : le projet tient avec peu

## Signaler un bug

Dis ce que tu as fait, ce que tu attendais, ce qui s'est passé, et donne la
version de Python et ton système. Un message d'erreur complet vaut mieux
qu'une capture d'écran.

## Sécurité

Si tu trouves une faille qui expose les comptes ou les clés de quelqu'un,
n'ouvre pas d'issue publique : écris-le en privé au propriétaire du dépôt.
