#!/usr/bin/env python3
"""LABO BITCOIN n°2 — tactiques de TENDANCE propres au BTC (tactiques_btc.py), SANS objectif fixe.

Même honnêteté que le labo de l'or :
  - 3 périodes dans l'ordre du temps : APPRENTISSAGE 50 % / CONTRÔLE 20 % / TEST FINAL 30 % (jamais vu pendant les choix)
  - coûts en % : 0,10 % par trade + frais de nuit 0,06 %/jour (CFD crypto, prudent) — réglables (BTC_COUT, BTC_SWAP)
  - risque 1 % du capital au stop initial, position plafonnée à 2 x le capital (levier crypto réaliste en CFD)
  - stop initial ET stop suiveur « chandelier » (k x ATR sous le plus haut atteint), vérifiés avant la sortie de tendance
  - résultat année par année + test de robustesse (les 3 meilleurs réglages, pas seulement « le » meilleur)
Usage : python3 labo_btc2.py D1,H4 [annee_debut]   -> labo_btc2_resultats.json"""
import json, os, sys, time
from multiprocessing import Pool
sys.path.insert(0, "/opt/billysoft/billygold")
from tactiques_btc import FAMILLES_BTC, Ind
from labo_btc import charger, PAS

COUT = float(os.environ.get("BTC_COUT", "0.0010"))
SWAP = float(os.environ.get("BTC_SWAP", "0.0006"))
SWAP_ACHAT = float(os.environ.get("BTC_SWAP_ACHAT", str(SWAP)))   # vrais frais BlackBull x1,5 : 0.000633
SWAP_VENTE = float(os.environ.get("BTC_SWAP_VENTE", str(SWAP)))   # 0.000271
LEVIER_MAX = 2.0
SORTIE = os.environ.get("BTC_SORTIE", "/opt/billysoft/billygold/labo_btc2_resultats.json")


def bt(I, sig, a, b, k, pas, par_an=False):
    ent, sa, sv = sig
    bgs = I.b; cap = 10000.0; pic = cap; dd = 0.0; pos = None; tr = []; ans = {}; debut_an = {}; expo = 0
    for i in range(max(a, 201), b):
        x = bgs[i]; an = time.gmtime(x["t"]).tm_year
        if par_an and an not in debut_an: debut_an[an] = cap
        if pos:
            s, e, stop, taille, at, t0, extr = pos
            expo += 1
            # stop (initial puis suiveur) touché pendant la bougie ?
            t = None
            if s == 1 and x["low"] <= stop: t = stop
            elif s == -1 and x["high"] >= stop: t = stop
            # sinon : la tendance casse à la clôture
            elif (s == 1 and sa[i]) or (s == -1 and sv[i]): t = x["close"]
            if t is not None:
                jours = (x["t"] + pas - t0) / 86400
                pnl = (t - e) * s * taille - e * taille * (COUT + (SWAP_ACHAT if s == 1 else SWAP_VENTE) * jours)
                cap += pnl; tr.append(pnl); pos = None
                pic = max(pic, cap); dd = max(dd, (pic - cap) / pic * 100)
                if cap <= 1000: break
            else:   # remonte le stop suiveur
                extr = max(extr, x["high"]) if s == 1 else min(extr, x["low"])
                stop = max(stop, extr - k * at) if s == 1 else min(stop, extr + k * at)
                pos = [s, e, stop, taille, at, t0, extr]
        if not pos and ent[i]:
            at = I.atr[i]
            if at > 0:
                s = ent[i]; e = x["close"]
                taille = min((cap * 0.01) / (k * at), cap * LEVIER_MAX / e)
                pos = [s, e, e - k * at * s, taille, at, x["t"] + pas, e]
        if par_an: ans[an] = cap
    g = [t for t in tr if t > 0]; perte = -sum(t for t in tr if t <= 0)
    rend = (cap / 10000 - 1) * 100
    r = {"rend": round(rend, 1), "dd": round(dd, 1), "n": len(tr), "reus": round(len(g) / len(tr) * 100) if tr else 0,
         "pf": round(sum(g) / perte, 2) if perte else (9.99 if g else 0), "score": rend / max(dd, 2.0),
         "expo": round(expo / max(1, b - max(a, 201)) * 100)}
    if par_an:
        r["annees"] = {str(k2): round((ans[k2] / debut_an[k2] - 1) * 100, 1) for k2 in sorted(ans)}
    return r


def travail(arg):
    tf, fam, debut = arg
    bgs = charger(tf, debut)
    nom, f, grille, stops = FAMILLES_BTC[fam]
    I = Ind(bgs); pas = PAS[tf]; n = len(bgs); c1, c2 = int(n * 0.5), int(n * 0.7)
    essais, cand = 0, []
    for p in grille:
        sig = f(I, *p)
        for k in stops:
            essais += 1
            a = bt(I, sig, 0, c1, k, pas)
            if a["n"] < 12 or a["rend"] <= 0: continue
            v = bt(I, sig, c1, c2, k, pas)
            if v["n"] < 4 or v["rend"] <= 0: continue
            cand.append((min(a["score"], v["score"]), p, k, a, v))
    res = {"nom": nom, "essais": essais, "solides": len(cand),
           "periodes": {"apprentissage": [bgs[0]["t"], bgs[c1 - 1]["t"]], "controle": [bgs[c1]["t"], bgs[c2 - 1]["t"]], "test": [bgs[c2]["t"], bgs[-1]["t"]]}}
    if cand:
        cand.sort(key=lambda r: -r[0])
        sc, p, k, a, v = cand[0]
        sig = f(I, *p)
        res.update(params=list(p), stop_atr=k, apprentissage=a, controle=v, test=bt(I, sig, c2, n, k, pas),
                   test_top3=[bt(I, f(I, *r[1]), c2, n, r[2], pas)["rend"] for r in cand[:3]],
                   annees=bt(I, sig, 0, n, k, pas, par_an=True)["annees"])
    return tf, fam, res


if __name__ == "__main__":
    tfs = sys.argv[1].split(",") if len(sys.argv) > 1 else ["D1", "H4"]
    debut = int(sys.argv[2]) if len(sys.argv) > 2 else 2019
    try: tout = json.load(open(SORTIE))
    except Exception: tout = {}
    with Pool(2) as pool:
        for tf, fam, r in pool.imap_unordered(travail, [(tf, fam, debut) for tf in tfs for fam in FAMILLES_BTC]):
            tout.setdefault(tf, {})[fam] = r
            t = r.get("test")
            print(f"BTC {tf:3} {fam:14}", f"TEST {t['rend']:+7.1f}% DD {t['dd']:5.1f}% PF {t['pf']:.2f} n={t['n']:3} expo {t['expo']}%  top3 {r['test_top3']}  réglage {r['params']} stop {r['stop_atr']}xATR  années {r['annees']}  ({r['solides']}/{r['essais']})"
                  if t else f"aucun réglage solide ({r['solides']}/{r['essais']})", flush=True)
            json.dump(tout, open(SORTIE, "w"), indent=1, ensure_ascii=False)
    print("FINI", flush=True)
