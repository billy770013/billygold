#!/usr/bin/env python3
"""Simulateur (backtest) : teste la stratégie sur l'historique et mesure les pertes.
AUCUN argent réel. Gestion du risque : stop-loss/take-profit par ATR, risque % par trade,
une seule position, perte max par jour."""
import sys
from donnees import bougies
import strategie as S

CONFIG = {
    "capital": 10000.0,     # capital de départ (démo)
    "risque_pct": 1.0,      # % du capital risqué par trade
    "sl_atr": 2.0,          # stop-loss = 2x ATR
    "tp_atr": 3.0,          # take-profit = 3x ATR  (ratio 1.5)
    "conf_min": 0.50,       # confiance minimale pour entrer
    "perte_max_jour_pct": 3.0,  # on arrête la journée après -3%
    "spread": 0.30,         # coût estimé par trade (points), aller-retour
}

def backtest(bgs, cfg=CONFIG, params=S.PARAMS):
    ind = S.indicateurs(bgs, params)
    capital = cfg["capital"]; pic = capital; dd_max = 0.0
    pos = None  # {sens, entree, sl, tp, taille}
    trades = []
    debut = max(params["ema_l"], params["atr"]) + 2
    jour_ref = None; perte_jour = 0.0
    courbe = []
    for i in range(debut, len(bgs)):
        b = bgs[i]; jour = b["t"] // 86400
        if jour != jour_ref: jour_ref = jour; perte_jour = 0.0

        # Gestion d'une position ouverte (vérifie SL/TP touchés dans la bougie)
        if pos:
            touche = None
            if pos["sens"] == 1:
                if b["low"] <= pos["sl"]: touche = pos["sl"]
                elif b["high"] >= pos["tp"]: touche = pos["tp"]
            else:
                if b["high"] >= pos["sl"]: touche = pos["sl"]
                elif b["low"] <= pos["tp"]: touche = pos["tp"]
            if touche is not None:
                pnl = (touche - pos["entree"]) * pos["sens"] * pos["taille"] - cfg["spread"] * pos["taille"]
                capital += pnl; perte_jour += pnl
                trades.append({"pnl": pnl, "gain": pnl > 0})
                pos = None
                pic = max(pic, capital); dd_max = max(dd_max, (pic - capital) / pic * 100)

        courbe.append(capital)
        # Limite de perte journalière
        if perte_jour <= -cfg["perte_max_jour_pct"] / 100 * capital:
            continue
        # Entrée si pas de position
        if not pos:
            sens, conf = S.signal(ind, i)
            if sens != 0 and conf >= cfg["conf_min"]:
                a = ind["atr"][i]
                if a <= 0: continue
                entree = b["close"]
                sl = entree - cfg["sl_atr"] * a * sens
                tp = entree + cfg["tp_atr"] * a * sens
                risque_eur = capital * cfg["risque_pct"] / 100
                taille = risque_eur / (cfg["sl_atr"] * a)  # taille telle que perte au SL ≈ risque %
                pos = {"sens": sens, "entree": entree, "sl": sl, "tp": tp, "taille": taille}

    gains = [t for t in trades if t["gain"]]; pertes = [t for t in trades if not t["gain"]]
    somme_g = sum(t["pnl"] for t in gains); somme_p = -sum(t["pnl"] for t in pertes)
    return {
        "capital_final": round(capital, 2),
        "rendement_pct": round((capital / cfg["capital"] - 1) * 100, 2),
        "nb_trades": len(trades),
        "taux_reussite_pct": round(len(gains) / len(trades) * 100, 1) if trades else 0,
        "drawdown_max_pct": round(dd_max, 2),
        "facteur_profit": round(somme_g / somme_p, 2) if somme_p else (999 if somme_g else 0),
        "gain_moyen": round(somme_g / len(gains), 2) if gains else 0,
        "perte_moyenne": round(somme_p / len(pertes), 2) if pertes else 0,
    }

def afficher(titre, r):
    print(f"\n=== {titre} ===")
    print(f"  Capital : {CONFIG['capital']:.0f}$ -> {r['capital_final']:.0f}$  ({r['rendement_pct']:+.2f}%)")
    print(f"  Trades : {r['nb_trades']}  | Réussite : {r['taux_reussite_pct']}%  | Facteur profit : {r['facteur_profit']}")
    print(f"  PERTE MAX (drawdown) : {r['drawdown_max_pct']}%")
    print(f"  Gain moyen : {r['gain_moyen']}$  | Perte moyenne : {r['perte_moyenne']}$")

if __name__ == "__main__":
    for intv, plage, nom in [("1d", "5y", "Journalier 5 ans"), ("1h", "2y", "1 heure 2 ans")]:
        try:
            bgs = bougies(intervalle=intv, plage=plage)
            afficher(f"{nom} ({len(bgs)} bougies)", backtest(bgs))
        except Exception as e:
            print(nom, "erreur:", str(e)[:150])
