"""BillyGold — le robot de l'or sur un PC Windows.

C'est le même robot que sur un serveur (pont_serveur.py, importé comme
bibliothèque : même stratégie, même équipe, mêmes garde-fous). Ce fichier ne
change que ce qui dépend de l'endroit où il tourne :

- ses fichiers vont dans le dossier `donnees/` (ignoré par git) ;
- il parle au MetaTrader 5 installé normalement sur le PC, sans Wine ;
- il attend tranquillement que le compte soit saisi dans le tableau de bord ;
- le compte réel est refusé, sauf si la personne l'a autorisé elle-même, et
  alors avec des plafonds en euros.

Il est lancé et relancé par le serveur (serveur.py), jamais à la main.
"""
import json
import os
import sys
import threading
import time

ICI = os.path.dirname(os.path.abspath(__file__))
DONNEES = os.environ.get("BG_DONNEES") or os.path.join(os.path.dirname(ICI), "donnees")
os.makedirs(os.path.join(DONNEES, "bougies"), exist_ok=True)
sys.path.insert(0, ICI)

try:
    import pont_serveur as PS          # son main() ne se lance pas à l'import
except ImportError as ex:
    # Le paquet MetaTrader5 manque : LANCER.bat l'installe, mais il peut
    # échouer (Python 32 bits, pas d'Internet...). On le dit clairement.
    print(time.strftime("%Y-%m-%d %H:%M:%S"), "MT5_ABSENT", ex, flush=True)
    sys.exit(3)

mt5 = PS.mt5

PS.DOSSIER = DONNEES
PS.ETAT = os.path.join(DONNEES, "etat_mt5.json")
PS.MEMOIRE = os.path.join(DONNEES, "memoire_robot.json")
PS.REGLAGES = os.path.join(DONNEES, "reglages.json")
PS.COMMANDES = os.path.join(DONNEES, "commandes.json")
PS.ANNONCES = os.path.join(DONNEES, "annonces.json")
PS.JOURNAL = os.path.join(DONNEES, "journal.json")
PS.DOSSIER_BOUGIES = os.path.join(DONNEES, "bougies")
PS.COMPTE = os.path.join(DONNEES, "mt5_compte.json")
TYPE_COMPTE = os.path.join(DONNEES, "type_compte.json")

# Plafonds appliqués à un compte réel tant que la personne n'a rien réglé.
PLAFONDS_DEFAUT = {"perte_max_trade": 20.0, "perte_max_jour": 50.0, "lot_max": 0.1, "part_max_pct": 5.0}
REEL = {"actif": False}


def compte():
    """Le compte saisi dans le tableau de bord, ou None s'il n'y en a pas encore."""
    try:
        return json.load(open(PS.COMPTE, encoding="utf-8"))
    except (OSError, ValueError):
        return None


def connecter():
    c = compte()
    if c is None:
        return False
    try:
        login, mdp, serveur = int(c["login"]), str(c["password"]), str(c["server"])
    except (KeyError, TypeError, ValueError):
        PS.log("COMPTE_ILLISIBLE : le fichier du compte est abîmé, il faut le saisir de nouveau")
        sys.exit(5)
    # Sans « path » : la bibliothèque trouve le MetaTrader 5 installé sur le PC
    # et l'ouvre s'il est fermé.
    if not mt5.initialize(login=login, password=mdp, server=serveur, timeout=120000):
        PS.log("connexion MT5 impossible", mt5.last_error())
        return False
    a = mt5.account_info()
    if a is None:
        PS.log("connexion MT5 impossible", mt5.last_error())
        mt5.shutdown()
        return False
    reel = a.trade_mode != mt5.ACCOUNT_TRADE_MODE_DEMO
    if reel and not c.get("reel_autorise"):
        PS.log("SÉCURITÉ : ce n'est pas un compte démo (et le réel n'est pas autorisé) -> arrêt")
        mt5.shutdown()
        sys.exit(2)
    REEL["actif"] = reel
    PS.TOUT_COMPTE = reel
    PS.ecrire(TYPE_COMPTE, {"reel": reel, "devise": a.currency, "limites": plafonds() if reel else None})
    PS.log("connecté au compte", "RÉEL" if reel else "démo", a.login, a.balance, a.currency)
    return True


_reglages = PS.reglages


def plafonds():
    p = dict(PLAFONDS_DEFAUT)
    p.update({k: v for k, v in (_reglages().get("plafonds") or {}).items() if v})
    return p


_taille_lot = PS.taille_lot


def taille_lot(symbole, sens, prix, sl, risque_pct):
    """Sur un compte réel, la taille est coupée pour qu'une perte au stop ne
    dépasse jamais aucun des plafonds. Si même le plus petit lot les dépasse,
    le trade n'a pas lieu."""
    lot = _taille_lot(symbole, sens, prix, sl, risque_pct)
    if not REEL["actif"]:
        return lot
    info = mt5.symbol_info(symbole)
    a = mt5.account_info()
    if info is None or not a or a.equity <= 0:
        PS.log(f"RÉEL : {symbole} ignoré, compte ou symbole illisible")
        return 0.0
    pas = info.volume_step or 0.01
    pl = plafonds()
    lot = min(lot, float(pl["lot_max"]))
    type_ordre = mt5.ORDER_TYPE_BUY if sens == 1 else mt5.ORDER_TYPE_SELL
    perte_1lot = abs(mt5.order_calc_profit(type_ordre, symbole, 1.0, prix, sl) or 0)
    if perte_1lot <= 0:
        PS.log(f"RÉEL : {symbole} ignoré, impossible de calculer la perte au stop")
        return 0.0
    plafond = min(float(pl["perte_max_trade"]), a.equity * float(pl["part_max_pct"]) / 100)
    if lot * perte_1lot > plafond:
        lot = int(plafond / perte_1lot / pas) * pas
    if lot < info.volume_min:
        PS.log(f"RÉEL : {symbole} ignoré, même le plus petit lot perdrait "
               f"{info.volume_min * perte_1lot:.2f} au stop (maximum autorisé : {plafond:.2f})")
        return 0.0
    return round(lot, 2)


def reglages():
    r = _reglages()
    if REEL["actif"]:
        a = mt5.account_info()
        if a and a.equity > 0:
            jour = float(plafonds()["perte_max_jour"]) / a.equity * 100
            r["perte_max_jour_pct"] = min(r["perte_max_jour_pct"], jour)
    return r


_envoyer = PS.envoyer


def envoyer(req):
    if REEL["actif"] and req.get("action") == mt5.TRADE_ACTION_DEAL and not req.get("position") and not req.get("volume"):
        return None   # lot 0 : refusé par les plafonds
    return _envoyer(req)


PS.connecter = connecter
PS.taille_lot = taille_lot
PS.reglages = reglages
PS.envoyer = envoyer


def surveiller_le_serveur():
    """Le serveur nous a donné un tuyau sur l'entrée standard. Quand il
    s'arrête, le tuyau se ferme : on s'arrête aussi, tout de suite. Un robot
    qui continuerait à trader une fois la fenêtre fermée serait le pire des
    pièges. Les positions ouvertes gardent leur stop et leur objectif, posés
    chez le courtier."""
    try:
        while sys.stdin.read(1):
            pass
    except (OSError, ValueError):
        pass
    PS.log("le serveur s'est arrêté : le robot s'arrête aussi")
    # Si MetaTrader est occupé (connexion en cours), shutdown() peut attendre :
    # on sort de toute façon dans 3 secondes.
    threading.Timer(3, os._exit, [0]).start()
    try:
        mt5.shutdown()
    finally:
        os._exit(0)


if __name__ == "__main__":
    if os.environ.get("BG_PC") == "1":
        threading.Thread(target=surveiller_le_serveur, daemon=True).start()
    PS.log("robot du compte PC")
    attente_dite = False
    while compte() is None:
        if not attente_dite:
            PS.log("en attente du compte MetaTrader 5 (à saisir dans le tableau de bord)")
            attente_dite = True
        time.sleep(3)
    PS.main()
