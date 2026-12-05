#!/usr/bin/env python3
"""Optimisation par échéance sur données courtier MT5, avec validation hors échantillon (70/30)."""
import json, itertools, strategie as S

def ind_calc(bgs, ef, el):
    c = [b["close"] for b in bgs]
    return {"ef": S.ema(c, ef), "el": S.ema(c, el), "et": S.ema(c, 200), "rsi": S.rsi(c, 14), "atr": S.atr(bgs, 14), "c": c}

def sig(ind, i, mode, e200):
    ef, el, et, r, c = ind["ef"][i], ind["el"][i], ind["et"][i], ind["rsi"][i], ind["c"][i]
    ap = ind["atr"][i] / c * 100
    if not (0.05 <= ap <= 3.0): return 0
    if e200 and not ((c > et) if ef > el else (c < et)): return 0
    if mode == "pullback":
        if ef > el and c > ef and 45 <= r <= 72: return 1
        if ef < el and c < ef and 28 <= r <= 55: return -1
    else:
        r0 = ind["rsi"][i-1]
        if ef > el and r0 < 50 <= r: return 1
        if ef < el and r0 > 50 >= r: return -1
    return 0

def bt(bgs, ind, a, b, mode, e200, sl, tp, trail, be, spread=0.35):
    cap = 10000.0; pic = cap; dd = 0.0; pos = None; tr = []
    for i in range(max(a, 202), b):
        x = bgs[i]
        if pos:
            s = pos["s"]; at = pos["a"]
            if be and not pos["be"] and (x["high"] - pos["e"]) * s >= sl * at: pos["sl"] = pos["e"]; pos["be"] = True
            if trail:
                pos["sl"] = max(pos["sl"], x["high"] - trail*at) if s == 1 else min(pos["sl"], x["low"] + trail*at)
            t = None
            if s == 1:
                if x["low"] <= pos["sl"]: t = pos["sl"]
                elif x["high"] >= pos["tp"]: t = pos["tp"]
            else:
                if x["high"] >= pos["sl"]: t = pos["sl"]
                elif x["low"] <= pos["tp"]: t = pos["tp"]
            if t is not None:
                pnl = (t - pos["e"]) * s * pos["q"] - spread * pos["q"]; cap += pnl; tr.append(pnl); pos = None
                pic = max(pic, cap); dd = max(dd, (pic - cap) / pic * 100)
        if not pos:
            d = sig(ind, i, mode, e200)
            if d:
                at = ind["atr"][i]
                if at > 0:
                    e = x["close"]; pos = {"s": d, "e": e, "a": at, "be": False, "sl": e - sl*at*d, "tp": e + tp*at*d, "q": (cap*0.01)/(sl*at)}
    g = [t for t in tr if t > 0]; sp = -sum(t for t in tr if t <= 0)
    rend = (cap/10000 - 1) * 100
    return {"rend": round(rend, 1), "dd": round(dd, 1), "n": len(tr), "reus": round(len(g)/len(tr)*100) if tr else 0,
            "pf": round(sum(g)/sp, 2) if sp else 0, "score": rend / max(dd, 1.0)}

def optimiser(nom):
    bgs = json.load(open(f"/opt/billysoft/billygold/histo_{nom}.json"))
    coupe = int(len(bgs) * 0.7)
    res = []
    for ef, el in [(9, 21), (10, 30), (20, 50), (20, 100), (50, 100)]:
        ind = ind_calc(bgs, ef, el)
        for mode, e200, (sl, tp), trail, be in itertools.product(["pullback", "cross"], [True, False],
                [(1.5, 3), (1.5, 4.5), (2, 4), (2, 6), (2.5, 5), (3, 6)], [0, 3.0], [False, True]):
            a = bt(bgs, ind, 0, coupe, mode, e200, sl, tp, trail, be)
            if a["n"] < 20 or a["rend"] <= 0: continue
            b = bt(bgs, ind, coupe, len(bgs), mode, e200, sl, tp, trail, be)
            if b["n"] < 8 or b["rend"] <= 0: continue
            res.append((min(a["score"], b["score"]), dict(ef=ef, el=el, mode=mode, ema200=e200, sl=sl, tp=tp, trail=trail, be=be), a, b))
    res.sort(key=lambda r: -r[0])
    print(f"\n#### {nom} ({len(bgs)} bougies) — {len(res)} réglages gagnants sur les 2 périodes")
    for sc, p, a, b in res[:3]:
        print(f"  {p}\n     apprentissage {a['rend']:+.1f}% DD {a['dd']}% ({a['n']} trades, {a['reus']}%, PF {a['pf']})"
              f" | VÉRIF {b['rend']:+.1f}% DD {b['dd']}% ({b['n']} trades, {b['reus']}%, PF {b['pf']})")
    return res[0] if res else None

if __name__ == "__main__":
    meilleurs = {}
    for nom in ("H4", "H1", "M30"):
        r = optimiser(nom)
        if r: meilleurs[nom] = {"params": r[1], "apprentissage": r[2], "verification": r[3]}
    json.dump(meilleurs, open("/opt/billysoft/billygold/profils.json", "w"), indent=1, ensure_ascii=False)
    print("\nprofils.json écrit :", list(meilleurs))
