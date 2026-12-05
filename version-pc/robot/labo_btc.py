#!/usr/bin/env python3
"""LABO BITCOIN — même méthode honnête que le labo de l'or (labo.py), adaptée au BTC.

Différences avec l'or (le prix du BTC a été multiplié par ~30 depuis 2019) :
  - coûts en POURCENTAGE du prix, pas en dollars fixes :
      * écart achat/vente + commission : COUT_ALLER_RETOUR (0,10 % par trade, prudent pour un CFD crypto)
      * frais de nuit (swap) des CFD crypto : SWAP_JOUR (0,06 % de la position par jour tenu, à l'achat comme à la vente)
  - 3 périodes dans l'ordre du temps : APPRENTISSAGE 50 % / CONTRÔLE 20 % / TEST FINAL 30 % (jamais vu pendant les choix)
  - en plus : résultat ANNÉE PAR ANNÉE du réglage retenu (la tactique tient-elle en 2022, l'année du krach ?)
Risque 1 % du capital par trade, intérêts composés, SL vérifié avant TP dans une même bougie (pessimiste).
Usage : python3 labo_btc.py H4,H1,M30 [annee_debut]
Écrit labo_btc_resultats.json."""
import itertools, json, statistics, sys, time
from multiprocessing import Pool
sys.path.insert(0, "/opt/billysoft/billygold")
from tactiques import *  # indicateurs + familles (les mêmes que pour l'or)

H = "/opt/billysoft/billygold/histo"
SORTIE = "/opt/billysoft/billygold/labo_btc_resultats.json"
import os
COUT_ALLER_RETOUR = float(os.environ.get("BTC_COUT", "0.0010"))   # 0,10 % par trade (aller-retour)
SWAP_JOUR = float(os.environ.get("BTC_SWAP", "0.0006"))           # 0,06 % par jour tenu (ancienne hypothèse prudente)
# vrais frais de nuit BlackBull (09/11/2026) : achat -15,4 %/an, vente -6,6 %/an -> x1,5 de sécurité
SWAP_ACHAT = float(os.environ.get("BTC_SWAP_ACHAT", str(SWAP_JOUR)))
SWAP_VENTE = float(os.environ.get("BTC_SWAP_VENTE", str(SWAP_JOUR)))
ACHAT_SEUL = os.environ.get("BTC_ACHAT_SEUL") == "1"              # ne garder que les signaux d'achat
SORTIE = os.environ.get("BTC_SORTIE", SORTIE)
PAS = {"M30": 1800, "H1": 3600, "H4": 14400, "D1": 86400}


def bt(I, sig, a, b, sl, tp, trail, pas, par_an=False):
    bgs = I.b; cap = 10000.0; pic = cap; dd = 0.0; pos = None; tr = []; ans = {}
    debut_an = {}
    for i in range(max(a, 201), b):
        x = bgs[i]
        an = time.gmtime(x["t"]).tm_year
        if par_an and an not in debut_an: debut_an[an] = cap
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
                jours = (x["t"] + pas - pos[6]) / 86400
                cout = pos[1] * pos[4] * (COUT_ALLER_RETOUR + (SWAP_ACHAT if s == 1 else SWAP_VENTE) * jours)
                pnl = (t - pos[1]) * s * pos[4] - cout
                cap += pnl; tr.append(pnl); pos = None
                pic = max(pic, cap); dd = max(dd, (pic - cap) / pic * 100)
                if cap <= 1000: break
        if not pos and sig[i]:
            at = I.atr[i]
            if at > 0:
                d = sig[i]; e = x["close"]
                pos = [d, e, e - sl * at * d, e + tp * at * d, (cap * 0.01) / (sl * at), at, x["t"] + pas]
        if par_an: ans[an] = cap
    g = [t for t in tr if t > 0]; sp = -sum(t for t in tr if t <= 0)
    rend = (cap / 10000 - 1) * 100
    r = {"rend": round(rend, 1), "dd": round(dd, 1), "n": len(tr), "reus": round(len(g) / len(tr) * 100) if tr else 0,
         "pf": round(sum(g) / sp, 2) if sp else (9.99 if g else 0), "score": rend / max(dd, 2.0)}
    if par_an:
        r["annees"] = {str(k): round((ans[k] / debut_an[k] - 1) * 100, 1) for k in sorted(ans)}
    return r


def aplatir(p):
    out = []
    for x in p: out.extend(x if isinstance(x, (tuple, list)) else [x])
    return out


def charger(tf, debut):
    if tf == "D1":   # bougies journalières (UTC) construites à partir des 4 h
        j = {}
        for b in json.load(open(f"{H}/BTCUSD_H4.json")):
            k = b["t"] // 86400 * 86400
            if k not in j: j[k] = dict(b, t=k)
            else:
                x = j[k]; x["high"] = max(x["high"], b["high"]); x["low"] = min(x["low"], b["low"]); x["close"] = b["close"]; x["volume"] += b["volume"]
        bgs = [j[k] for k in sorted(j)]
    else:
        bgs = json.load(open(f"{H}/BTCUSD_{tf}.json"))
    return [b for b in bgs if time.gmtime(b["t"]).tm_year >= debut]


def travail(arg):
    tf, fam, debut = arg
    bgs = charger(tf, debut)
    nom, f, grille, sorties = FAMILLES[fam]
    I = Ind(bgs); pas = PAS[tf]
    n = len(bgs); c1, c2 = int(n * 0.5), int(n * 0.7)
    essais, cand = 0, []
    for p in grille:
        sig = f(I, *aplatir(p))
        if ACHAT_SEUL: sig = [max(0, v) for v in sig]
        for (sl, tp), trail in itertools.product(sorties, [0, 2.5]):
            essais += 1
            a = bt(I, sig, 0, c1, sl, tp, trail, pas)
            if a["n"] < 25 or a["rend"] <= 0: continue
            v = bt(I, sig, c1, c2, sl, tp, trail, pas)
            if v["n"] < 8 or v["rend"] <= 0: continue
            cand.append((min(a["score"], v["score"]), p, sl, tp, trail, a, v))
    res = {"nom": nom, "essais": essais, "solides": len(cand),
           "periodes": {"apprentissage": [bgs[0]["t"], bgs[c1 - 1]["t"]], "controle": [bgs[c1]["t"], bgs[c2 - 1]["t"]], "test": [bgs[c2]["t"], bgs[-1]["t"]]}}
    if cand:
        cand.sort(key=lambda r: -r[0])
        sc, p, sl, tp, trail, a, v = cand[0]
        sig = f(I, *aplatir(p))
        if ACHAT_SEUL: sig = [max(0, v) for v in sig]
        res.update(params=list(p), sl=sl, tp=tp, trail=trail, apprentissage=a, controle=v,
                   test=bt(I, sig, c2, n, sl, tp, trail, pas),
                   test_top3=[bt(I, [max(0, v) for v in f(I, *aplatir(r[1]))] if ACHAT_SEUL else f(I, *aplatir(r[1])), c2, n, r[2], r[3], r[4], pas)["rend"] for r in cand[:3]],
                   annees=bt(I, sig, 0, n, sl, tp, trail, pas, par_an=True)["annees"])
    return tf, fam, res


if __name__ == "__main__":
    tfs = sys.argv[1].split(",") if len(sys.argv) > 1 else ["H4", "H1"]
    debut = int(sys.argv[2]) if len(sys.argv) > 2 else 2019
    try: tout = json.load(open(SORTIE))
    except Exception: tout = {}
    taches = [(tf, fam, debut) for tf in tfs for fam in FAMILLES]
    with Pool(2) as pool:
        for tf, fam, r in pool.imap_unordered(travail, taches):
            tout.setdefault(tf, {})[fam] = r
            t = r.get("test")
            print(f"BTC {tf:3} {fam:15}", f"TEST {t['rend']:+7.1f}% DD {t['dd']:5.1f}% PF {t['pf']:.2f} n={t['n']:4}  top3 {r['test_top3']}  années {r['annees']}  ({r['solides']}/{r['essais']} solides)"
                  if t else f"aucun réglage solide ({r['solides']}/{r['essais']})", flush=True)
            json.dump(tout, open(SORTIE, "w"), indent=1, ensure_ascii=False)
    print("FINI", flush=True)
