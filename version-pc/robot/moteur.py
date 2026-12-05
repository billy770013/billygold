#!/usr/bin/env python3
"""Moteur BillyGold v2 : stratégie + backtest orientés RÉDUCTION DES PERTES.
Améliorations vs v1 : filtre de tendance long terme (EMA200), filtre de volatilité,
entrée sur déclencheur momentum aligné à la tendance, BREAKEVEN + TRAILING STOP.
100% simulation, aucun argent."""
import strategie as S

def ema(v, p): return S.ema(v, p)

def indicateurs(bgs, p):
    c = [b["close"] for b in bgs]
    return {"ema_f": S.ema(c, p["ema_f"]), "ema_l": S.ema(c, p["ema_l"]),
            "ema200": S.ema(c, p["ema_t"]), "rsi": S.rsi(c, p["rsi"]),
            "atr": S.atr(bgs, p["atr"]), "close": c}

PARAMS = {"ema_f": 20, "ema_l": 50, "ema_t": 200, "rsi": 14, "atr": 14,
          "atr_min_pct": 0.15, "atr_max_pct": 3.0}

def signal(ind, i, p=PARAMS):
    ef, el, et, r, c, a = ind["ema_f"][i], ind["ema_l"][i], ind["ema200"][i], ind["rsi"][i], ind["close"][i], ind["atr"][i]
    r0 = ind["rsi"][i-1]
    atr_pct = a / c * 100
    if not (p["atr_min_pct"] <= atr_pct <= p["atr_max_pct"]): return 0, 0.0
    sep = abs(ef - el) / el * 100
    # Tendance haussière alignée (prix > EMA200, moyennes ordonnées) + momentum qui repasse au-dessus de 50
    if c > et and ef > el and r0 < 50 <= r:
        conf = min(1.0, 0.45 + sep * 0.4 + (c/et - 1) * 3)
        return 1, round(conf, 2)
    # Tendance baissière alignée + momentum repasse sous 50
    if c < et and ef < el and r0 > 50 >= r:
        conf = min(1.0, 0.45 + sep * 0.4 + (1 - c/et) * 3)
        return -1, round(conf, 2)
    return 0, 0.0

CFG = {"capital": 10000.0, "risque_pct": 1.0, "sl_atr": 1.8, "tp_atr": 3.6,
       "conf_min": 0.50, "perte_max_jour_pct": 3.0, "spread": 0.30,
       "breakeven_R": 1.0, "trail_atr": 2.5}

def backtest(bgs, cfg=CFG, p=PARAMS):
    ind = indicateurs(bgs, p)
    cap = cfg["capital"]; pic = cap; dd = 0.0
    pos = None; trades = []
    debut = p["ema_t"] + 2
    jref = None; pj = 0.0
    for i in range(debut, len(bgs)):
        b = bgs[i]; jour = b["t"] // 86400
        if jour != jref: jref = jour; pj = 0.0
        if pos:
            s = pos["sens"]; a = pos["atr0"]
            # breakeven : après +1R, SL = entrée
            if not pos["be"] and (b["high"] - pos["entree"]) * s >= cfg["breakeven_R"] * cfg["sl_atr"] * a:
                pos["sl"] = pos["entree"]; pos["be"] = True
            # trailing stop
            if s == 1: pos["sl"] = max(pos["sl"], b["high"] - cfg["trail_atr"] * a)
            else: pos["sl"] = min(pos["sl"], b["low"] + cfg["trail_atr"] * a)
            touche = None
            if s == 1:
                if b["low"] <= pos["sl"]: touche = pos["sl"]
                elif b["high"] >= pos["tp"]: touche = pos["tp"]
            else:
                if b["high"] >= pos["sl"]: touche = pos["sl"]
                elif b["low"] <= pos["tp"]: touche = pos["tp"]
            if touche is not None:
                pnl = (touche - pos["entree"]) * s * pos["taille"] - cfg["spread"] * pos["taille"]
                cap += pnl; pj += pnl; trades.append(pnl)
                pos = None; pic = max(pic, cap); dd = max(dd, (pic - cap) / pic * 100)
        if pj <= -cfg["perte_max_jour_pct"] / 100 * cap: continue
        if not pos:
            sens, conf = signal(ind, i, p)
            if sens != 0 and conf >= cfg["conf_min"]:
                a = ind["atr"][i]
                if a <= 0: continue
                e = b["close"]
                pos = {"sens": sens, "entree": e, "atr0": a, "be": False,
                       "sl": e - cfg["sl_atr"] * a * sens, "tp": e + cfg["tp_atr"] * a * sens,
                       "taille": (cap * cfg["risque_pct"]/100) / (cfg["sl_atr"] * a)}
    g = [t for t in trades if t > 0]; pr = [t for t in trades if t <= 0]
    sg = sum(g); sp = -sum(pr)
    return {"rendement_pct": round((cap/cfg["capital"]-1)*100, 2), "capital_final": round(cap),
            "nb_trades": len(trades), "reussite_pct": round(len(g)/len(trades)*100, 1) if trades else 0,
            "drawdown_pct": round(dd, 2), "facteur_profit": round(sg/sp, 2) if sp else (999 if sg else 0)}

if __name__ == "__main__":
    from donnees import bougies
    for intv, plage, nom in [("1d","5y","Journalier 5 ans"), ("1h","2y","Horaire 2 ans")]:
        bgs = bougies(intervalle=intv, plage=plage)
        r = backtest(bgs)
        print(f"{nom:18} | rendement {r['rendement_pct']:+7.2f}% | DRAWDOWN {r['drawdown_pct']:5.2f}% | "
              f"trades {r['nb_trades']:4d} | réussite {r['reussite_pct']:4.1f}% | PF {r['facteur_profit']}")
