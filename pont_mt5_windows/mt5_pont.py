#!/usr/bin/env python3
"""BillyGold — PONT MT5 (PC Windows).
Recopie la position du tableau de bord BillyGold sur MT5 (même sens, stop-loss, objectif).

DEUX verrous, dans cet ordre :
  MODE = "dry" par défaut : il affiche ce qu'il ferait, SANS envoyer d'ordre.
  COMPTE_REEL = False par défaut : il refuse de se connecter ailleurs qu'à
  un compte démo.

Les deux se changent ici, en clair, et c'est TOI qui décides. Mais lis
AVERTISSEMENT.md avant de toucher au second : sur un compte réel, chaque
ligne de ce fichier dépense ton argent."""
import time, requests
import MetaTrader5 as mt5

# Ton compte MetaTrader 5.
COMPTE, SERVEUR, MDP = 0, "MetaQuotes-Demo", ""

# Mets True SEULEMENT si tu veux trader avec de l'argent réel, en sachant
# ce que tu fais. À False, le pont s'arrête net devant un compte réel.
# Ce n'est pas une formalité : le trading automatique fait perdre de
# l'argent à la plupart de ceux qui s'y essaient.
COMPTE_REEL = False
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
    demo = a.trade_mode == mt5.ACCOUNT_TRADE_MODE_DEMO
    if not demo and not COMPTE_REEL:
        print("Ce n'est PAS un compte démo, et COMPTE_REEL vaut False. Arrêt.")
        print("Pour trader en réel : mets COMPTE_REEL = True en haut de ce fichier.")
        return False
    if not demo:
        print("!" * 62)
        print("COMPTE RÉEL. Les ordres qui suivent engagent ton argent.")
        print(f"Mode : {MODE}  |  lot : {LOT}")
        print("!" * 62)
    if not mt5.symbol_select(SYMBOLE, True):
        print("Symbole introuvable :", SYMBOLE); return False
    print(f"Connecté au compte {'DÉMO' if demo else 'RÉEL'} {a.login} "
          f"| solde {a.balance} {a.currency}")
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
