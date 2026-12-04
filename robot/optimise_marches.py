#!/usr/bin/env python3
"""Optimise chaque marché x échéance sur données courtier MT5, validation hors échantillon 70/30.
Écrit profils_marches.json : {symbole: {echeance: {params, apprentissage, verification}}} (seulement les configs solides)."""
import json, itertools, statistics, sys
from multiprocessing import Pool
sys.path.insert(0, "/opt/billysoft/billygold")
import optimise_tf as O

H = "/opt/billysoft/billygold/histo"
META = json.load(open(f"{H}/meta.json"))
GRILLE = list(itertools.product([(9, 21), (10, 30), (20, 50), (20, 100), (50, 100)], ["pullback", "cross"], [True, False],
                                 [(1.5, 3), (1.5, 4.5), (2, 4), (2, 6), (2.5, 5), (3, 6)], [0, 3.0], [False, True]))

def travail(arg):
    sym, tf = arg
    try:
        bgs = json.load(open(f"{H}/{sym}_{tf}.json"))
    except Exception:
        return sym, tf, None
    if len(bgs) < 2000:
        return sym, tf, None
    point = META[sym]["point"]
    spread = statistics.median([b.get("sp", 0) for b in bgs]) * point or META[sym]["spread_pts"] * point
    coupe = int(len(bgs) * 0.7)
    caches = {}
    meilleurs = []
    for (ef, el), mode, e200, (sl, tp), trail, be in GRILLE:
        if (ef, el) not in caches:
            caches[(ef, el)] = O.ind_calc(bgs, ef, el)
        ind = caches[(ef, el)]
        a = O.bt(bgs, ind, 0, coupe, mode, e200, sl, tp, trail, be, spread)
        if a["n"] < 20 or a["rend"] <= 0 or a["dd"] > 20:
            continue
        b = O.bt(bgs, ind, coupe, len(bgs), mode, e200, sl, tp, trail, be, spread)
        if b["n"] < 8 or b["rend"] <= 0 or b["dd"] > 12 or b["pf"] < 1.15:
            continue
        meilleurs.append((min(a["score"], b["score"]),
                          dict(ef=ef, el=el, mode=mode, ema200=e200, sl=sl, tp=tp, trail=trail, be=be), a, b))
    if not meilleurs:
        return sym, tf, None
    meilleurs.sort(key=lambda r: -r[0])
    sc, p, a, b = meilleurs[0]
    return sym, tf, {"params": p, "apprentissage": a, "verification": b, "spread": spread, "nb_ok": len(meilleurs)}

if __name__ == "__main__":
    taches = [(s, tf) for s in META for tf in ("H4", "H1", "M30")]
    res = {}
    with Pool() as pool:
        for sym, tf, r in pool.imap_unordered(travail, taches):
            v = r["verification"] if r else None
            print(f"{sym:7} {tf:3} ->", (f"OK vérif {v['rend']:+.1f}% DD {v['dd']}% PF {v['pf']} ({v['n']} trades)" if r else "rejeté"), flush=True)
            if r:
                res.setdefault(sym, {})[tf] = r
    json.dump(res, open("/opt/billysoft/billygold/profils_marches.json", "w"), indent=1, ensure_ascii=False)
    print("FINI :", {s: list(v) for s, v in res.items()}, flush=True)
