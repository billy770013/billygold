#!/usr/bin/env python3
"""Stratégie de PRODUCTION BillyGold — réglable par échéance (30 min / 1 h / 4 h).
Chaque échéance a ses réglages optimisés sur les données du courtier, validés hors échantillon (profils.json)."""
import json, os
import strategie as S

ICI = os.path.dirname(os.path.abspath(__file__))

def _config(nom):
    """Chemin d'un reglage de strategie : a cote du code (production) ou dans
    ../config (le depot publie). Sans ce repli le robot n'a aucune tactique
    et ne trade jamais, sans le moindre message d'erreur."""
    ici = os.path.join(ICI, nom)
    if os.path.exists(ici):
        return ici
    cfg = os.path.join(os.path.dirname(ICI), "config", nom)
    return cfg if os.path.exists(cfg) else ici

CFG = {"risque_pct": 1.0, "atr_min_pct": 0.05, "atr_max_pct": 3.0}
DEFAUT = {"ef": 10, "el": 30, "mode": "pullback", "ema200": True, "sl": 2.0, "tp": 6.0}

def profils():
    try:
        return json.load(open(_config("profils.json"), encoding="utf-8"))
    except Exception:
        return {}

def profils_marches():
    """{symbole: {echeance: {params, apprentissage, verification}}} — seulement les réglages validés."""
    try:
        return json.load(open(_config("profils_marches.json"), encoding="utf-8"))
    except Exception:
        return {"XAUUSD": profils()}

def profil(echeance, symbole="XAUUSD"):
    pm = profils_marches().get(symbole, {})
    if echeance in pm:
        return pm[echeance]["params"]
    return profils().get(echeance, {}).get("params", DEFAUT) if symbole == "XAUUSD" else None

def echeance_pour(symbole, voulue):
    """Échéance voulue si elle est validée pour ce marché, sinon la plus solide disponible."""
    pm = profils_marches().get(symbole, {})
    if voulue in pm or (symbole == "XAUUSD" and not pm):
        return voulue
    for e in ("H4", "H1", "M30"):
        if e in pm:
            return e
    return None

def indicateurs(bgs, p):
    c = [b["close"] for b in bgs]
    return {"ef": S.ema(c, p["ef"]), "el": S.ema(c, p["el"]), "et": S.ema(c, 200),
            "rsi": S.rsi(c, 14), "atr": S.atr(bgs, 14), "c": c}

def signal(ind, i, p):
    """(sens, confiance) : +1 achat, -1 vente, 0 rien."""
    ef, el, et, r, c, a = ind["ef"][i], ind["el"][i], ind["et"][i], ind["rsi"][i], ind["c"][i], ind["atr"][i]
    ap = a / c * 100
    if not (CFG["atr_min_pct"] <= ap <= CFG["atr_max_pct"]):
        return 0, 0.0
    if p.get("ema200") and not ((c > et) if ef > el else (c < et)):
        return 0, 0.0
    sens = 0
    if p.get("mode") == "cross":
        r0 = ind["rsi"][i - 1]
        if ef > el and r0 < 50 <= r: sens = 1
        elif ef < el and r0 > 50 >= r: sens = -1
    else:
        if ef > el and c > ef and 45 <= r <= 72: sens = 1
        elif ef < el and c < ef and 28 <= r <= 55: sens = -1
    if not sens:
        return 0, 0.0
    sep = abs(ef - el) / el * 100
    conf = min(1.0, 0.5 + sep * 0.4 + abs(c / et - 1) * 3)
    return sens, round(conf, 2)

def niveaux(entree, sens, atr, p):
    return (entree - p["sl"] * atr * sens, entree + p["tp"] * atr * sens)


def _f(v):
    """Affichage court d'un prix."""
    return f"{v:,.5g}".replace(",", " ") if v < 100 else f"{v:,.2f}".replace(",", " ").replace(".", ",")


def conditions(ind, i, p):
    """Chaque condition d'entrée, cochée ou non, avec les valeurs du moment.
    Retourne {"achat": [{texte, ok, detail}], "vente": [...]}."""
    ef, el, et, r, c, a = ind["ef"][i], ind["el"][i], ind["et"][i], ind["rsi"][i], ind["c"][i], ind["atr"][i]
    r0 = ind["rsi"][i - 1]
    ap = a / c * 100
    vol = {"texte": "Volatilité normale", "ok": CFG["atr_min_pct"] <= ap <= CFG["atr_max_pct"],
           "detail": f"{ap:.2f} % (entre {CFG['atr_min_pct']} et {CFG['atr_max_pct']} %)".replace(".", ",")}
    nr, nl = p["ef"], p["el"]
    achat, vente = [], []
    if p.get("ema200"):
        achat.append({"texte": "Tendance de fond haussière (prix au-dessus de la moyenne 200)", "ok": c > et,
                      "detail": f"prix {_f(c)} · moyenne 200 {_f(et)}"})
        vente.append({"texte": "Tendance de fond baissière (prix sous la moyenne 200)", "ok": c < et,
                      "detail": f"prix {_f(c)} · moyenne 200 {_f(et)}"})
    achat.append({"texte": f"Moyenne {nr} au-dessus de la moyenne {nl}", "ok": ef > el, "detail": f"{_f(ef)} · {_f(el)}"})
    vente.append({"texte": f"Moyenne {nr} sous la moyenne {nl}", "ok": ef < el, "detail": f"{_f(ef)} · {_f(el)}"})
    if p.get("mode") == "cross":
        achat.append({"texte": "RSI qui repasse au-dessus de 50", "ok": r0 < 50 <= r, "detail": f"RSI {r0:.0f} → {r:.0f}"})
        vente.append({"texte": "RSI qui repasse sous 50", "ok": r0 > 50 >= r, "detail": f"RSI {r0:.0f} → {r:.0f}"})
    else:
        achat.append({"texte": f"Prix au-dessus de la moyenne {nr}", "ok": c > ef, "detail": f"prix {_f(c)} · moyenne {_f(ef)}"})
        achat.append({"texte": "Élan acheteur sans excès (RSI entre 45 et 72)", "ok": 45 <= r <= 72, "detail": f"RSI {r:.0f}"})
        vente.append({"texte": f"Prix sous la moyenne {nr}", "ok": c < ef, "detail": f"prix {_f(c)} · moyenne {_f(ef)}"})
        vente.append({"texte": "Élan vendeur sans excès (RSI entre 28 et 55)", "ok": 28 <= r <= 55, "detail": f"RSI {r:.0f}"})
    achat.append(vol); vente.append(dict(vol))
    return {"achat": achat, "vente": vente}


def raison_sans_trade(conds):
    """Phrase courte : ce qui manquait dans le sens le plus proche."""
    na = sum(x["ok"] for x in conds["achat"]); nv = sum(x["ok"] for x in conds["vente"])
    sens, liste = ("achat", conds["achat"]) if na >= nv else ("vente", conds["vente"])
    manque = [x["texte"] for x in liste if not x["ok"]]
    return sens, f"{sum(x['ok'] for x in liste)}/{len(liste)} conditions pour un{'' if sens == 'achat' else 'e'} {sens}", manque
