"""BillyGold — LECTURE SEULE : historique M5/M15 de marchés rapides (robot Rapide). Aucun ordre."""
import json, os, sys, time
import MetaTrader5 as mt5
H = r"Z:\opt\billysoft\billygold\histo"
if not mt5.initialize(path=r"C:\Program Files\MetaTrader 5\terminal64.exe", timeout=60000):
    print("connexion impossible", mt5.last_error()); sys.exit(1)
a = mt5.account_info()
if a is None or a.trade_mode != mt5.ACCOUNT_TRADE_MODE_DEMO:
    print("pas démo"); mt5.shutdown(); sys.exit(2)
tous = {s.name: s for s in (mt5.symbols_get() or [])}
voulus = ["US30", "US500", "USTEC", "DE40", "UK100", "JP225", "EURUSD", "GBPUSD", "USDJPY", "AUDUSD", "USDCHF", "USDCAD", "GBPJPY", "EURJPY",
          "XTIUSD", "XBRUSD", "XNGUSD", "USOIL", "UKOIL", "WTI", "BRENT", "BTCUSD", "ETHUSD", "SOLUSD", "XRPUSD", "LTCUSD", "XPTUSD", "XCUUSD"]
print("crypto/énergie dispo :", [n for n in tous if any(k in n.upper() for k in ("BTC", "ETH", "OIL", "WTI", "BRENT", "XTI", "XNG", "SOL"))][:30])
meta_f = os.path.join(H, "meta.json"); meta = json.load(open(meta_f))
for sym in voulus:
    if sym not in tous: continue
    mt5.symbol_select(sym, True); time.sleep(0.3)
    i = mt5.symbol_info(sym)
    if i is None or i.trade_mode == 0: print(sym, "non tradable"); continue
    for tf, code in (("M5", mt5.TIMEFRAME_M5), ("M15", mt5.TIMEFRAME_M15)):
        r = mt5.copy_rates_from_pos(sym, code, 1, 60000)
        if r is None or not len(r): print(sym, tf, "rien", mt5.last_error()); continue
        bgs = [{"t": int(x["time"]), "open": float(x["open"]), "high": float(x["high"]), "low": float(x["low"]),
                "close": float(x["close"]), "volume": float(x["tick_volume"]), "sp": int(x["spread"])} for x in r]
        json.dump(bgs, open(os.path.join(H, f"{sym}_{tf}.json"), "w"))
        print(sym, tf, len(bgs), time.strftime("%Y-%m-%d", time.gmtime(bgs[0]["t"])), flush=True)
    meta.setdefault(sym, {}).update({"description": i.description, "point": i.point, "spread_pts": i.spread, "digits": i.digits,
                                     "contrat": i.trade_contract_size, "vol_min": i.volume_min})
json.dump(meta, open(meta_f, "w"), indent=1, ensure_ascii=False)
mt5.shutdown(); print("fini")
