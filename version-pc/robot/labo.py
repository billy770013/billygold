#!/usr/bin/env python3
"""LABO : compare plusieurs familles de tactiques sur l'historique courtier MT5.

Méthode honnête en 3 périodes (dans l'ordre du temps) :
  - APPRENTISSAGE (50 %) : on teste tous les réglages de chaque tactique
  - CONTRÔLE (20 %)      : on garde, par tactique, le réglage solide sur les 2 premières périodes
  - TEST FINAL (30 %)    : jamais regardé pendant les choix -> c'est LE chiffre qui compte
Coûts : spread réel médian du courtier x1,5 (marge de sécurité). Risque 1 % par trade, intérêts composés.
SL vérifié avant TP dans une même bougie (hypothèse pessimiste)."""
import json, statistics, sys, itertools, math
from multiprocessing import Pool
sys.path.insert(0, "/opt/billysoft/billygold")
import strategie as S

H = "/opt/billysoft/billygold/histo"
META = json.load(open(f"{H}/meta.json"))

from tactiques import *  # indicateurs + familles

# ---------- simulateur ----------
def bt(I, sig, a, b, sl, tp, trail, spread):
    bgs = I.b; cap = 10000.0; pic = cap; dd = 0.0; pos = None; tr = []
    for i in range(max(a, 201), b):
        x = bgs[i]
        if pos:
            s = pos[0]
            if trail:
                at = pos[5]
                pos[2] = max(pos[2], x["high"] - trail * at) if s == 1 else min(pos[2], x["low"] + trail * at)
            t = None
            if s == 1:
                if x["low"] <= pos[2]: t = pos[2]
                elif x["high"] >= pos[3]: t = pos[3]
            else:
                if x["high"] >= pos[2]: t = pos[2]
                elif x["low"] <= pos[3]: t = pos[3]
            if t is not None:
                pnl = ((t - pos[1]) * s - spread) * pos[4]; cap += pnl; tr.append(pnl); pos = None
                pic = max(pic, cap); dd = max(dd, (pic - cap) / pic * 100)
                if cap <= 1000: break
        if not pos and sig[i]:
            at = I.atr[i]
            if at > 0:
                d = sig[i]; e = x["close"]
                pos = [d, e, e - sl * at * d, e + tp * at * d, (cap * 0.01) / (sl * at), at]
    g = [t for t in tr if t > 0]; sp = -sum(t for t in tr if t <= 0)
    rend = (cap / 10000 - 1) * 100
    return {"rend": round(rend, 1), "dd": round(dd, 1), "n": len(tr), "reus": round(len(g) / len(tr) * 100) if tr else 0,
            "pf": round(sum(g) / sp, 2) if sp else (9.99 if g else 0), "score": rend / max(dd, 2.0)}

def aplatir(p):
    out = []
    for x in p: out.extend(x if isinstance(x, (tuple, list)) else [x])
    return out

def travail(arg):
    sym, tf, fam = arg
    try:
        bgs = json.load(open(f"{H}/{sym}_{tf}.json"))
    except Exception:
        return sym, tf, fam, None
    nom, f, grille, sorties = FAMILLES[fam]
    I = Ind(bgs)
    point = META[sym]["point"]
    spread = max(statistics.median([x.get("sp", 0) for x in bgs]), META[sym]["spread_pts"], 1) * point * 1.5
    n = len(bgs); c1, c2 = int(n * 0.5), int(n * 0.7)
    essais, cand = 0, []
    for p in grille:
        sig = f(I, *aplatir(p))
        for (sl, tp), trail in itertools.product(sorties, [0, 2.5]):
            essais += 1
            a = bt(I, sig, 0, c1, sl, tp, trail, spread)
            if a["n"] < 25 or a["rend"] <= 0: continue
            v = bt(I, sig, c1, c2, sl, tp, trail, spread)
            if v["n"] < 8 or v["rend"] <= 0: continue
            cand.append((min(a["score"], v["score"]), p, sl, tp, trail, a, v))
    res = {"nom": nom, "essais": essais, "solides": len(cand), "spread": spread}
    if cand:
        cand.sort(key=lambda r: -r[0])
        sc, p, sl, tp, trail, a, v = cand[0]
        sig = f(I, *aplatir(p))
        res.update(params=list(p), sl=sl, tp=tp, trail=trail, apprentissage=a, controle=v,
                   test=bt(I, sig, c2, n, sl, tp, trail, spread),
                   # test des 3 meilleurs réglages : la tactique tient-elle sans « le » réglage miracle ?
                   test_top3=[bt(I, f(I, *aplatir(r[1])), c2, n, r[2], r[3], r[4], spread)["rend"] for r in cand[:3]])
    return sym, tf, fam, res

if __name__ == "__main__":
    syms = sys.argv[1].split(",") if len(sys.argv) > 1 else ["XAUUSD"]
    tfs = sys.argv[2].split(",") if len(sys.argv) > 2 else ["H4", "H1", "M30"]
    taches = [(s, tf, fam) for s in syms for tf in tfs for fam in FAMILLES]
    sortie = "/opt/billysoft/billygold/labo_resultats.json"
    try: tout = json.load(open(sortie))
    except Exception: tout = {}
    with Pool(2) as pool:
        for sym, tf, fam, r in pool.imap_unordered(travail, taches):
            tout.setdefault(sym, {}).setdefault(tf, {})[fam] = r
            t = r.get("test") if r else None
            print(f"{sym} {tf:3} {fam:15}", f"TEST {t['rend']:+6.1f}% DD {t['dd']:4.1f}% PF {t['pf']:.2f} n={t['n']}  top3 {r['test_top3']}  ({r['solides']}/{r['essais']} solides)"
                  if t else f"aucun réglage solide ({r['solides'] if r else '-'}/{r['essais'] if r else '-'})", flush=True)
            json.dump(tout, open(sortie, "w"), indent=1, ensure_ascii=False)
    print("FINI", flush=True)
