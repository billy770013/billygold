"""BillyGold — récupération LECTURE SEULE de l'historique Bitcoin chez le courtier (compte démo MT5).
Aucun ordre. Lancé avec le Python Windows sous Wine :
  wine python.exe Z:\\opt\\billysoft\\billygold\\recup_btc.py
Écrit histo/BTCUSD_<échéance>.json (même format que l'or) + les vraies conditions du symbole dans histo/meta.json
(spread, taille de contrat, lots mini/pas/maxi, frais de nuit « swap », marge) et histo/btc_conditions.json."""
import json, os, sys, time
import MetaTrader5 as mt5

DOSSIER = r"Z:\opt\billysoft\billygold"
H = os.path.join(DOSSIER, "histo")
TERMINAL = r"C:\Program Files\BlackBull Markets MT5\terminal64.exe"   # terminal à part : le compte de l'or n'est pas touché
COMPTE = r"C:\Python311\mt5_compte_btc.json"
TFS = {"M30": (mt5.TIMEFRAME_M30, 30000), "H1": (mt5.TIMEFRAME_H1, 20000), "H4": (mt5.TIMEFRAME_H4, 8000)}

# terminal BTC séparé, connecté au compte démo Standard BlackBull (le robot de l'or continue sur son terminal)
c = json.load(open(COMPTE))
if not mt5.initialize(path=TERMINAL, login=c["login"], password=c["password"], server=c["server"], timeout=180000, portable=True):
    print("connexion impossible", mt5.last_error()); sys.exit(1)
a = mt5.account_info()
if a is None or a.trade_mode != mt5.ACCOUNT_TRADE_MODE_DEMO:
    print("SÉCURITÉ : pas un compte démo -> arrêt"); mt5.shutdown(); sys.exit(2)

candidats = [s.name for s in (mt5.symbols_get("*BTC*") or [])]
print("symboles BTC chez le courtier :", candidats)
sym = next((s for s in ("BTCUSDp", "BTCUSD", "BTCUSD.", "BTCUSDm", "BTC/USD") if s in candidats), None) or next((s for s in candidats if s.upper().startswith("BTCUSD")), None)
if not sym:
    print("aucun BTCUSD"); mt5.shutdown(); sys.exit(3)
mt5.symbol_select(sym, True); time.sleep(2)
i = mt5.symbol_info(sym); t = mt5.symbol_info_tick(sym)
prix = t.ask if t else None
cond = {"symbole": sym, "description": i.description, "point": i.point, "digits": i.digits, "contrat": i.trade_contract_size,
        "vol_min": i.volume_min, "vol_pas": i.volume_step, "vol_max": i.volume_max, "spread_pts": i.spread,
        "swap_mode": i.swap_mode, "swap_long": i.swap_long, "swap_short": i.swap_short, "swap_3jours": i.swap_rollover3days,
        "mode_trade": i.trade_mode, "stops_level": i.trade_stops_level, "monnaie_profit": i.currency_profit,
        "monnaie_marge": i.currency_margin, "prix": prix, "devise_compte": a.currency, "levier_compte": a.leverage, "capital": a.balance}
for lots in (0.01, 0.1, 1.0):
    try: cond[f"marge_{lots}"] = mt5.order_calc_margin(mt5.ORDER_TYPE_BUY, sym, lots, prix)
    except Exception: pass
    try: cond[f"gain_1pct_{lots}"] = mt5.order_calc_profit(mt5.ORDER_TYPE_BUY, sym, lots, prix, prix * 1.01)
    except Exception: pass
print(json.dumps(cond, indent=1, ensure_ascii=False))
json.dump(cond, open(os.path.join(H, "btc_conditions.json"), "w"), indent=1, ensure_ascii=False)

for tf, (code, n) in TFS.items():
    r = mt5.copy_rates_from_pos(sym, code, 1, n)   # 1 = sans la bougie en cours
    if r is None or len(r) == 0:
        print(tf, "rien", mt5.last_error()); continue
    bgs = [{"t": int(x["time"]), "open": float(x["open"]), "high": float(x["high"]), "low": float(x["low"]),
            "close": float(x["close"]), "volume": float(x["tick_volume"]), "sp": int(x["spread"])} for x in r]
    json.dump(bgs, open(os.path.join(H, f"BTCUSD_courtier_{tf}.json"), "w"))   # l'historique long Binance reste dans BTCUSD_<tf>.json
    print(tf, len(bgs), "bougies du", time.strftime("%Y-%m-%d", time.gmtime(bgs[0]["t"])), "au", time.strftime("%Y-%m-%d", time.gmtime(bgs[-1]["t"])))

meta_f = os.path.join(H, "meta.json"); meta = json.load(open(meta_f))
meta["BTCUSD_courtier"] = {"description": i.description, "point": i.point, "spread_pts": i.spread, "digits": i.digits,
                  "contrat": i.trade_contract_size, "vol_min": i.volume_min, "symbole_courtier": sym}
json.dump(meta, open(meta_f, "w"), indent=1, ensure_ascii=False)
mt5.shutdown()
print("fini")
