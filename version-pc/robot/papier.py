#!/usr/bin/env python3
"""Paper-trading BillyGold : suit la stratégie de prod en 4h sur un compte FICTIF.
Au 1er lancement, rejoue ~2 ans d'historique pour un parcours réaliste, puis continue en direct.
AUCUN argent réel, aucun ordre courtier."""
import json, os, time
from donnees import bougies, prix_direct
import strategie_prod as P

ETAT = "/opt/billysoft/billygold/etat_papier.json"
CAPITAL = 10000.0

def charger():
    if os.path.exists(ETAT):
        return json.load(open(ETAT))
    return {"solde": CAPITAL, "equity": CAPITAL, "position": None, "trades": [],
            "courbe": [], "dernier_t": 0, "pic": CAPITAL, "drawdown": 0.0, "maj": None}

def sauver(e):
    tmp = ETAT + ".tmp"; json.dump(e, open(tmp, "w")); os.replace(tmp, ETAT)

def _fermer(e, prix, raison, quand=None):
    p = e["position"]; s = p["sens"]
    pnl = (prix - p["entree"]) * s * p["taille"] - 0.30 * p["taille"]
    e["solde"] = round(e["solde"] + pnl, 2)
    e["trades"].insert(0, {"t": int(quand or time.time()), "sens": "ACHAT" if s == 1 else "VENTE",
                           "entree": round(p["entree"], 2), "sortie": round(prix, 2),
                           "pnl": round(pnl, 2), "raison": raison})
    e["trades"] = e["trades"][:200]
    e["position"] = None

def tick(init=False):
    e = charger()
    plage = "2y" if (init or not e["courbe"]) else "60d"
    h = bougies(intervalle="1h", plage=plage)
    q = P.resample(h, 4)
    ind = P.indicateurs(q)
    debut = P.PARAMS["ema_t"] + 2
    # Au tout premier calcul, on démarre au début de l'historique ; sinon on reprend après dernier_t
    for i in range(debut, len(q)):
        b = q[i]
        if b["t"] <= e["dernier_t"]: continue
        # gestion position sur la bougie clôturée
        if e["position"]:
            p = e["position"]; s = p["sens"]; t = None
            if s == 1:
                if b["low"] <= p["sl"]: t = p["sl"]
                elif b["high"] >= p["tp"]: t = p["tp"]
            else:
                if b["high"] >= p["sl"]: t = p["sl"]
                elif b["low"] <= p["tp"]: t = p["tp"]
            if t is not None: _fermer(e, t, "stop" if ((t - p["entree"]) * s < 0) else "objectif", b["t"])
        if not e["position"]:
            sens, conf = P.signal(ind, i)
            if sens != 0 and conf >= 0.5:
                a = ind["atr"][i]
                if a > 0:
                    entree = b["close"]; sl, tp = P.niveaux(entree, sens, a)
                    e["position"] = {"sens": sens, "entree": round(entree, 2), "sl": round(sl, 2),
                                     "tp": round(tp, 2), "conf": conf,
                                     "taille": round((e["solde"] * P.CFG["risque_pct"]/100) / (P.CFG["sl_atr"]*a), 4),
                                     "ouvert": b["t"]}
        e["dernier_t"] = b["t"]
        e["pic"] = max(e["pic"], e["solde"])
        e["drawdown"] = round(max(e["drawdown"], (e["pic"] - e["solde"]) / e["pic"] * 100), 2)
        e["courbe"].append([b["t"], round(e["solde"], 2)])
    e["courbe"] = e["courbe"][-600:]
    # valeur en direct (mark-to-market) avec le prix spot
    try:
        pd = prix_direct(); spot = pd["prix"]
    except Exception:
        spot = q[-1]["close"]
    eq = e["solde"]
    if e["position"]:
        p = e["position"]
        eq += (spot - p["entree"]) * p["sens"] * p["taille"]
    e["equity"] = round(eq, 2)
    e["spot"] = round(spot, 2)
    # signal courant (sur dernière bougie) pour l'affichage
    sg, cf = P.signal(ind, len(q)-1)
    e["signal"] = {"sens": "ACHAT" if sg == 1 else ("VENTE" if sg == -1 else "ATTENTE"), "conf": cf}
    e["maj"] = int(time.time())
    sauver(e)
    return e

if __name__ == "__main__":
    import sys
    e = tick(init="--init" in sys.argv)
    print(f"equity {e['equity']}$ | solde {e['solde']}$ | trades {len(e['trades'])} | "
          f"drawdown {e['drawdown']}% | position {e['position']} | signal {e['signal']} | spot {e.get('spot')}")
