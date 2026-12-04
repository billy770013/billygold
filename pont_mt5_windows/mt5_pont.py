#!/usr/bin/env python3
"""BillyGold — PONT MT5 (PC Windows). COMPTE DÉMO uniquement.
Recopie la position du tableau de bord BillyGold sur MT5 (même sens, stop-loss, objectif).
MODE = "dry" par défaut : il affiche ce qu'il ferait, SANS envoyer d'ordre."""
import time, requests
import MetaTrader5 as mt5

# Ton compte DÉMO MetaTrader 5 (jamais un compte réel ici).
COMPTE, SERVEUR, MDP = 0, "MetaQuotes-Demo", ""
SYMBOLE = "XAUUSD"
MODE = "dry"          # "dry" (aucun ordre) | "confirmation" (demande avant) | "auto"
LOT = 0.01
MAGIC = 424242          # numéro « magique » des ordres de ce robot
API = "https://exemple.tld/billygold/api/etat"   # l'adresse de TON serveur
AUTH = ("identifiant", "mot_de_passe")           # ceux de TON compte BillyGold

def connecter():
    if not mt5.initialize(login=COMPTE, server=SERVEUR, password=MDP):
        print("Connexion MT5 échouée :", mt5.last_error()); return False
    a = mt5.account_info()
    if a.trade_mode != mt5.ACCOUNT_TRADE_MODE_DEMO:
        print("SÉCURITÉ : ce n'est PAS un compte démo. Arrêt."); return False
    if not mt5.symbol_select(SYMBOLE, True):
        print("Symbole introuvable :", SYMBOLE); return False
    print(f"Connecté au compte DÉMO {a.login} | solde {a.balance} {a.currency}")
    return True

def ma_position():
    for p in mt5.positions_get(symbol=SYMBOLE) or []:
        if p.magic == MAGIC: return p
    return None

def demander(texte):
    return MODE == "auto" or (MODE == "confirmation" and input(texte + " (o/n) ").lower().startswith("o"))

def ouvrir(pos):
    sens = pos["sens"]; t = mt5.symbol_info_tick(SYMBOLE)
    prix = t.ask if sens == 1 else t.bid
    txt = f"OUVRIR {'ACHAT' if sens == 1 else 'VENTE'} {LOT} lot à {prix} | stop {pos['sl']} | objectif {pos['tp']}"
    if MODE == "dry": print("[DRY]", txt, "(aucun ordre envoyé)"); return
    if not demander(txt): return
    r = mt5.order_send({"action": mt5.TRADE_ACTION_DEAL, "symbol": SYMBOLE, "volume": LOT,
        "type": mt5.ORDER_TYPE_BUY if sens == 1 else mt5.ORDER_TYPE_SELL, "price": prix,
        "sl": pos["sl"], "tp": pos["tp"], "deviation": 30, "magic": MAGIC, "comment": "BillyGold",
        "type_time": mt5.ORDER_TIME_GTC, "type_filling": mt5.ORDER_FILLING_IOC})
    print("Ordre :", r.retcode, r.comment)

def fermer(p):
    txt = f"FERMER la position {p.ticket} (P&L {p.profit})"
    if MODE == "dry": print("[DRY]", txt, "(aucun ordre envoyé)"); return
    if not demander(txt): return
    t = mt5.symbol_info_tick(SYMBOLE); achat = p.type == mt5.POSITION_TYPE_BUY
    r = mt5.order_send({"action": mt5.TRADE_ACTION_DEAL, "symbol": SYMBOLE, "volume": p.volume,
        "type": mt5.ORDER_TYPE_SELL if achat else mt5.ORDER_TYPE_BUY, "position": p.ticket,
        "price": t.bid if achat else t.ask, "deviation": 30, "magic": MAGIC, "comment": "BillyGold",
        "type_time": mt5.ORDER_TIME_GTC, "type_filling": mt5.ORDER_FILLING_IOC})
    print("Fermeture :", r.retcode, r.comment)

def boucle():
    deja = None
    while True:
        try:
            e = requests.get(API, auth=AUTH, timeout=20).json()
            cible = e.get("position"); p = ma_position()
            print(time.strftime("%H:%M"), "| or", e.get("spot"), "| tableau :",
                  ("ACHAT" if cible and cible["sens"] == 1 else "VENTE" if cible else "aucune position"),
                  "| MT5 :", ("position ouverte" if p else "rien"))
            if cible and not p and cible.get("ouvert") != deja:
                ouvrir(cible); deja = cible.get("ouvert")
            elif p and not cible:
                fermer(p)
        except Exception as ex:
            print("Erreur :", ex)
        time.sleep(120)

if __name__ == "__main__":
    print(f"BillyGold — pont MT5 | MODE = {MODE}")
    if connecter(): boucle()
    mt5.shutdown(); input("Entrée pour fermer")
