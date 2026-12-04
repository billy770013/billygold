#!/usr/bin/env python3
"""Récupération des données de l'or (XAU/USD) — gratuit, sans clé.
Historique : Yahoo Finance GC=F (or COMEX). Prix direct : gold-api.com."""
import json, time, urllib.request

UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36"

def _get(url, timeout=25):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)

def bougies(symbole="GC=F", intervalle="1d", plage="5y"):
    """Retourne une liste de bougies {t, open, high, low, close, volume}."""
    url = f"https://query1.finance.yahoo.com/v8/finance/chart/{symbole}?interval={intervalle}&range={plage}"
    d = _get(url)["chart"]["result"][0]
    ts = d["timestamp"]; q = d["indicators"]["quote"][0]
    out = []
    for i, t in enumerate(ts):
        o, h, l, c = q["open"][i], q["high"][i], q["low"][i], q["close"][i]
        if None in (o, h, l, c): continue
        out.append({"t": t, "open": o, "high": h, "low": l, "close": c, "volume": q.get("volume", [0]*len(ts))[i] or 0})
    return out

def prix_direct():
    """Prix spot XAU/USD en direct."""
    d = _get("https://api.gold-api.com/price/XAU", timeout=15)
    return {"prix": d["price"], "maj": d.get("updatedAt")}

if __name__ == "__main__":
    b = bougies(intervalle="1d", plage="2y")
    print(f"{len(b)} bougies journalières, dernière clôture {b[-1]['close']:.2f}")
    print("prix direct :", prix_direct())
