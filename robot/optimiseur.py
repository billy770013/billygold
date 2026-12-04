#!/usr/bin/env python3
"""Cherche les réglages qui MINIMISENT la perte (drawdown) tout en restant gagnants.
Teste plusieurs échéances (journalier, 4h, horaire) et des centaines de combinaisons."""
import itertools, strategie as S
from donnees import bougies

def resample(bgs, n):
    out = []
    for i in range(0, len(bgs) - n + 1, n):
        g = bgs[i:i+n]
        out.append({"t": g[0]["t"], "open": g[0]["open"], "high": max(x["high"] for x in g),
                    "low": min(x["low"] for x in g), "close": g[-1]["close"],
                    "volume": sum(x["volume"] for x in g)})
    return out

def ind_calc(bgs, ef, el, et):
    c = [b["close"] for b in bgs]
    return {"ef": S.ema(c, ef), "el": S.ema(c, el), "et": S.ema(c, et),
            "rsi": S.rsi(c, 14), "atr": S.atr(bgs, 14), "c": c}

def sig(ind, i, mode, ema200):
    ef, el, et, r, c = ind["ef"][i], ind["el"][i], ind["et"][i], ind["rsi"][i], ind["c"][i]
    ap = ind["atr"][i] / c * 100
    if not (0.15 <= ap <= 3.0): return 0
    if ema200 and not ((c > et) if ef > el else (c < et)): return 0
    if mode == "pullback":
        if ef > el and c > ef and 45 <= r <= 72: return 1
        if ef < el and c < ef and 28 <= r <= 55: return -1
    else:  # cross
        r0 = ind["rsi"][i-1]
        if ef > el and r0 < 50 <= r: return 1
        if ef < el and r0 > 50 >= r: return -1
    return 0

def bt(bgs, ef, el, et, mode, ema200, sl, tp, trail, be, cap0=10000, risk=1.0):
    ind = ind_calc(bgs, ef, el, et)
    cap = cap0; pic = cap; dd = 0.0; pos = None; trades = []
    for i in range(et + 2, len(bgs)):
        b = bgs[i]
        if pos:
            s = pos["s"]; a = pos["a"]
            if be and not pos["be"] and (b["high"] - pos["e"]) * s >= sl * a:
                pos["sl"] = pos["e"]; pos["be"] = True
            if trail:
                if s == 1: pos["sl"] = max(pos["sl"], b["high"] - trail * a)
                else: pos["sl"] = min(pos["sl"], b["low"] + trail * a)
            t = None
            if s == 1:
                if b["low"] <= pos["sl"]: t = pos["sl"]
                elif b["high"] >= pos["tp"]: t = pos["tp"]
            else:
                if b["high"] >= pos["sl"]: t = pos["sl"]
                elif b["low"] <= pos["tp"]: t = pos["tp"]
            if t is not None:
                pnl = (t - pos["e"]) * s * pos["q"] - 0.30 * pos["q"]
                cap += pnl; trades.append(pnl); pos = None
                pic = max(pic, cap); dd = max(dd, (pic - cap)/pic*100)
        if not pos:
            d = sig(ind, i, mode, ema200)
            if d != 0:
                a = ind["atr"][i]
                if a <= 0: continue
                e = b["close"]
                pos = {"s": d, "e": e, "a": a, "be": False, "sl": e - sl*a*d, "tp": e + tp*a*d,
                       "q": (cap*risk/100)/(sl*a)}
    g = [t for t in trades if t > 0]; pr = [t for t in trades if t <= 0]
    sg = sum(g); sp = -sum(pr)
    rend = (cap/cap0-1)*100
    return {"rend": rend, "dd": dd, "n": len(trades),
            "pf": (sg/sp) if sp else (99 if sg else 0),
            "reuss": (len(g)/len(trades)*100) if trades else 0,
            "score": rend / max(dd, 1.0)}  # rendement par unité de perte

def sweep(bgs, nom):
    combos = []
    for ef, el in [(20,50),(10,30),(20,100),(50,100)]:
        for mode in ["pullback","cross"]:
            for ema200 in [True, False]:
                for sl, tp in [(1.5,4.5),(2.0,4.0),(2.5,5.0),(2.0,6.0)]:
                    for trail in [0, 3.0]:
                        for be in [False, True]:
                            r = bt(bgs, ef, el, 200, mode, ema200, sl, tp, trail, be)
                            if r["n"] >= 12:
                                combos.append((r["score"], ef, el, mode, ema200, sl, tp, trail, be, r))
    combos.sort(reverse=True)
    print(f"\n######## {nom} ({len(bgs)} bougies) — TOP 4 (meilleur rendement/perte) ########")
    for sc, ef, el, mode, e2, sl, tp, trail, be, r in combos[:4]:
        print(f"  EMA{ef}/{el} {mode:8} ema200={int(e2)} SL{sl} TP{tp} trail={trail} be={int(be)} "
              f"-> rend {r['rend']:+6.1f}% | DD {r['dd']:4.1f}% | trades {r['n']:3d} | réus {r['reuss']:4.1f}% | PF {r['pf']:.2f}")
    return combos[0] if combos else None

if __name__ == "__main__":
    j = bougies(intervalle="1d", plage="10y")
    h = bougies(intervalle="1h", plage="2y")
    q = resample(h, 4)  # 4 heures
    sweep(j, "JOURNALIER 10 ans")
    sweep(q, "4 HEURES 2 ans")
    sweep(h, "HORAIRE 2 ans")
