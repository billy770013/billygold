#!/usr/bin/env python3
"""Stratégie v1 : suivi de tendance + momentum, filtrée par volatilité.
Renvoie pour chaque instant une décision : sens (+1 achat, -1 vente, 0 rien) et confiance 0..1."""

def ema(valeurs, periode):
    k = 2 / (periode + 1); out = []; e = valeurs[0]
    for v in valeurs:
        e = v * k + e * (1 - k); out.append(e)
    return out

def rsi(cloture, periode=14):
    out = [50.0] * len(cloture)
    gains = pertes = 0.0
    for i in range(1, len(cloture)):
        d = cloture[i] - cloture[i-1]
        g = max(d, 0); p = max(-d, 0)
        if i <= periode:
            gains += g; pertes += p
            if i == periode:
                ag = gains / periode; ap = pertes / periode
                out[i] = 100 - 100 / (1 + (ag / ap if ap else 999))
        else:
            ag = (ag * (periode-1) + g) / periode
            ap = (ap * (periode-1) + p) / periode
            out[i] = 100 - 100 / (1 + (ag / ap if ap else 999))
    return out

def atr(bougies, periode=14):
    out = [0.0] * len(bougies)
    trs = []
    for i in range(len(bougies)):
        if i == 0: trs.append(bougies[0]["high"] - bougies[0]["low"])
        else:
            h, l, pc = bougies[i]["high"], bougies[i]["low"], bougies[i-1]["close"]
            trs.append(max(h - l, abs(h - pc), abs(l - pc)))
    a = sum(trs[:periode]) / periode if len(trs) >= periode else trs[0]
    for i in range(len(bougies)):
        if i < periode: out[i] = a
        else: a = (a * (periode-1) + trs[i]) / periode; out[i] = a
    return out

def indicateurs(bougies, p):
    c = [b["close"] for b in bougies]
    return {"ema_f": ema(c, p["ema_f"]), "ema_l": ema(c, p["ema_l"]),
            "rsi": rsi(c, p["rsi"]), "atr": atr(bougies, p["atr"]), "close": c}

PARAMS = {"ema_f": 20, "ema_l": 50, "rsi": 14, "atr": 14}

def signal(ind, i):
    """Décision à l'instant i à partir des indicateurs pré-calculés."""
    ef, el, r, c = ind["ema_f"][i], ind["ema_l"][i], ind["rsi"][i], ind["close"][i]
    ecart = (ef - el) / el * 100  # écart des moyennes en %
    # Tendance haussière franche + pas suracheté
    if ef > el and c > ef and 45 <= r <= 72:
        conf = min(1.0, 0.4 + abs(ecart) * 0.5 + (r - 45) / 100)
        return 1, round(conf, 2)
    # Tendance baissière franche + pas survendu
    if ef < el and c < ef and 28 <= r <= 55:
        conf = min(1.0, 0.4 + abs(ecart) * 0.5 + (55 - r) / 100)
        return -1, round(conf, 2)
    return 0, 0.0
