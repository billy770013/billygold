"""BillyGold — ROBOT DE L'OR pour un AUTRE compte démo (15/11/2026 : le collègue de Billy).
Lancé par le serveur du compte (BG_COMPTE=<id>) : wine python.exe pont_compte.py <id>
Même stratégie, même équipe et mêmes garde-fous que le robot de Billy (pont_serveur.py, importé comme bibliothèque),
mais SON terminal MT5 (portable, « C:\\Program Files\\MT5 <id> »), SON compte démo et SES fichiers (comptes/<id>/).
Refuse tout compte réel."""
import os, sys
sys.path.insert(0, r"Z:\opt\billysoft\billygold")
import pont_serveur as PS          # son main() ne se lance pas à l'import

ID = sys.argv[1] if len(sys.argv) > 1 else ""
if not ID or not ID.isalnum():
    print("usage : pont_compte.py <id>"); sys.exit(1)
D = os.path.join(PS.DOSSIER, "comptes", ID)
PS.ETAT = os.path.join(D, "etat_mt5.json")
PS.MEMOIRE = os.path.join(D, "memoire_robot.json")
PS.REGLAGES = os.path.join(D, "reglages.json")
PS.COMMANDES = os.path.join(D, "commandes.json")
PS.JOURNAL = os.path.join(D, "journal.json")
PS.DOSSIER_BOUGIES = os.path.join(D, "bougies")
PS.COMPTE = os.path.join(D, "mt5_compte.json")
PS.TERMINAL = rf"C:\Program Files\MT5 {ID}\terminal64.exe"
os.makedirs(PS.DOSSIER_BOUGIES, exist_ok=True)

_initialize = PS.mt5.initialize
def _init_portable(*a, **k):   # son terminal est en mode portable (comme celui du BTC)
    k.setdefault("portable", True)
    k["timeout"] = max(k.get("timeout", 0), 180000)
    return _initialize(*a, **k)
PS.mt5.initialize = _init_portable

# ---------- COMPTE RÉEL : seulement si le propriétaire du compte y est autorisé, avec des plafonds en argent ----------
import json
mt5 = PS.mt5
REEL = {"actif": False}


def autorisation():
    """{autorise, perte_max_trade, perte_max_jour, lot_max} du propriétaire de ce robot (utilisateurs.json, écrit par la passerelle)."""
    try:
        U = json.load(open(os.path.join(PS.DOSSIER, "utilisateurs.json"), encoding="utf-8"))["utilisateurs"]
        for u in U.values():
            if any(c.get("id") == ID for c in u.get("comptes", [])):
                return u.get("reel") or {}
    except Exception as ex:
        PS.log("autorisation illisible :", ex)
    return {}


def connecter():
    c = json.load(open(PS.COMPTE))
    if not mt5.initialize(path=PS.TERMINAL, login=c["login"], password=c["password"], server=c["server"]):
        PS.log("connexion MT5 impossible", mt5.last_error())
        return False
    a = mt5.account_info()
    reel = a is not None and a.trade_mode != mt5.ACCOUNT_TRADE_MODE_DEMO
    au = autorisation()
    if a is None or (reel and not au.get("autorise")):
        PS.log("SÉCURITÉ : ce n'est pas un compte démo (et le réel n'est pas autorisé pour ce compte) -> arrêt")
        mt5.shutdown(); sys.exit(2)
    REEL.update(actif=reel, **au)
    PS.TOUT_COMPTE = reel   # 17/11 : compte réel -> tous les trades du compte comptent (même fermés/ouverts à la main)
    PS.ecrire(os.path.join(D, "type_compte.json"), {"reel": reel, "devise": a.currency, "limites": au if reel else None})
    PS.log("connecté au compte", "RÉEL" if reel else "démo", a.login, a.balance, a.currency,
           f"(plafonds : {au.get('perte_max_trade')} {a.currency}/trade, {au.get('perte_max_jour')} {a.currency}/jour, {au.get('lot_max')} lot max)" if reel else "")
    return True


_reglages = PS.reglages


def plafonds():
    """Pertes max en argent : celles réglées par l'utilisateur dans l'app (reglages.json « plafonds »), sinon celles par défaut."""
    p = {k: REEL.get(k) for k in ("perte_max_trade", "perte_max_jour", "lot_max")}
    p.update(_reglages().get("plafonds") or {})
    return p


_taille_lot = PS.taille_lot
def taille_lot(symbole, sens, prix, sl, risque_pct):
    lot = _taille_lot(symbole, sens, prix, sl, risque_pct)
    if not REEL["actif"]:
        return lot
    info = mt5.symbol_info(symbole); pas = info.volume_step or 0.01
    pl = plafonds()
    lot = min(lot, float(pl.get("lot_max") or 1.0))
    perte_1lot = abs(mt5.order_calc_profit(mt5.ORDER_TYPE_BUY if sens == 1 else mt5.ORDER_TYPE_SELL, symbole, 1.0, prix, sl) or 0)
    plafond = float(pl.get("perte_max_trade") or 100)
    # 17/11 : garde-fou en % du compte (10 % par défaut) — avec 100 €, jamais plus de 10 € risqués sur un trade
    a = mt5.account_info()
    if not a or a.equity <= 0:
        PS.log(f"RÉEL : {symbole} ignoré, le compte est vide")
        return 0.0
    part = float(pl.get("part_max_pct") or 10)
    plafond = min(plafond, a.equity * part / 100)
    if perte_1lot <= 0:   # 17/11 : perte au stop inconnue -> on ne prend pas le risque
        PS.log(f"RÉEL : {symbole} ignoré, impossible de calculer la perte au stop")
        return 0.0
    if perte_1lot > 0 and lot * perte_1lot > plafond:
        lot = int(plafond / perte_1lot / pas) * pas
    if lot < info.volume_min or (perte_1lot and info.volume_min * perte_1lot > plafond):
        PS.log(f"RÉEL : {symbole} ignoré, même le plus petit lot perdrait {info.volume_min * perte_1lot:.2f} au stop (maximum autorisé : {plafond:.2f})")
        return 0.0
    return round(lot, 2)


def reglages():
    r = _reglages()
    if REEL["actif"]:   # perte max du jour aussi en argent : le plus prudent des deux
        a = mt5.account_info()
        if a and a.equity > 0:
            r["perte_max_jour_pct"] = min(r["perte_max_jour_pct"], float(plafonds().get("perte_max_jour") or 300) / a.equity * 100)
    return r


_envoyer = PS.envoyer
def envoyer(req):
    if REEL["actif"] and req.get("action") == mt5.TRADE_ACTION_DEAL and not req.get("position") and not req.get("volume"):
        return None   # lot 0 : trade refusé par les plafonds
    return _envoyer(req)


PS.connecter = connecter
PS.taille_lot = taille_lot
PS.reglages = reglages
PS.envoyer = envoyer

if __name__ == "__main__":
    PS.log("robot du compte", ID)
    PS.main()
