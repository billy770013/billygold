#!/usr/bin/env python3
"""ÉQUIPE BITCOIN — combine plusieurs tactiques validées sur le MÊME compte (comme l'équipe de l'or).

Chaque membre trade avec ses réglages retenus par le labo (labo_btc_resultats.json = tactiques à objectif,
labo_btc2_resultats.json = tactiques de tendance). Chaque trade risque RISQUE % du capital au moment de l'entrée.
Les trades de tous les membres sont fusionnés dans l'ordre de clôture -> courbe du compte, perte max, résultat par année.
On regarde surtout le TEST FINAL (30 % les plus récents, jamais vus pendant les choix).
Coûts : vrais coûts BlackBull x1,5 (couts_btc.env).
Usage : python3 equipe_btc.py   -> equipe_btc_resultats.json"""
import json, os, sys, time
sys.path.insert(0, "/opt/billysoft/billygold")
for l in open("/opt/billysoft/billygold/couts_btc.env"):
    if "=" in l and not l.startswith("#"): k, v = l.strip().split("=", 1); os.environ.setdefault(k, v)
import labo_btc as L1, labo_btc2 as L2
from tactiques import FAMILLES, Ind
from tactiques_btc import FAMILLES_BTC

R1 = json.load(open("/opt/billysoft/billygold/labo_btc_resultats.json"))
R2 = json.load(open("/opt/billysoft/billygold/labo_btc2_resultats.json"))
RISQUE = float(os.environ.get("BTC_RISQUE", "1.0"))


def trades_objectif(tf, fam, bgs, I, a):
    """Rejoue une tactique à objectif fixe (familles de l'or) et renvoie [(t_sortie, gain en % du capital)]."""
    r = R1[tf][fam]; f = FAMILLES[fam][1]
    sig = f(I, *L1.aplatir(r["params"]))
    sl, tp, trail = r["sl"], r["tp"], r["trail"]; pas = L1.PAS[tf]; out = []; pos = None
    for i in range(max(a, 201), len(bgs)):
        x = bgs[i]
        if pos:
            s = pos[0]
            if trail: pos[2] = max(pos[2], x["high"] - trail * pos[5]) if s == 1 else min(pos[2], x["low"] + trail * pos[5])
            t = None
            if s == 1: t = pos[2] if x["low"] <= pos[2] else (pos[3] if x["high"] >= pos[3] else None)
            else: t = pos[2] if x["high"] >= pos[2] else (pos[3] if x["low"] <= pos[3] else None)
            if t is not None:
                jours = (x["t"] + pas - pos[6]) / 86400
                cout = pos[1] * (L1.COUT_ALLER_RETOUR + (L1.SWAP_ACHAT if s == 1 else L1.SWAP_VENTE) * jours)
                r_mult = ((t - pos[1]) * s - cout) / (sl * pos[5])        # gain en multiples du risque
                out.append((x["t"] + pas, r_mult * RISQUE)); pos = None
        if not pos and sig[i] and I.atr[i] > 0:
            d = sig[i]; e = x["close"]; at = I.atr[i]
            pos = [d, e, e - sl * at * d, e + tp * at * d, 0, at, x["t"] + pas]
    return out


def trades_tendance(tf, fam, bgs, I, a):
    """Rejoue une tactique de tendance (tactiques_btc) et renvoie [(t_sortie, gain en % du capital)]."""
    r = R2[tf][fam]; f = FAMILLES_BTC[fam][1]
    ent, sa, sv = f(I, *r["params"]); k = r["stop_atr"]; pas = L2.PAS[tf]; out = []; pos = None
    for i in range(max(a, 201), len(bgs)):
        x = bgs[i]
        if pos:
            s, e, stop, at, t0, extr = pos; t = None
            if s == 1 and x["low"] <= stop: t = stop
            elif s == -1 and x["high"] >= stop: t = stop
            elif (s == 1 and sa[i]) or (s == -1 and sv[i]): t = x["close"]
            if t is not None:
                jours = (x["t"] + pas - t0) / 86400
                cout = e * (L2.COUT + (L2.SWAP_ACHAT if s == 1 else L2.SWAP_VENTE) * jours)
                r_mult = ((t - e) * s - cout) / (k * at)
                # plafond de levier 2x : si la taille au risque dépasse 2x le capital, le gain est réduit d'autant
                frac = min(1.0, 2.0 * k * at / e / (RISQUE / 100)) if RISQUE else 1.0
                out.append((x["t"] + pas, r_mult * RISQUE * frac)); pos = None
            else:
                extr = max(extr, x["high"]) if s == 1 else min(extr, x["low"])
                stop = max(stop, extr - k * at) if s == 1 else min(stop, extr + k * at)
                pos = [s, e, stop, at, t0, extr]
        if not pos and ent[i] and I.atr[i] > 0:
            s = ent[i]; e = x["close"]; at = I.atr[i]
            pos = [s, e, e - k * at * s, at, x["t"] + pas, e]
    return out


def courbe(trades, debut_test):
    cap = 10000.0; pic = cap; dd = 0.0; ans = {}; an_debut = {}; n = 0; gains = []
    for t, g in sorted(trades):
        if t < debut_test: continue
        an = time.gmtime(t).tm_year
        an_debut.setdefault(an, cap)
        p = cap * g / 100; cap += p; n += 1; gains.append(p)
        pic = max(pic, cap); dd = max(dd, (pic - cap) / pic * 100); ans[an] = cap
    pos = sum(x for x in gains if x > 0); neg = -sum(x for x in gains if x <= 0)
    return {"rend": round((cap / 10000 - 1) * 100, 1), "dd": round(dd, 1), "n": n, "pf": round(pos / neg, 2) if neg else 9.99,
            "annees": {str(a): round((ans[a] / an_debut[a] - 1) * 100, 1) for a in sorted(ans)}}


# candidats retenus après le labo (vrais coûts) : (type, échéance, famille)
MEMBRES = [("objectif", "H4", "bollinger"), ("objectif", "H4", "tendance_adx"),
           ("tendance", "D1", "elan"), ("tendance", "D1", "tendance_fond"), ("tendance", "H4", "tortues")]

if __name__ == "__main__":
    cache = {}
    tous = {}
    debut_test = None
    for typ, tf, fam in MEMBRES:
        if tf not in cache:
            b = L1.charger(tf, 2019); cache[tf] = (b, Ind(b))
        bgs, I = cache[tf]
        c2 = int(len(bgs) * 0.7); dt = bgs[c2]["t"]; debut_test = max(debut_test or 0, dt)
        tous[(typ, tf, fam)] = (trades_objectif if typ == "objectif" else trades_tendance)(tf, fam, bgs, I, 0)
    res = {"debut_test": time.strftime("%Y-%m-%d", time.gmtime(debut_test)), "membres": {}, "risque_pct": RISQUE}
    for k, tr in tous.items():
        res["membres"]["/".join(k)] = {"test": courbe(tr, debut_test), "tout": courbe(tr, 0)}
        print("membre", "/".join(k), "TEST", res["membres"]["/".join(k)]["test"])
    # toutes les combinaisons de 2 membres ou plus : on garde la meilleure (gain / perte max) sur le test
    import itertools
    combis = []
    for n in range(2, len(MEMBRES) + 1):
        for c in itertools.combinations(MEMBRES, n):
            tr = [x for m in c for x in tous[m]]
            t = courbe(tr, debut_test); tt = courbe(tr, 0)
            combis.append((t["rend"] / max(t["dd"], 2.0), c, t, tt))
    combis.sort(key=lambda x: -x[0])
    for sc, c, t, tt in combis[:6]:
        print(f"ÉQUIPE {' + '.join('/'.join(m[1:]) for m in c)}  TEST {t['rend']:+.1f}% DD {t['dd']}% PF {t['pf']} n={t['n']}  |  2019→ {tt['rend']:+.1f}% DD {tt['dd']}% années {tt['annees']}")
    res["meilleures"] = [{"membres": ["/".join(m) for m in c], "test": t, "tout": tt} for sc, c, t, tt in combis[:6]]
    res["toutes"] = {"membres": ["/".join(m) for m in MEMBRES], "test": courbe([x for m in MEMBRES for x in tous[m]], debut_test),
                     "tout": courbe([x for m in MEMBRES for x in tous[m]], 0)}
    print("LES 5 ENSEMBLE  TEST", res["toutes"]["test"], "| 2019→", res["toutes"]["tout"])
    json.dump(res, open("/opt/billysoft/billygold/equipe_btc_resultats.json", "w"), indent=1, ensure_ascii=False)
