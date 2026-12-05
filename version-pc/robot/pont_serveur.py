"""BillyGold — ROBOT sur le serveur (Wine + Python Windows + MetaTrader5). COMPTE DÉMO UNIQUEMENT.
- Plusieurs marchés (seulement ceux validés par les tests), une position max par marché + plafond total.
- Échéance, risque, perte max du jour, créneaux horaires, pause pendant les annonces : réglables (reglages.json).
- Commandes d'urgence depuis l'app (commandes.json) : fermer une position, tout fermer, tout couper.
- Ne trade que les bougies clôturées après le démarrage ou après un changement de réglage.
- Écrit l'état réel du compte (etat_mt5.json) + les bougies pour les graphiques (bougies/<symbole>.json)."""
import json, os, sys, time, traceback
sys.path.insert(0, r"Z:\opt\billysoft\billygold")
import MetaTrader5 as mt5
import strategie_prod as P
import tactiques as T

DOSSIER = r"Z:\opt\billysoft\billygold"
ETAT = os.path.join(DOSSIER, "etat_mt5.json")
MEMOIRE = os.path.join(DOSSIER, "memoire_robot.json")
REGLAGES = os.path.join(DOSSIER, "reglages.json")
COMMANDES = os.path.join(DOSSIER, "commandes.json")
ANNONCES = os.path.join(DOSSIER, "annonces.json")
JOURNAL = os.path.join(DOSSIER, "journal.json")
DOSSIER_BOUGIES = os.path.join(DOSSIER, "bougies")
COMPTE = r"C:\Python311\mt5_compte.json"
TERMINAL = r"C:\Program Files\MetaTrader 5\terminal64.exe"
MAGIC = 770013  # mode simple (ancienne stratégie)
MAGICS = {MAGIC} | set(T.MAGICS.values())  # + un numéro par tactique du mode équipe
TOUT_COMPTE = False   # 17/11 : compte RÉEL -> gains/pertes de TOUT le compte (trades du robot, fermés à la main, ouverts à la main)
TACTIQUE_DE = {v: T.COURTS[k] for k, v in T.MAGICS.items()}
LOT_MAX = 5.0
POSITIONS_MAX = 5
ECHEANCES = {"M30": mt5.TIMEFRAME_M30, "H1": mt5.TIMEFRAME_H1, "H4": mt5.TIMEFRAME_H4}
DUREES = {"M30": 1800, "H1": 3600, "H4": 14400}
NOMS = {"XAUUSD": "Or", "XAGUSD": "Argent", "EURUSD": "Euro / Dollar", "GBPUSD": "Livre / Dollar",
        "USDJPY": "Dollar / Yen", "AUDUSD": "Dollar australien", "USDCHF": "Dollar / Franc suisse",
        "US500": "S&P 500", "US30": "Dow Jones", "USTEC": "Nasdaq 100", "DE40": "DAX allemand"}
DEVISES = {"XAUUSD": ["USD", "CAD"], "XAGUSD": ["USD", "CAD"],   # 16/11 : Billy veut aussi la pause pendant les annonces canadiennes
           "EURUSD": ["EUR", "USD"], "GBPUSD": ["GBP", "USD"],
           "USDJPY": ["USD", "JPY"], "AUDUSD": ["AUD", "USD"], "USDCHF": ["USD", "CHF"],
           "US500": ["USD"], "US30": ["USD"], "USTEC": ["USD"], "DE40": ["EUR"]}
DEFAUT_REGLAGES = {"echeance": "H4", "actif": True, "risque_pct": 1.0, "perte_max_jour_pct": 3.0,
                   "pause_annonces": True, "annonces_minutes": 30,
                   "horaires": {"actif": False, "debut": 8, "fin": 22}, "marches": {"XAUUSD": True}, "mode": "equipe", "securiser": True}


def log(*a):
    print(time.strftime("%Y-%m-%d %H:%M:%S"), *a, flush=True)


def lire(chemin, defaut):
    try:
        return json.load(open(chemin, encoding="utf-8"))
    except Exception:
        return defaut


def ecrire(chemin, obj):
    """Écriture atomique. Sous Windows, os.replace échoue si le serveur lit le
    fichier au même instant : on réessaie un court moment."""
    tmp = chemin + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False)
    for essai in range(20):
        try:
            os.replace(tmp, chemin)
            return
        except PermissionError:
            if essai == 19:
                raise
            time.sleep(0.05)


def date_fichier(chemin):
    try:
        return os.stat(chemin).st_mtime_ns
    except OSError:
        return 0


def attendre(mem, reglages_vus, duree=15.0, pas=0.2):
    """Pause entre deux tours, coupée net dès qu'une commande de l'app arrive (fermer, encaisser, tout couper…)
    ou qu'un réglage change : le robot réagit en une fraction de seconde au lieu d'attendre la fin des 15 s.
    reglages_vus = date du fichier de réglages relevée AVANT le tour (un changement pendant le tour n'est pas raté)."""
    fin = time.time() + duree
    cmd_vue = None
    while time.time() < fin:
        if date_fichier(REGLAGES) != reglages_vus:
            return
        d = date_fichier(COMMANDES)
        if d != cmd_vue:
            cmd_vue = d
            if lire(COMMANDES, {}).get("id", 0) > mem.get("commande_id", 0):
                return
        time.sleep(pas)


def reglages():
    r = dict(DEFAUT_REGLAGES)
    r.update(lire(REGLAGES, {}))
    r["risque_pct"] = min(2.0, max(0.25, float(r.get("risque_pct", 1.0))))
    r["perte_max_jour_pct"] = min(10.0, max(1.0, float(r.get("perte_max_jour_pct", 3.0))))
    if r.get("echeance") not in ECHEANCES:
        r["echeance"] = "H4"
    return r


def heure_paris(t=None):
    """Heure de Paris (UTC+1, UTC+2 l'été : dernier dimanche de mars -> dernier dimanche d'octobre, 1 h UTC)."""
    t = time.time() if t is None else t
    g = time.gmtime(t)

    def dernier_dimanche(mois):
        for j in range(31, 24, -1):
            try:
                ts = time.mktime((g.tm_year, mois, j, 1, 0, 0, 0, 0, 0)) - time.timezone
            except OverflowError:
                continue
            if time.gmtime(ts).tm_mon == mois and time.gmtime(ts).tm_wday == 6:
                return ts
        return 0
    ete = dernier_dimanche(3) <= t < dernier_dimanche(10)
    return time.gmtime(t + (7200 if ete else 3600))


def connecter():
    c = json.load(open(COMPTE))
    if not mt5.initialize(path=TERMINAL, login=c["login"], password=c["password"], server=c["server"], timeout=120000):
        log("connexion MT5 impossible", mt5.last_error())
        return False
    a = mt5.account_info()
    if a is None or a.trade_mode != mt5.ACCOUNT_TRADE_MODE_DEMO:
        log("SÉCURITÉ : ce n'est pas un compte démo -> arrêt")
        mt5.shutdown()
        sys.exit(2)
    log("connecté au compte démo", a.login, a.balance, a.currency)
    return True


def bougies(symbole, echeance, n=400, avec_courante=False):
    r = mt5.copy_rates_from_pos(symbole, ECHEANCES[echeance], 0, n)
    if r is None or len(r) < 260:
        return []
    out = [{"t": int(x["time"]), "open": float(x["open"]), "high": float(x["high"]),
            "low": float(x["low"]), "close": float(x["close"]), "volume": float(x["tick_volume"])} for x in r]
    return out if avec_courante else out[:-1]  # bougie en cours retirée pour décider


# Graphique de l'app (11/11) : long historique dans plusieurs unités de temps, bougie en cours comprise.
# Fichier bougies/<SYM>_<UNITE>.json, réécrit toutes les GRAPH_PAUSE secondes (le prix en direct vient de l'état).
GRAPH_UNITES = {"M15": (mt5.TIMEFRAME_M15, 3000), "H1": (mt5.TIMEFRAME_H1, 3000), "H4": (mt5.TIMEFRAME_H4, 3000),
                "D1": (mt5.TIMEFRAME_D1, 3000), "W1": (mt5.TIMEFRAME_W1, 1500)}
GRAPH_PAUSE = 60
GRAPH_VU = {}


def exporter_graphique(symbole):
    if time.time() - GRAPH_VU.get(symbole, 0) < GRAPH_PAUSE:
        return
    GRAPH_VU[symbole] = time.time()
    info = mt5.symbol_info(symbole)
    chiffres = info.digits if info else 5
    for nom, (tf, n) in GRAPH_UNITES.items():
        try:
            r = mt5.copy_rates_from_pos(symbole, tf, 0, n)
            if r is None or len(r) == 0:
                continue
            ecrire(os.path.join(DOSSIER_BOUGIES, f"{symbole}_{nom}.json"),
                   {"symbole": symbole, "echeance": nom, "chiffres": chiffres,
                    "bougies": [{"t": int(x["time"]), "open": round(float(x["open"]), chiffres),
                                 "high": round(float(x["high"]), chiffres), "low": round(float(x["low"]), chiffres),
                                 "close": round(float(x["close"]), chiffres)} for x in r]})
        except Exception as ex:
            log("graphique", symbole, nom, ex)


def nbg(bgs):
    """Nombre de bougies envoyées au graphique : une semaine (8 jours pour garder le lundi), 120 minimum."""
    if not bgs:
        return 0
    lim = bgs[-1]["t"] - 8 * 86400
    return max(120, sum(1 for b in bgs if b["t"] >= lim))


def noter(entree):
    """Journal des décisions du robot (300 dernières)."""
    j = lire(JOURNAL, [])
    j.insert(0, entree)
    ecrire(JOURNAL, j[:600])


def mes_positions():
    return [p for p in (mt5.positions_get() or []) if p.magic in MAGICS]


def envoyer(demande):
    r = None
    for remplissage in (mt5.ORDER_FILLING_IOC, mt5.ORDER_FILLING_FOK, mt5.ORDER_FILLING_RETURN):
        demande["type_filling"] = remplissage
        r = mt5.order_send(demande)
        if r is not None and r.retcode != 10030:
            return r
    return r


SECURISER_ATR = 1.5  # testé au labo : moitié encaissée à +1,5 ATR puis stop à l'entrée
SECURISER_EUROS = 100  # règle de Billy (16/11) : dès +100 € de profit sur une position -> moitié encaissée + stop à l'entrée


def securiser(reg, mem):
    """Mode « sécuriser les gains » : quand un trade a avancé de 1,5 ATR OU dépasse +100 € de profit
    (le premier des deux), on encaisse la moitié et on remonte le stop au prix d'entrée
    -> ce trade ne peut plus devenir perdant."""
    if not reg.get("securiser", True):
        return
    gestion = mem.setdefault("gestion", {})
    for p in mes_positions():
        g = gestion.get(str(p.ticket))
        if g and g.get("fait"):
            continue
        s = 1 if p.type == mt5.POSITION_TYPE_BUY else -1
        avance = (p.price_current - p.price_open) * s
        par_atr = bool(g) and g.get("atr", 0) > 0 and avance >= SECURISER_ATR * g["atr"]
        seuil = float(reg.get("securiser_euros", SECURISER_EUROS) or 0)
        par_euros = seuil > 0 and p.profit >= seuil and avance > 0
        if not (par_atr or par_euros):
            continue
        if not g:  # position sans suivi (ouverte à la main, ou avant la règle) : on la prend en charge
            g = gestion.setdefault(str(p.ticket), {"atr": 0, "fait": False, "t": int(time.time())})
        texte_regle = f"+{p.profit:.0f} € dépassé (règle des {seuil:.0f} €)" if par_euros and not par_atr else None
        info = mt5.symbol_info(p.symbol)
        pas = info.volume_step or 0.01
        moitie = round(int((p.volume / 2) / pas + 1e-9) * pas, 2)
        texte = g.setdefault("texte", [])
        if texte_regle and texte_regle not in texte:
            texte.append(texte_regle)
        if not g.get("moitie") and moitie >= info.volume_min and p.volume - moitie >= info.volume_min - 1e-9:
            t = mt5.symbol_info_tick(p.symbol)
            r = envoyer({"action": mt5.TRADE_ACTION_DEAL, "symbol": p.symbol, "volume": moitie,
                         "type": mt5.ORDER_TYPE_SELL if s == 1 else mt5.ORDER_TYPE_BUY, "position": p.ticket,
                         "price": t.bid if s == 1 else t.ask, "deviation": 80, "magic": p.magic,
                         "comment": "BG securise", "type_time": mt5.ORDER_TIME_GTC})
            ok = r is not None and r.retcode == mt5.TRADE_RETCODE_DONE
            log("SÉCURISER moitié", p.symbol, p.ticket, moitie, "->", r.retcode if r else None)
            if ok:
                texte.append(f"moitié encaissée ({moitie} lot)")
            g["moitie"] = True  # une seule tentative de fermeture partielle
        r2 = mt5.order_send({"action": mt5.TRADE_ACTION_SLTP, "symbol": p.symbol, "position": p.ticket,
                             "sl": round(p.price_open, info.digits), "tp": p.tp, "magic": p.magic})
        log("SÉCURISER stop à l'entrée", p.ticket, "->", r2.retcode if r2 else mt5.last_error())
        if r2 is not None and r2.retcode == mt5.TRADE_RETCODE_DONE:
            texte.append(f"stop remonté à l'entrée ({p.price_open})")
        else:
            g["essais"] = g.get("essais", 0) + 1
            if g["essais"] < 20:
                continue  # on réessaie au prochain tour (15 s)
        g["fait"] = True
        noter({"t": int(time.time()), "symbole": p.symbol, "nom": NOMS.get(p.symbol, p.symbol),
               "echeance": mem.get("echeances", {}).get(str(p.ticket)), "prix": p.price_current,
               "tactique": TACTIQUE_DE.get(p.magic), "decision": "securise",
               "titre": f"{TACTIQUE_DE.get(p.magic, 'Robot')} · gains sécurisés",
               "raison": " · ".join(texte) + " — ce trade ne peut plus finir en perte."})
    vivants = {str(p.ticket) for p in mes_positions()}
    for k in list(gestion):
        if k not in vivants and gestion[k].get("fait") is not None and time.time() - gestion[k].get("t", 0) > 86400 * 30:
            gestion.pop(k)


def montant_a(p, niveau):
    """Gain/perte (devise du compte) si la position se ferme au niveau donné (stop ou objectif)."""
    if not niveau:
        return None
    try:
        v = mt5.order_calc_profit(mt5.ORDER_TYPE_BUY if p.type == mt5.POSITION_TYPE_BUY else mt5.ORDER_TYPE_SELL,
                                  p.symbol, p.volume, p.price_open, niveau)
        return round(v + p.swap, 2) if v is not None else None
    except Exception:
        return None


def taille_lot(symbole, sens, prix, sl, risque_pct):
    a = mt5.account_info(); info = mt5.symbol_info(symbole)
    risque = a.equity * risque_pct / 100
    perte_1lot = mt5.order_calc_profit(mt5.ORDER_TYPE_BUY if sens == 1 else mt5.ORDER_TYPE_SELL, symbole, 1.0, prix, sl)
    if not perte_1lot:
        return info.volume_min
    pas = info.volume_step or 0.01
    lot = risque / abs(perte_1lot)
    lot = max(info.volume_min, min(LOT_MAX, info.volume_max, round(lot / pas) * pas))
    return round(lot, 2)


def ouvrir(symbole, echeance, sens, atr, conf, prof, reg, mem, risque=None, magic=MAGIC, nom="", manuel=False):
    t = mt5.symbol_info_tick(symbole)
    info = mt5.symbol_info(symbole)
    prix = t.ask if sens == 1 else t.bid
    sl, tp = P.niveaux(prix, sens, atr, prof)
    sl, tp = round(sl, info.digits), round(tp, info.digits)
    lot = taille_lot(symbole, sens, prix, sl, reg["risque_pct"] if risque is None else risque)
    r = envoyer({"action": mt5.TRADE_ACTION_DEAL, "symbol": symbole, "volume": lot,
                 "type": mt5.ORDER_TYPE_BUY if sens == 1 else mt5.ORDER_TYPE_SELL, "price": prix,
                 "sl": sl, "tp": tp, "deviation": 50, "magic": magic,
                 "comment": (("BGM " if manuel else "BG ") + nom + " " + echeance)[:31],
                 "type_time": mt5.ORDER_TIME_GTC})
    log("ORDRE", symbole, "ACHAT" if sens == 1 else "VENTE", lot, "lot à", prix, "SL", sl, "TP", tp, "->",
        r.retcode if r else None, r.comment if r else mt5.last_error())
    if r is not None and r.retcode == mt5.TRADE_RETCODE_DONE:
        mem.setdefault("conf", {})[str(r.order)] = conf
        mem.setdefault("echeances", {})[str(r.order)] = echeance
        mem.setdefault("gestion", {})[str(r.order)] = {"atr": atr, "fait": False, "t": int(time.time())}
        return True, f"{'Achat' if sens == 1 else 'Vente'} de {lot} lot à {prix} · stop {sl} · objectif {tp}"
    return False, f"ordre refusé par le courtier ({r.comment if r else mt5.last_error()})"


def fermer(p, raison):
    t = mt5.symbol_info_tick(p.symbol)
    achat = p.type == mt5.POSITION_TYPE_BUY
    r = envoyer({"action": mt5.TRADE_ACTION_DEAL, "symbol": p.symbol, "volume": p.volume,
                 "type": mt5.ORDER_TYPE_SELL if achat else mt5.ORDER_TYPE_BUY, "position": p.ticket,
                 "price": t.bid if achat else t.ask, "deviation": 80, "magic": p.magic,
                 "comment": "BillyGold " + raison, "type_time": mt5.ORDER_TIME_GTC})
    log("FERMETURE", p.symbol, p.ticket, raison, "->", r.retcode if r else None, r.comment if r else mt5.last_error())


def stop_a_l_entree(p, mem):
    """Remonte le stop au prix d'entrée si la position est en gain (le reste ne peut plus finir en perte)."""
    info = mt5.symbol_info(p.symbol)
    achat = p.type == mt5.POSITION_TYPE_BUY
    t = mt5.symbol_info_tick(p.symbol)
    prix = t.bid if achat else t.ask
    if (prix - p.price_open) * (1 if achat else -1) <= 0:
        log("STOP À L'ENTRÉE refusé (position pas en gain)", p.ticket)
        return False
    if (p.sl >= p.price_open) if achat else (0 < p.sl <= p.price_open):
        return True   # déjà fait
    r = mt5.order_send({"action": mt5.TRADE_ACTION_SLTP, "symbol": p.symbol, "position": p.ticket,
                        "sl": round(p.price_open, info.digits), "tp": p.tp, "magic": p.magic})
    ok = r is not None and r.retcode == mt5.TRADE_RETCODE_DONE
    log("STOP À L'ENTRÉE", p.ticket, "->", r.retcode if r else mt5.last_error())
    if ok:
        g = mem.setdefault("gestion", {}).setdefault(str(p.ticket), {"atr": 0, "fait": False, "t": int(time.time())})
        g["fait"] = True
    return ok


def encaisser_moitie(p, mem):
    """Bouton « Encaisser la moitié » de l'app : ferme la moitié du lot ; si le trade est en gain,
    remonte aussi le stop au prix d'entrée (le reste ne peut plus finir en perte)."""
    info = mt5.symbol_info(p.symbol)
    pas = info.volume_step or 0.01
    moitie = round(int((p.volume / 2) / pas + 1e-9) * pas, 2)
    achat = p.type == mt5.POSITION_TYPE_BUY
    texte = []
    if moitie < info.volume_min or p.volume - moitie < info.volume_min - 1e-9:
        # 19/11 (Billy) : lot trop petit -> on NE ferme PAS le trade, on refuse simplement
        log("MOITIÉ refusée (lot trop petit)", p.symbol, p.ticket, p.volume)
        return "trop_petit"
    t = mt5.symbol_info_tick(p.symbol)
    r = envoyer({"action": mt5.TRADE_ACTION_DEAL, "symbol": p.symbol, "volume": moitie,
                 "type": mt5.ORDER_TYPE_SELL if achat else mt5.ORDER_TYPE_BUY, "position": p.ticket,
                 "price": t.bid if achat else t.ask, "deviation": 80, "magic": p.magic,
                 "comment": "BG moitie manuel", "type_time": mt5.ORDER_TIME_GTC})
    log("MOITIÉ manuelle", p.symbol, p.ticket, moitie, "->", r.retcode if r else None)
    if r is None or r.retcode != mt5.TRADE_RETCODE_DONE:
        return
    texte.append(f"moitié encaissée à la main ({moitie} lot)" if moitie < p.volume else "position trop petite : fermée en entier")
    g = mem.setdefault("gestion", {}).setdefault(str(p.ticket), {"atr": 0, "fait": False, "t": int(time.time())})
    g["moitie"] = True  # le robot ne recoupera pas une 2e fois
    if moitie < p.volume:
        t = mt5.symbol_info_tick(p.symbol)
        prix = t.bid if achat else t.ask
        en_gain = (prix - p.price_open) * (1 if achat else -1) > 0
        deja = (p.sl >= p.price_open) if achat else (0 < p.sl <= p.price_open)
        if en_gain and not deja:
            r2 = mt5.order_send({"action": mt5.TRADE_ACTION_SLTP, "symbol": p.symbol, "position": p.ticket,
                                 "sl": round(p.price_open, info.digits), "tp": p.tp, "magic": p.magic})
            if r2 is not None and r2.retcode == mt5.TRADE_RETCODE_DONE:
                texte.append(f"stop remonté à l'entrée ({p.price_open})")
                g["fait"] = True
    noter({"t": int(time.time()), "symbole": p.symbol, "nom": NOMS.get(p.symbol, p.symbol),
           "echeance": mem.get("echeances", {}).get(str(p.ticket)), "prix": p.price_current,
           "tactique": TACTIQUE_DE.get(p.magic), "decision": "securise",
           "titre": f"{TACTIQUE_DE.get(p.magic, 'Robot')} · moitié encaissée",
           "raison": " · ".join(texte)})


DEMANDE = None          # trade demandé à la main depuis l'app (bouton sous une tactique) : exécuté dans le tour qui suit
DEMANDE_MAX_AGE = 60    # secondes : une demande plus vieille est refusée (le prix a bougé, on ne lance rien en retard)


def lancer_a_la_main(m, symbole, ech, pos_m, bloque_jour, annonce, reg, mem, ouvreur, permis=(1, -1), positions_max=None):
    """Bouton « Lancer maintenant » de l'app : ouvre tout de suite un trade pour la tactique m, sans attendre la fin
    de la bougie. Même stop, même objectif et même taille que la tactique (ouvreur(sens) -> (ok, texte)).
    Garde-fous gardés : robot en pause, perte max du jour, une seule position par tactique, nombre max de positions.
    Renvoie True si la demande concernait cette tactique (qu'elle ait abouti ou non)."""
    global DEMANDE
    d = DEMANDE
    if not d or d.get("tactique") != m["id"] or d.get("symbole") != symbole:
        return False
    DEMANDE = None
    sens = d.get("sens")
    mot = "ACHAT" if sens == 1 else "VENTE"
    ok, refus = False, None
    if sens not in (1, -1):
        refus = "sens inconnu"
    elif not reg["actif"]:
        refus = "le robot est en pause : rallume-le d'abord"
    elif bloque_jour:
        refus = f"perte max du jour atteinte (-{reg['perte_max_jour_pct']} %)"
    elif pos_m:
        refus = "cette tactique a déjà une position ouverte"
    elif positions_max and len(mes_positions()) >= positions_max:
        refus = f"déjà {positions_max} positions ouvertes"
    elif sens not in permis:
        refus = "cette tactique n'a été testée qu'à l'achat" if sens == -1 else "cette tactique n'a été testée qu'à la vente"
    if refus:
        texte = refus
    else:
        try:
            ok, texte = ouvreur(sens)
        except Exception as ex:
            ok, texte = False, f"erreur pendant l'envoi de l'ordre ({ex})"
        if ok and annonce:
            texte += f" · attention, annonce proche : {annonce.get('titre', '')}"
    log("LANCER à la main", symbole, m["nom"], mot, "->", "OK" if ok else "refusé", texte)
    t = mt5.symbol_info_tick(symbole)
    noter({"t": int(time.time()), "symbole": symbole, "nom": NOMS.get(symbole, symbole), "echeance": ech,
           "prix": round(t.bid, 5) if t else None, "tactique": m["nom"],
           "decision": ("achat" if sens == 1 else "vente") if ok else ("ignoré" if refus else "erreur"),
           "titre": f"{m['nom']} · {mot} " + ("lancé à la main" if ok else "à la main refusé"), "raison": texte})
    mem["resultat"] = {"id": d["id"], "ok": ok, "texte": f"{m['nom']} : {texte}" if ok else f"Pas lancé : {texte}."}
    return True


def demande_sans_suite(mem):
    """Fin du tour : la demande ne correspondait à aucune tactique en service -> on le dit à l'app, rien n'est gardé."""
    global DEMANDE
    if DEMANDE:
        mem["resultat"] = {"id": DEMANDE["id"], "ok": False,
                           "texte": "Pas lancé : cette tactique ne tourne pas en ce moment."}
        DEMANDE = None


def traiter_commandes(mem):
    global DEMANDE
    DEMANDE = None      # une demande qui n'a pas pu être traitée au tour d'avant n'est jamais rejouée plus tard
    c = lire(COMMANDES, {})
    if not c or c.get("id", 0) <= mem.get("commande_id", 0):
        return
    mem["commande_id"] = c["id"]
    action = c.get("action")
    log("commande reçue :", action, c.get("ticket", ""), c.get("tactique", ""))
    if action == "lancer":
        if time.time() - c.get("t", 0) > DEMANDE_MAX_AGE:
            mem["resultat"] = {"id": c["id"], "ok": False, "texte": "Pas lancé : la demande est arrivée trop tard, recommence."}
        else:
            DEMANDE = {"id": c["id"], "tactique": c.get("tactique"), "symbole": c.get("symbole"), "sens": c.get("sens")}
        return
    if action == "fermer":
        for p in mes_positions():
            if p.ticket == c.get("ticket"):
                fermer(p, "manuel")
    elif action == "moitie":
        for p in mes_positions():
            if p.ticket == c.get("ticket"):
                if encaisser_moitie(p, mem) == "trop_petit":
                    mem["resultat"] = {"id": c["id"], "ok": False,
                                       "texte": f"Impossible d'encaisser la moitié : lot trop petit ({p.volume} lot). Le trade reste ouvert."}
    elif action == "stop_entree":     # admin / app : remonter le stop au prix d'entrée (position en gain seulement)
        for p in mes_positions():
            if p.ticket == c.get("ticket"):
                stop_a_l_entree(p, mem)
    elif action == "securiser_maintenant":   # admin : « sécuriser ce compte » (ex. la nuit) — chaque position en gain :
        for p in mes_positions():            # moitié encaissée si pas déjà fait, sinon stop à l'entrée
            s = 1 if p.type == mt5.POSITION_TYPE_BUY else -1
            if (p.price_current - p.price_open) * s <= 0:
                continue
            g = mem.setdefault("gestion", {}).get(str(p.ticket)) or {}
            if not g.get("moitie"):
                if encaisser_moitie(p, mem) == "trop_petit":
                    stop_a_l_entree(p, mem)      # lot trop petit : on protège sans fermer
            else:
                stop_a_l_entree(p, mem)
    elif action in ("fermer_tout", "tout_couper"):
        for p in mes_positions():
            fermer(p, "urgence")
        if action == "tout_couper":
            r = lire(REGLAGES, {})
            r["actif"] = False
            ecrire(REGLAGES, r)


def annonce_proche(symbole, reg, annonces, maintenant):
    if not reg.get("pause_annonces"):
        return None
    marge = int(reg.get("annonces_minutes", 30)) * 60
    for e in annonces:
        if e.get("pays") in DEVISES.get(symbole, ["USD"]) and abs(e.get("t", 0) - maintenant) <= marge:
            return e
    return None


def hors_horaires(reg, maintenant):
    h = reg.get("horaires") or {}
    if not h.get("actif"):
        return False
    heure = heure_paris(maintenant).tm_hour
    debut, fin = int(h.get("debut", 8)), int(h.get("fin", 22))
    return not (debut <= heure < fin) if debut < fin else not (heure >= debut or heure < fin)


def historique(mem):
    debut = mem.get("debut", int(time.time()))
    deals = mt5.history_deals_get(debut - 60, int(time.time()) + 86400) or []
    entrees = {d.position_id: d for d in deals if d.entry == mt5.DEAL_ENTRY_IN and (TOUT_COMPTE or d.magic in MAGICS)}
    trades = []
    comm_comptee = set()
    for d in deals:
        if d.entry not in (mt5.DEAL_ENTRY_OUT, mt5.DEAL_ENTRY_OUT_BY):
            continue
        # 17/11 : un trade du robot fermé À LA MAIN (appli MT5) a un numéro « magic » à 0 : avant il n'était jamais compté
        if not (TOUT_COMPTE or d.magic in MAGICS or d.position_id in entrees):
            continue
        e = entrees.get(d.position_id)
        sens = "ACHAT" if (e.type if e else (1 - d.type)) == mt5.DEAL_TYPE_BUY else "VENTE"
        pnl = d.profit + d.commission + d.swap
        if e and d.position_id not in comm_comptee:   # frais d'entrée comptés une seule fois (même si fermé en 2 fois)
            pnl += e.commission
            comm_comptee.add(d.position_id)
        raison = {mt5.DEAL_REASON_SL: "stop", mt5.DEAL_REASON_TP: "objectif"}.get(d.reason, "fermé")
        if "moitie" in (d.comment or ""):
            raison = "moitié (toi)"
        elif "secur" in (d.comment or ""):
            raison = "moitié encaissée"
        elif "urgence" in (d.comment or ""):
            raison = "urgence"
        elif "manuel" in (d.comment or ""):
            raison = "manuel"
        elif d.magic not in MAGICS and d.reason in (mt5.DEAL_REASON_CLIENT, mt5.DEAL_REASON_MOBILE, mt5.DEAL_REASON_WEB):
            raison = "fermé à la main"
        dec = mem.get("decalage", 7200)  # MT5 donne l'heure du courtier -> heure réelle
        trades.append({"t": int(d.time) - dec, "t_entree": int(e.time) - dec if e else None, "symbole": d.symbol,
                       "nom": NOMS.get(d.symbol, d.symbol), "sens": sens,
                       "entree": round(e.price if e else 0, 5), "sortie": round(d.price, 5),
                       "pnl": round(pnl, 2), "raison": raison, "lot": d.volume,
                       "ticket": d.position_id, "tactique": TACTIQUE_DE.get(e.magic if e else d.magic),
                       "manuel": bool(e and ((e.comment or "").startswith("BGM") or e.magic not in MAGICS))})
    trades.sort(key=lambda x: -x["t"])
    return trades


def tour_equipe(symbole, ech, eq, reg, mem, positions, bloque_jour, hors_heure, annonces, maintenant, decalage, profs):
    """Mode équipe : plusieurs tactiques en même temps sur un marché, une position max par tactique,
    le risque réglé est partagé entre les tactiques."""
    membres = eq["membres"]
    info_m = {"nom": NOMS.get(symbole, symbole), "actif": True, "demande": True, "valide": True, "echeance": ech,
              "mode": "equipe", "verification": eq.get("test"),
              "echeances_validees": sorted(set(profs.get(symbole, {})) | set(T.equipes().get(symbole, {}))),
              "signal": {"sens": "ATTENTE", "conf": 0.0}, "prix": None, "blocage": None}
    mt5.symbol_select(symbole, True)
    t = mt5.symbol_info_tick(symbole)
    info_m["prix"] = round(t.bid, mt5.symbol_info(symbole).digits) if t else None
    bgs = bougies(symbole, ech, n=1000)
    vivant = bougies(symbole, ech, n=1000, avec_courante=True)
    if not bgs or not vivant:
        return info_m
    I, Iv = T.Ind(bgs), T.Ind(vivant)
    i, iv = len(bgs) - 1, len(vivant) - 1
    risque = round(reg["risque_pct"] / len(membres), 3)
    annonce = annonce_proche(symbole, reg, annonces, maintenant)
    if not reg["actif"]:
        info_m["blocage"] = "robot en pause"
    elif bloque_jour:
        info_m["blocage"] = f"perte max du jour atteinte (-{reg['perte_max_jour_pct']} %)"
    elif hors_heure:
        info_m["blocage"] = "hors des horaires choisis"
    elif annonce:
        info_m["blocage"] = f"annonce : {annonce.get('titre', '')}"
    cle = f"{symbole}_{ech}"
    dernieres = mem.setdefault("dernieres", {})
    derniere = bgs[-1]["t"]
    nouvelle = dernieres.get(cle) is not None and derniere > dernieres[cle]
    if dernieres.get(cle) is None or nouvelle:
        dernieres[cle] = derniere
    equipe, sens_global = [], 0
    for m in membres:
        pos_m = next((p for p in positions if p.symbol == symbole and p.magic == m["magic"]), None)
        if lancer_a_la_main(m, symbole, ech, pos_m, bloque_jour, annonce, reg, mem,
                            lambda sens: ouvrir(symbole, ech, sens, I.atr[i], 0.7, {"sl": m["sl"], "tp": m["tp"]}, reg, mem,
                                                risque=risque, magic=m["magic"], nom=m["nom"], manuel=True),
                            positions_max=POSITIONS_MAX):
            pos_m = next((p for p in mes_positions() if p.symbol == symbole and p.magic == m["magic"]), None)
        cv = T.conditions(Iv, iv, m)
        sv = T.signaux(Iv, m)[iv]
        equipe.append({"id": m["id"], "nom": m["nom"], "description": m.get("description", ""),
                       "sl": m["sl"], "tp": m["tp"], "test": m.get("test"), "risque_pct": risque,
                       "achat": cv["achat"], "vente": cv["vente"],
                       "si_maintenant": "ACHAT" if sv == 1 else ("VENTE" if sv == -1 else "RIEN"),
                       "position": pos_m.ticket if pos_m else None, "lancer": ["ACHAT", "VENTE"]})
        s = T.signaux(I, m)[i]
        sens_global = sens_global or s
        if not nouvelle:
            continue
        entree = {"t": derniere + DUREES[ech] - decalage, "symbole": symbole, "nom": info_m["nom"],
                  "echeance": ech, "prix": round(bgs[-1]["close"], 5), "tactique": m["nom"]}
        if s != 0:
            mot = "ACHAT" if s == 1 else "VENTE"
            if info_m["blocage"]:
                entree.update(decision="ignoré", titre=f"{m['nom']} · {mot} ignoré", raison=info_m["blocage"])
            elif pos_m:
                entree.update(decision="ignoré", titre=f"{m['nom']} · {mot} ignoré", raison="cette tactique a déjà une position ouverte")
            elif len(mes_positions()) >= POSITIONS_MAX:
                entree.update(decision="ignoré", titre=f"{m['nom']} · {mot} ignoré", raison=f"déjà {POSITIONS_MAX} positions ouvertes")
            else:
                ok, texte = ouvrir(symbole, ech, s, I.atr[i], 0.7, {"sl": m["sl"], "tp": m["tp"]}, reg, mem,
                                   risque=risque, magic=m["magic"], nom=m["nom"])
                entree.update(decision="achat" if (ok and s == 1) else ("vente" if ok else "erreur"),
                              titre=f"{m['nom']} · " + (("ACHAT pris" if s == 1 else "VENTE prise") if ok else "ordre refusé"),
                              raison=texte)
        else:
            _, resume, manque = T.raison_sans_trade(T.conditions(I, i, m))
            entree.update(decision="rien", titre=f"{m['nom']} · pas de trade", raison=resume, manque=manque)
        noter(entree)
    info_m["signal"] = {"sens": "ACHAT" if sens_global == 1 else ("VENTE" if sens_global == -1 else "ATTENTE"),
                        "conf": 0.7 if sens_global else 0.0}
    sm = next((e["si_maintenant"] for e in equipe if e["si_maintenant"] != "RIEN"), "RIEN")
    nb = len(positions)
    info_m["conditions"] = {
        "achat": equipe[0]["achat"], "vente": equipe[0]["vente"], "si_maintenant": sm, "equipe": equipe,
        "robot": [
            {"texte": "Robot actif", "ok": bool(reg["actif"]), "detail": ""},
            {"texte": f"Moins de {POSITIONS_MAX} positions ouvertes", "ok": nb < POSITIONS_MAX, "detail": f"{nb} ouverte(s)"},
            {"texte": "Perte max du jour non atteinte", "ok": not bloque_jour, "detail": f"limite -{reg['perte_max_jour_pct']} %"},
            {"texte": "Pas de grosse annonce en ce moment", "ok": annonce is None, "detail": annonce.get("titre", "") if annonce else ""},
            {"texte": "Dans tes horaires de trading", "ok": not hors_heure, "detail": "" if (reg.get("horaires") or {}).get("actif") else "horaires désactivés"},
        ]}
    rep = next((m for m in membres if m["id"] in ("pullback", "croisement_rsi")), None)
    ef, el = (T.aplatir(rep["params"])[:2] if rep else (20, 50))
    ecrire(os.path.join(DOSSIER_BOUGIES, f"{symbole}.json"),
           {"symbole": symbole, "echeance": ech, "bougies": bgs[-nbg(bgs):],
            "ema_f": [round(x, 5) for x in I.ema(ef)[-nbg(bgs):]], "ema_l": [round(x, 5) for x in I.ema(el)[-nbg(bgs):]]})
    info_m["prochaine_analyse"] = bgs[-1]["t"] + 2 * DUREES[ech] - decalage
    return info_m


def tour(mem):
    a = mt5.account_info()
    if a is None:
        raise RuntimeError("terminal déconnecté")
    traiter_commandes(mem)
    reg = reglages()
    securiser(reg, mem)
    maintenant = int(time.time())
    t_ref = mt5.symbol_info_tick("XAUUSD")
    if t_ref:
        ecart = t_ref.time - maintenant
        arrondi = round(ecart / 1800) * 1800
        # seul un décalage de courtier plausible est accepté (GMT+2 l'hiver, GMT+3 l'été) : quand le marché est fermé,
        # le dernier prix est vieux de plusieurs heures et donnait un faux décalage (-73800 s le 14/11) qui décalait
        # toutes les dates des trades -> le calendrier changeait tout seul
        if abs(ecart - arrondi) < 90 and arrondi in (7200, 10800):
            mem["decalage"] = arrondi
    decalage = mem.get("decalage", 7200)
    jour = time.strftime("%Y-%m-%d", heure_paris(maintenant))   # 20/11 : la journée commence à minuit heure de PARIS (avant : minuit UTC = 1 h)
    if mem.get("jour") != jour:
        mem["jour"] = jour; mem["equity_jour"] = a.equity
    bloque_jour = a.equity < mem["equity_jour"] * (1 - reg["perte_max_jour_pct"] / 100)
    hors_heure = hors_horaires(reg, maintenant)
    annonces = lire(ANNONCES, [])
    profs = P.profils_marches()
    demandes = reg.get("marches") or {"XAUUSD": True}
    positions = mes_positions()
    par_symbole = {p.symbol: p for p in positions}
    marches = {}
    os.makedirs(DOSSIER_BOUGIES, exist_ok=True)

    eqs = T.equipes() if reg.get("mode", "equipe") == "equipe" else {}
    for symbole in sorted(set(list(profs) + ["XAUUSD"])):
        if reg["echeance"] in eqs.get(symbole, {}) and demandes.get(symbole):
            marches[symbole] = tour_equipe(symbole, reg["echeance"], eqs[symbole][reg["echeance"]], reg, mem, positions,
                                           bloque_jour, hors_heure, annonces, maintenant, decalage, profs)
            continue
        ech = P.echeance_pour(symbole, reg["echeance"])
        prof = P.profil(ech, symbole) if ech else None
        valide = prof is not None
        actif_ici = bool(demandes.get(symbole)) and valide
        stats = (profs.get(symbole, {}).get(ech) or {}).get("verification") if ech else None
        info_m = {"nom": NOMS.get(symbole, symbole), "actif": actif_ici, "demande": bool(demandes.get(symbole)),
                  "valide": valide, "echeance": ech, "verification": stats,
                  "echeances_validees": list(profs.get(symbole, {}).keys()),
                  "signal": {"sens": "ATTENTE", "conf": 0.0}, "prix": None, "blocage": None}
        eq_ici = eqs.get(symbole, {}).get(reg["echeance"])
        if eq_ici:   # marché éteint mais qui a une ÉQUIPE à cette échéance : on montre les chiffres de l'équipe
            info_m.update(echeance=reg["echeance"], verification=eq_ici.get("test"), mode="equipe",
                          echeances_validees=sorted(set(info_m["echeances_validees"]) | set(eqs.get(symbole, {}))))
        if not actif_ici:
            marches[symbole] = info_m
            continue
        mt5.symbol_select(symbole, True)
        t = mt5.symbol_info_tick(symbole)
        info_m["prix"] = round(t.bid, mt5.symbol_info(symbole).digits) if t else None
        bgs = bougies(symbole, ech)
        if bgs:
            ind = P.indicateurs(bgs, prof)
            sens, conf = P.signal(ind, len(bgs) - 1, prof)
            info_m["signal"] = {"sens": "ACHAT" if sens == 1 else ("VENTE" if sens == -1 else "ATTENTE"), "conf": conf}
            cle = f"{symbole}_{ech}"
            dernieres = mem.setdefault("dernieres", {})
            derniere = bgs[-1]["t"]
            annonce = annonce_proche(symbole, reg, annonces, maintenant)
            if not reg["actif"]:
                info_m["blocage"] = "robot en pause"
            elif bloque_jour:
                info_m["blocage"] = f"perte max du jour atteinte (-{reg['perte_max_jour_pct']} %)"
            elif hors_heure:
                info_m["blocage"] = "hors des horaires choisis"
            elif annonce:
                info_m["blocage"] = f"annonce : {annonce.get('titre', '')}"
            # conditions en direct (« si la bougie fermait maintenant ») + conditions du robot
            vivant = bougies(symbole, ech, avec_courante=True)
            if vivant:
                ind_v = P.indicateurs(vivant, prof)
                conds = P.conditions(ind_v, len(vivant) - 1, prof)
                sv, _ = P.signal(ind_v, len(vivant) - 1, prof)
                conds["si_maintenant"] = "ACHAT" if sv == 1 else ("VENTE" if sv == -1 else "RIEN")
                conds["robot"] = [
                    {"texte": "Robot actif", "ok": bool(reg["actif"]), "detail": ""},
                    {"texte": "Pas déjà de position sur ce marché", "ok": symbole not in par_symbole, "detail": ""},
                    {"texte": f"Moins de {POSITIONS_MAX} positions ouvertes", "ok": len(positions) < POSITIONS_MAX, "detail": f"{len(positions)} ouverte(s)"},
                    {"texte": "Perte max du jour non atteinte", "ok": not bloque_jour, "detail": f"limite -{reg['perte_max_jour_pct']} %"},
                    {"texte": "Pas de grosse annonce en ce moment", "ok": annonce is None, "detail": annonce.get("titre", "") if annonce else ""},
                    {"texte": "Dans tes horaires de trading", "ok": not hors_heure, "detail": "" if (reg.get("horaires") or {}).get("actif") else "horaires désactivés"},
                ]
                info_m["conditions"] = conds
            if dernieres.get(cle) is None:
                dernieres[cle] = derniere  # pas de vieux signal
            elif derniere > dernieres[cle]:
                dernieres[cle] = derniere
                entree = {"t": derniere + DUREES[ech] - decalage, "symbole": symbole, "nom": info_m["nom"],
                          "echeance": ech, "prix": round(bgs[-1]["close"], 5)}
                if sens != 0:
                    if info_m["blocage"]:
                        entree.update(decision="ignoré", titre=f"Signal {'ACHAT' if sens == 1 else 'VENTE'} ignoré",
                                      raison=info_m["blocage"])
                    elif symbole in par_symbole:
                        entree.update(decision="ignoré", titre=f"Signal {'ACHAT' if sens == 1 else 'VENTE'} ignoré",
                                      raison="une position est déjà ouverte sur ce marché")
                    elif len(mes_positions()) >= POSITIONS_MAX:
                        entree.update(decision="ignoré", titre=f"Signal {'ACHAT' if sens == 1 else 'VENTE'} ignoré",
                                      raison=f"déjà {POSITIONS_MAX} positions ouvertes")
                    else:
                        ok, texte = ouvrir(symbole, ech, sens, ind["atr"][-1], conf, prof, reg, mem)
                        entree.update(decision="achat" if (ok and sens == 1) else ("vente" if ok else "erreur"),
                                      titre=("ACHAT pris" if sens == 1 else "VENTE prise") if ok else "Ordre refusé",
                                      raison=texte)
                else:
                    sens_proche, resume, manque = P.raison_sans_trade(P.conditions(ind, len(bgs) - 1, prof))
                    entree.update(decision="rien", titre="Pas de trade", raison=resume,
                                  manque=manque)
                noter(entree)
            # bouton « Lancer » de l'app sur un marché sans équipe (tactique « robot » = la stratégie de ce marché)
            lancer_a_la_main({"id": "robot", "nom": "Robot " + info_m["nom"]}, symbole, ech, par_symbole.get(symbole),
                             bloque_jour, annonce, reg, mem,
                             lambda s_, a_=ind["atr"][-1]: ouvrir(symbole, ech, s_, a_, max(conf, 0.6), prof, reg, mem,
                                                                   nom="Robot", manuel=True),
                             positions_max=POSITIONS_MAX)
            # bougies pour le graphique (120 dernières)
            ecrire(os.path.join(DOSSIER_BOUGIES, f"{symbole}.json"),
                   {"symbole": symbole, "echeance": ech, "bougies": bgs[-nbg(bgs):],
                    "ema_f": [round(x, 5) for x in ind["ef"][-nbg(bgs):]], "ema_l": [round(x, 5) for x in ind["el"][-nbg(bgs):]]})
            # prochaine fin de bougie = moment où le robot décidera (heure réelle)
            info_m["prochaine_analyse"] = bgs[-1]["t"] + 2 * DUREES[ech] - decalage
        marches[symbole] = info_m

    positions = mes_positions()
    pos_liste = []
    for p in positions:
        pos_liste.append({"symbole": p.symbol, "nom": NOMS.get(p.symbol, p.symbol), "ticket": p.ticket,
                          "sens": 1 if p.type == mt5.POSITION_TYPE_BUY else -1, "entree": p.price_open,
                          "sl": p.sl, "tp": p.tp, "taille": p.volume, "profit": round(p.profit + p.swap, 2),
                          "ouvert": int(p.time) - mem.get("decalage", 7200), "prix": p.price_current,
                          "conf": mem.get("conf", {}).get(str(p.ticket), 0),
                          "echeance": mem.get("echeances", {}).get(str(p.ticket)),
                          "tactique": TACTIQUE_DE.get(p.magic), "manuel": (p.comment or "").startswith("BGM"),
                          "au_stop": montant_a(p, p.sl), "a_objectif": montant_a(p, p.tp)})
    if TOUT_COMPTE:   # 17/11 : compte réel -> on affiche aussi les positions ouvertes à la main
        vus = {x["ticket"] for x in pos_liste}
        for p in (mt5.positions_get() or []):
            if p.ticket not in vus:
                pos_liste.append({"symbole": p.symbol, "nom": NOMS.get(p.symbol, p.symbol), "ticket": p.ticket,
                                  "sens": 1 if p.type == mt5.POSITION_TYPE_BUY else -1, "entree": p.price_open,
                                  "sl": p.sl, "tp": p.tp, "taille": p.volume, "profit": round(p.profit + p.swap, 2),
                                  "ouvert": int(p.time) - mem.get("decalage", 7200), "prix": p.price_current, "conf": 0,
                                  "echeance": None, "tactique": None, "manuel": True,
                                  "au_stop": montant_a(p, p.sl), "a_objectif": montant_a(p, p.tp)})
        # le départ = l'argent réellement versé (dépôts - retraits) : le gain affiché est le vrai gain du compte
        verse = sum(d.profit for d in (mt5.history_deals_get(0, int(time.time()) + 86400) or []) if d.type == mt5.DEAL_TYPE_BALANCE)
        if verse > 0:
            mem["depart"] = round(verse, 2)
            mem["pic"] = max(mem.get("pic", 0) or 0, verse)
    or_pos = next((x for x in pos_liste if x["symbole"] == "XAUUSD"), None)
    mem["pic"] = max(mem.get("pic", a.equity), a.equity)
    mem["drawdown"] = round(max(mem.get("drawdown", 0.0), (mem["pic"] - a.equity) / mem["pic"] * 100), 2) if mem["pic"] > 0 else mem.get("drawdown", 0.0)  # 17/11 : compte réel encore vide (0 €)
    courbe = mem.setdefault("courbe", [])
    if not courbe or maintenant - courbe[-1][0] >= 900:
        courbe.append([maintenant, round(a.equity, 2)])
        mem["courbe"] = courbe[-3000:]
    t_or = mt5.symbol_info_tick("XAUUSD")
    ecrire(ETAT, {
        "source": "mt5-demo", "compte": a.login, "devise": a.currency, "depart": mem["depart"],
        "solde": round(a.balance, 2), "equity": round(a.equity, 2), "marge_libre": round(a.margin_free, 2),
        "position": ({"sens": or_pos["sens"], "entree": round(or_pos["entree"], 2), "sl": round(or_pos["sl"], 2),
                      "tp": round(or_pos["tp"], 2), "taille": or_pos["taille"], "conf": or_pos["conf"],
                      "profit": or_pos["profit"]} if or_pos else None),
        "positions": pos_liste, "trades": historique(mem), "courbe": mem["courbe"], "drawdown": mem["drawdown"],
        "maj": maintenant, "spot": round(t_or.bid, 2) if t_or else None,
        "signal": marches.get("XAUUSD", {}).get("signal", {"sens": "ATTENTE", "conf": 0}),
        "connecte": True, "reglages": reg, "marches": marches, "decalage_serveur": decalage,
        # 16/11 : bouton « Algo Trading » du terminal (coupé après une mise à jour auto de MT5 -> serveur.garde_algo le rallume)
        "algo": bool(getattr(mt5.terminal_info(), "trade_allowed", True)),
        "prochaine_analyse": marches.get("XAUUSD", {}).get("prochaine_analyse"),
        "statut": {"bloque_jour": bloque_jour, "hors_horaires": hors_heure,
                   "equity_debut_jour": round(mem["equity_jour"], 2)},
        "profils": {k: {"verification": v.get("verification")} for k, v in profs.get("XAUUSD", {}).items()},
    })
    for sym in sorted({"XAUUSD"} | {k for k, v in demandes.items() if v}):
        exporter_graphique(sym)
    demande_sans_suite(mem)
    ecrire(MEMOIRE, mem)


def main():
    while not connecter():
        time.sleep(30)
    mem = lire(MEMOIRE, {})
    if "debut" not in mem:
        a = mt5.account_info()
        mem.update({"debut": int(time.time()), "depart": round(a.equity, 2), "pic": a.equity, "drawdown": 0.0})
    # migration v1 -> v2 : la dernière bougie de l'or devient par marché
    if "derniere_bougie" in mem:
        mem.setdefault("dernieres", {})[f"XAUUSD_{mem.get('echeance', 'H4')}"] = mem.pop("derniere_bougie")
    while True:
        reglages_vus = date_fichier(REGLAGES)
        try:
            tour(mem)
        except Exception as ex:
            log("erreur :", ex)
            traceback.print_exc()
            try:
                mt5.shutdown()
            except Exception:
                pass
            time.sleep(20)
            connecter()
        attendre(mem, reglages_vus)   # 15 s, ou tout de suite si une commande / un réglage arrive


if __name__ == "__main__":
    main()
