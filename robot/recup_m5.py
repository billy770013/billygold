"""BillyGold — LECTURE SEULE : historique M5 de l'or et de l'argent (pour tester le robot Rapide). Aucun ordre.
  wine python.exe Z:\\opt\\billysoft\\billygold\\recup_m5.py   (s'attache au terminal de l'or déjà ouvert)"""
import json, os, sys, time
import MetaTrader5 as mt5
H = r"Z:\opt\billysoft\billygold\histo"
if not mt5.initialize(path=r"C:\Program Files\MetaTrader 5\terminal64.exe", timeout=60000):
    print("connexion impossible", mt5.last_error()); sys.exit(1)
a = mt5.account_info()
if a is None or a.trade_mode != mt5.ACCOUNT_TRADE_MODE_DEMO:
    print("pas démo -> arrêt"); mt5.shutdown(); sys.exit(2)
for sym in ("XAUUSD", "XAGUSD"):
    mt5.symbol_select(sym, True)
    for tf, code in (("M5", mt5.TIMEFRAME_M5), ("M15", mt5.TIMEFRAME_M15)):
        r = None
        for n in (100000, 60000, 30000):
            r = mt5.copy_rates_from_pos(sym, code, 1, n)
            if r is not None and len(r): break
        if r is None or not len(r):
            print(sym, tf, "rien", mt5.last_error()); continue
        bgs = [{"t": int(x["time"]), "open": float(x["open"]), "high": float(x["high"]), "low": float(x["low"]),
                "close": float(x["close"]), "volume": float(x["tick_volume"]), "sp": int(x["spread"])} for x in r]
        json.dump(bgs, open(os.path.join(H, f"{sym}_{tf}.json"), "w"))
        print(sym, tf, len(bgs), time.strftime("%Y-%m-%d", time.gmtime(bgs[0]["t"])), "->", time.strftime("%Y-%m-%d", time.gmtime(bgs[-1]["t"])))
mt5.shutdown()
