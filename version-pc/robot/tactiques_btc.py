#!/usr/bin/env python3
"""Tactiques PROPRES AU BITCOIN (09/11/2026).

Constat du labo (labo_btc.py) : les tactiques de l'or (sortie à objectif fixe) ne tiennent pas sur le BTC une fois
les vrais coûts comptés. Le BTC gagne surtout pendant de longues tendances qu'un objectif fixe coupe trop tôt.
Ici : PAS d'objectif fixe. On entre avec la tendance, on sort quand la tendance casse (signal de sortie),
avec un stop de protection suiveur (« chandelier », N x ATR sous le plus haut atteint).

Chaque famille renvoie (entrees, sorties) : entrees[i] = +1 achat / -1 vente / 0 ; sorties[i] = True si la position
dans le sens s doit être fermée à la clôture de la bougie i (on lit sorties_achat / sorties_vente)."""
from tactiques import Ind, sma, plus_haut, plus_bas  # mêmes indicateurs de base que l'or
import itertools


def roc(c, n):
    return [0.0 if i < n or c[i - n] == 0 else (c[i] / c[i - n] - 1) * 100 for i in range(len(c))]


def f_tortues(I, n_in, n_out, sens):
    """Cassure du plus haut de n_in bougies -> achat ; sortie sur le plus bas de n_out bougies (et inversement)."""
    c, h, l = I.c, [b["high"] for b in I.b], [b["low"] for b in I.b]
    hi_in, lo_in, hi_out, lo_out = plus_haut(h, n_in), plus_bas(l, n_in), plus_haut(h, n_out), plus_bas(l, n_out)
    N = len(c); ent = [0] * N; sa = [False] * N; sv = [False] * N
    for i in range(N):
        if hi_in[i] and c[i] > hi_in[i]: ent[i] = 1
        elif sens == 2 and lo_in[i] and c[i] < lo_in[i]: ent[i] = -1
        sa[i] = bool(lo_out[i]) and c[i] < lo_out[i]
        sv[i] = bool(hi_out[i]) and c[i] > hi_out[i]
    return ent, sa, sv


def f_tendance_fond(I, n, pente_n, sens):
    """Au-dessus d'une moyenne n qui MONTE (sur pente_n bougies) -> achat ; sortie quand on repasse sous la moyenne."""
    c = I.c; m = sma(c, n); N = len(c); ent = [0] * N; sa = [False] * N; sv = [False] * N
    for i in range(N):
        if i < n + pente_n or not m[i] or not m[i - pente_n]: continue
        monte, baisse = m[i] > m[i - pente_n], m[i] < m[i - pente_n]
        if c[i] > m[i] and monte: ent[i] = 1
        elif sens == 2 and c[i] < m[i] and baisse: ent[i] = -1
        sa[i] = c[i] < m[i]
        sv[i] = c[i] > m[i]
    return ent, sa, sv


def f_elan(I, n, seuil, filtre_n, sens):
    """Variation sur n bougies > seuil % ET prix au-dessus de la moyenne filtre_n -> achat ; sortie si l'élan devient négatif."""
    c = I.c; r = roc(c, n); m = sma(c, filtre_n); N = len(c); ent = [0] * N; sa = [False] * N; sv = [False] * N
    for i in range(N):
        if not m[i]: continue
        if r[i] > seuil and c[i] > m[i]: ent[i] = 1
        elif sens == 2 and r[i] < -seuil and c[i] < m[i]: ent[i] = -1
        sa[i] = r[i] < 0
        sv[i] = r[i] > 0
    return ent, sa, sv


# nom, fonction, grille de réglages, stops suiveurs (x ATR) testés
# sens : 1 = achats seulement, 2 = achats et ventes
FAMILLES_BTC = {
    "tortues": ("Tortues longues (cassure N / sortie M)", f_tortues,
                list(itertools.product([20, 30, 55, 90], [10, 20, 30], [1, 2])), [3.0, 4.0, 6.0]),
    "tendance_fond": ("Tendance de fond (moyenne qui monte)", f_tendance_fond,
                      list(itertools.product([50, 100, 150, 200], [5, 10, 20], [1, 2])), [3.0, 4.0, 6.0]),
    "elan": ("Élan (variation sur N + filtre de tendance)", f_elan,
             list(itertools.product([10, 20, 30, 60], [0, 5, 10], [50, 100, 200], [1, 2])), [3.0, 4.0, 6.0]),
}
COURTS_BTC = {"tortues": "Tortues longues", "tendance_fond": "Tendance de fond", "elan": "Élan"}
MAGICS_BTC = {"tortues": 771101, "tendance_fond": 771102, "elan": 771103}
