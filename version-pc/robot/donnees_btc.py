#!/usr/bin/env python3
"""Historique Bitcoin (BTC/USDT, Binance, données publiques gratuites sans compte) pour le labo BillyGold.
Écrit histo/BTCUSD_<M30|H1|H4>.json au même format que l'or (t, open, high, low, close, volume, sp).
Source : data.binance.vision (archives mensuelles officielles) + api.binance.com pour le mois en cours.
Usage : python3 donnees_btc.py [annee_debut]   (par défaut 2019)"""
import csv, io, json, os, sys, time, urllib.request, zipfile
from datetime import date

ICI = os.path.dirname(os.path.abspath(__file__))
H = os.path.join(ICI, "histo")
TFS = {"M30": "30m", "H1": "1h", "H4": "4h"}
UA = {"User-Agent": "BillyGold/1.0"}


def lire(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read()


def mois(debut):
    a, m = debut, 1
    fin = date.today()
    while (a, m) < (fin.year, fin.month):
        yield a, m
        m += 1
        if m == 13: a, m = a + 1, 1


def ligne(x):
    t = int(x[0]); t = t // 1000 if t > 10**14 else t   # ms (certaines archives récentes sont en microsecondes)
    t = t // 1000 if t > 10**11 else t
    return {"t": t, "open": float(x[1]), "high": float(x[2]), "low": float(x[3]), "close": float(x[4]), "volume": float(x[5]), "sp": 0}


def recuperer(tf, iv, debut):
    bgs = {}
    for a, m in mois(debut):
        url = f"https://data.binance.vision/data/spot/monthly/klines/BTCUSDT/{iv}/BTCUSDT-{iv}-{a}-{m:02d}.zip"
        try:
            z = zipfile.ZipFile(io.BytesIO(lire(url)))
            for x in csv.reader(io.TextIOWrapper(z.open(z.namelist()[0]))):
                if x and x[0].isdigit():
                    b = ligne(x); bgs[b["t"]] = b
        except Exception as e:
            print(tf, a, m, "manquant", e)
    # mois en cours (API publique), par paquets de 1000
    depart = (max(bgs) + 1) * 1000 if bgs else int(time.time() * 1000) - 30 * 86400000
    while True:
        r = json.loads(lire(f"https://api.binance.com/api/v3/klines?symbol=BTCUSDT&interval={iv}&startTime={depart}&limit=1000"))
        if not r: break
        for x in r:
            b = ligne(x); bgs[b["t"]] = b
        depart = r[-1][0] + 1
        if len(r) < 1000: break
    l = [bgs[k] for k in sorted(bgs)]
    # on enlève la bougie en cours (pas encore clôturée)
    pas = {"M30": 1800, "H1": 3600, "H4": 14400}[tf]
    if l and l[-1]["t"] + pas > time.time(): l = l[:-1]
    return l


if __name__ == "__main__":
    debut = int(sys.argv[1]) if len(sys.argv) > 1 else 2019
    for tf, iv in TFS.items():
        l = recuperer(tf, iv, debut)
        json.dump(l, open(os.path.join(H, f"BTCUSD_{tf}.json"), "w"))
        print(tf, len(l), "bougies", time.strftime("%Y-%m-%d", time.gmtime(l[0]["t"])), "->", time.strftime("%Y-%m-%d %H:%M", time.gmtime(l[-1]["t"])))
    meta_f = os.path.join(H, "meta.json"); meta = json.load(open(meta_f))
    meta["BTCUSD"] = {"description": "Bitcoin vs US Dollar (historique Binance BTC/USDT)", "point": 0.01, "spread_pts": 0,
                      "digits": 2, "contrat": 1.0, "vol_min": 0.01, "source": "binance"}
    json.dump(meta, open(meta_f, "w"), indent=1, ensure_ascii=False)
    print("fini")
