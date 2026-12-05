"""BillyGold — ROBOT BITCOIN (09/11/2026).

Démo par défaut. Pour le lancer sur un compte réel, mets COMPTE_REEL_BTC=1
dans l'environnement — et lis AVERTISSEMENT.md d'abord. Le bitcoin bouge
beaucoup plus vite que l'or : un stop qui tenait sur XAUUSD ne tient pas ici.

Tourne sous Wine avec le Python Windows, sur un MetaTrader À PART (BlackBull, un compte démo à part) :
le robot et le terminal de l'or ne sont jamais touchés.
Équipe validée par le labo (equipe_btc.json, voir labo_btc.py / labo_btc2.py / equipe_btc.py) :
  - Bollinger (4 h)  : objectif fixe (SL/TP en ATR, posés chez le courtier)
  - ADX (4 h)        : objectif fixe
  - Élan (1 jour)    : PAS d'objectif ; stop qui suit le prix (k x ATR sous le plus haut atteint), sortie quand l'élan casse
Chaque membre : une position max, risque 1 % du capital par trade (comme dans le test), levier plafonné à 2x.
Réutilise les briques éprouvées du robot de l'or (pont_serveur.py) : ordres, fermeture, commandes d'urgence, journal,
historique — avec ses PROPRES fichiers (etat_btc.json, memoire_btc.json, journal_btc.json, reglages_btc.json, commandes_btc.json)."""
import json, os, sys, time, traceback
sys.path.insert(0, r"Z:\opt\billysoft\billygold")
import MetaTrader5 as mt5
import pont_serveur as PS          # importé seulement pour ses fonctions (son main() ne se lance pas)
import tactiques as T
import tactiques_btc as TB

D = PS.DOSSIER
SYM = "BTCUSD"
EQUIPE = os.path.join(D, "equipe_btc.json")

# --- tout ce que le robot de l'or utilise est redirigé vers les fichiers du BTC ---
PS.ETAT = os.path.join(D, "etat_btc.json")
PS.MEMOIRE = os.path.join(D, "memoire_btc.json")
PS.REGLAGES = os.path.join(D, "reglages_btc.json")
PS.COMMANDES = os.path.join(D, "commandes_btc.json")
PS.JOURNAL = os.path.join(D, "journal_btc.json")
PS.DOSSIER_BOUGIES = os.path.join(D, "bougies_btc")
PS.COMPTE = r"C:\Python311\mt5_compte_btc.json"
PS.TERMINAL = r"C:\Program Files\BlackBull Markets MT5\terminal64.exe"
PS.ECHEANCES["D1"] = mt5.TIMEFRAME_D1
PS.DUREES["D1"] = 86400
PS.NOMS[SYM] = "Bitcoin"
PS.DEVISES[SYM] = ["USD"]
PS.DEFAUT_REGLAGES = {"echeance": "H4", "actif": True, "risque_pct": 1.0, "perte_max_jour_pct": 3.0,
                      "pause_annonces": True, "annonces_minutes": 30, "horaires": {"actif": False, "debut": 8, "fin": 22},
                      "marches": {SYM: True}, "mode": "equipe", "securiser": False}   # « sécuriser » non testé sur le BTC -> coupé
LEVIER_MAX = 2.0


def charger_equipe():
    eq = json.load(open(EQUIPE, encoding="utf-8"))
    PS.MAGICS = {m["magic"] for m in eq["membres"]}
    PS.TACTIQUE_DE = {m["magic"]: m["nom"] for m in eq["membres"]}
    return eq


def connecter():
    c = json.load(open(PS.COMPTE))
    if not mt5.initialize(path=PS.TERMINAL, login=c["login"], password=c["password"], server=c["server"],
                          timeout=180000, portable=True):
        PS.log("connexion MT5 (BTC) impossible", mt5.last_error())
        return False
    a = mt5.account_info()
    if a is None:
        PS.log("compte MT5 illisible -> arrêt")
        mt5.shutdown(); sys.exit(2)
    demo = a.trade_mode == mt5.ACCOUNT_TRADE_MODE_DEMO
    # Le choix revient à celui qui lance le robot, pas à nous. Mais il doit
    # être posé exprès : une variable d'environnement, jamais par défaut.
    if not demo and os.environ.get("COMPTE_REEL_BTC") != "1":
        PS.log("ce n'est pas un compte démo et COMPTE_REEL_BTC n'est pas à 1 -> arrêt")
        mt5.shutdown(); sys.exit(2)
    mt5.symbol_select(SYM, True)
    if demo:
        PS.log("BTC connecté au compte démo", a.login, a.balance, a.currency)
    else:
        PS.log("BTC connecté à un COMPTE RÉEL", a.login, a.balance, a.currency,
               "— les ordres engagent de l'argent")
    return True


def lot_tendance(prix, sl, risque_pct):
    """Taille au risque (comme l'or) + plafond de levier 2x (comme dans le test)."""
    lot = PS.taille_lot(SYM, 1 if sl < prix else -1, prix, sl, risque_pct)
    a = mt5.account_info(); info = mt5.symbol_info(SYM)
    plafond = a.equity * LEVIER_MAX / prix / (info.trade_contract_size or 1)
    pas = info.volume_step or 0.01
    lot = min(lot, int(plafond / pas) * pas)
    return round(max(info.volume_min, lot), 2)


def ouvrir_tendance(m, s, atr, reg, mem, manuel=False):
    t = mt5.symbol_info_tick(SYM); info = mt5.symbol_info(SYM)
    prix = t.ask if s == 1 else t.bid
    sl = round(prix - m["stop_atr"] * atr * s, info.digits)
    lot = lot_tendance(prix, sl, reg["risque_pct"])
    r = PS.envoyer({"action": mt5.TRADE_ACTION_DEAL, "symbol": SYM, "volume": lot,
                    "type": mt5.ORDER_TYPE_BUY if s == 1 else mt5.ORDER_TYPE_SELL, "price": prix, "sl": sl, "tp": 0.0,
                    "deviation": 200, "magic": m["magic"],
                    "comment": (("BGM " if manuel else "BG ") + m["nom"] + " " + m["echeance"])[:31],
                    "type_time": mt5.ORDER_TIME_GTC})
    PS.log("ORDRE BTC", m["nom"], "ACHAT" if s == 1 else "VENTE", lot, "à", prix, "SL", sl, "->",
           r.retcode if r else None, r.comment if r else mt5.last_error())
    if r is not None and r.retcode == mt5.TRADE_RETCODE_DONE:
        mem.setdefault("echeances", {})[str(r.order)] = m["echeance"]
        mem.setdefault("gestion", {})[str(r.order)] = {"atr": atr, "extr": prix, "k": m["stop_atr"], "fait": True,
                                                         "t": int(time.time()), "tendance": True}
        return True, f"{'Achat' if s == 1 else 'Vente'} de {lot} lot à {prix} · stop suiveur {sl} · pas d'objectif (sortie quand l'élan casse)"
    return False, f"ordre refusé par le courtier ({r.comment if r else mt5.last_error()})"


def suivre_stop(p, bougie, mem):
    """Stop « chandelier » : k x ATR (de l'entrée) sous le plus haut atteint (au-dessus du plus bas pour une vente)."""
    g = mem.setdefault("gestion", {}).get(str(p.ticket))
    if not g:
        return
    s = 1 if p.type == mt5.POSITION_TYPE_BUY else -1
    g["extr"] = max(g["extr"], bougie["high"]) if s == 1 else min(g["extr"], bougie["low"])
    info = mt5.symbol_info(SYM)
    nouveau = round(g["extr"] - g["k"] * g["atr"] * s, info.digits)
    if (s == 1 and nouveau > p.sl + info.point) or (s == -1 and (p.sl == 0 or nouveau < p.sl - info.point)):
        r = mt5.order_send({"action": mt5.TRADE_ACTION_SLTP, "symbol": SYM, "position": p.ticket, "sl": nouveau, "tp": 0.0, "magic": p.magic})
        PS.log("STOP SUIVEUR", p.ticket, p.sl, "->", nouveau, r.retcode if r else mt5.last_error())


def conditions_elan(I, i, m):
    n, seuil, filtre, sens = m["params"]
    r = TB.roc(I.c, n)[i]; moy = T.sma(I.c, filtre)[i]; c = I.c[i]
    A = [{"texte": f"Hausse de plus de {seuil} % sur {n} jours", "ok": r > seuil, "detail": f"{r:+.1f} %"},
         {"texte": f"Prix au-dessus de la moyenne {filtre} jours", "ok": c > moy, "detail": f"prix {T._p(c)} · moyenne {T._p(moy)}"}]
    V = [{"texte": "Ventes désactivées (le test a gardé les achats seulement)", "ok": False, "detail": ""}] if sens == 1 else \
        [{"texte": f"Baisse de plus de {seuil} % sur {n} jours", "ok": r < -seuil, "detail": f"{r:+.1f} %"},
         {"texte": f"Prix sous la moyenne {filtre} jours", "ok": c < moy, "detail": ""}]
    return {"achat": A, "vente": V}


def conditions_lisibles(I, i, m):
    """Conditions détaillées de Bollinger et ADX (comme l'affichage de l'or)."""
    c, e2, r = I.c[i], I.e200[i], I.rsi14[i]
    if m["id"] == "bollinger":
        k, e200 = m["params"]
        moy, sd = I.sma(20)[i], I.sd(20)[i]
        bas, haut = moy - k * sd, moy + k * sd
        A = [{"texte": f"Prix sous la bande basse ({k} écarts sous la moyenne 20)", "ok": c < bas, "detail": f"prix {T._p(c)} · bande {T._p(bas)}"},
             {"texte": "Marché survendu (RSI sous 35)", "ok": r < 35, "detail": f"RSI {r:.0f}"}]
        V = [{"texte": f"Prix au-dessus de la bande haute ({k} écarts)", "ok": c > haut, "detail": f"prix {T._p(c)} · bande {T._p(haut)}"},
             {"texte": "Marché suracheté (RSI au-dessus de 65)", "ok": r > 65, "detail": f"RSI {r:.0f}"}]
        if e200:
            A.append({"texte": "Tendance de fond haussière (prix au-dessus de la moyenne 200)", "ok": c > e2, "detail": f"moyenne 200 {T._p(e2)}"})
            V.append({"texte": "Tendance de fond baissière (prix sous la moyenne 200)", "ok": c < e2, "detail": f"moyenne 200 {T._p(e2)}"})
        return {"achat": A, "vente": V}
    if m["id"] == "tendance_adx":
        (ef, el), amin = m["params"]
        a, b, a0, b0, ax = I.ema(ef)[i], I.ema(el)[i], I.ema(ef)[i - 1], I.ema(el)[i - 1], I.adx()[i]
        A = [{"texte": f"Le marché tend vraiment (ADX au moins {amin})", "ok": ax >= amin, "detail": f"ADX {ax:.0f}"},
             {"texte": f"Moyenne {ef} qui passe au-dessus de la moyenne {el}", "ok": a0 <= b0 and a > b, "detail": f"{T._p(a)} · {T._p(b)}"}]
        V = [A[0], {"texte": f"Moyenne {ef} qui passe sous la moyenne {el}", "ok": a0 >= b0 and a < b, "detail": f"{T._p(a)} · {T._p(b)}"}]
        return {"achat": A, "vente": V}
    return T.conditions(I, i, m)


def tour(mem):
    a = mt5.account_info()
    if a is None:
        raise RuntimeError("terminal BTC déconnecté")
    eq = charger_equipe()
    PS.traiter_commandes(mem)
    reg = PS.reglages()
    maintenant = int(time.time())
    t_ref = mt5.symbol_info_tick(SYM)
    if t_ref:
        ecart = t_ref.time - maintenant; arrondi = round(ecart / 1800) * 1800
        if abs(ecart - arrondi) < 90 and arrondi in (7200, 10800): mem["decalage"] = arrondi  # voir pont_serveur.py
    decalage = mem.get("decalage", 7200)
    jour = time.strftime("%Y-%m-%d", PS.heure_paris())   # 20/11 : minuit heure de Paris
    if mem.get("jour") != jour:
        mem["jour"] = jour; mem["equity_jour"] = a.equity
    bloque_jour = a.equity < mem["equity_jour"] * (1 - reg["perte_max_jour_pct"] / 100)
    hors_heure = PS.hors_horaires(reg, maintenant)
    annonce = PS.annonce_proche(SYM, reg, PS.lire(PS.ANNONCES, []), maintenant)
    blocage = ("robot en pause" if not reg["actif"] else
               f"perte max du jour atteinte (-{reg['perte_max_jour_pct']} %)" if bloque_jour else
               "hors des horaires choisis" if hors_heure else
               f"annonce : {annonce.get('titre', '')}" if annonce else None)
    positions = PS.mes_positions()
    os.makedirs(PS.DOSSIER_BOUGIES, exist_ok=True)
    equipe, sens_global, prochaine, cache = [], 0, None, {}
    for m in eq["membres"]:
        ech = m["echeance"]
        if ech not in cache:
            bgs = PS.bougies(SYM, ech, n=1000); viv = PS.bougies(SYM, ech, n=1000, avec_courante=True)
            cache[ech] = (bgs, viv, T.Ind(bgs) if bgs else None, T.Ind(viv) if viv else None)
        bgs, viv, I, Iv = cache[ech]
        if not bgs or not viv:
            continue
        i, iv = len(bgs) - 1, len(viv) - 1
        pos_m = next((p for p in positions if p.magic == m["magic"]), None)
        if m["type"] == "tendance":
            f = TB.FAMILLES_BTC[m["id"]][1]
            ent, sa, sv = f(I, *m["params"]); ent_v = f(Iv, *m["params"])[0]
            s, s_v, cond = ent[i], ent_v[iv], conditions_elan(Iv, iv, m)
        else:
            s, s_v, cond = T.signaux(I, m)[i], T.signaux(Iv, m)[iv], conditions_lisibles(Iv, iv, m)
        # bouton « Lancer maintenant » de l'app : même stop / objectif / taille que la tactique
        permis = (1,) if (m["type"] == "tendance" and m["params"][3] == 1) else (1, -1)
        if PS.lancer_a_la_main(m, SYM, ech, pos_m, bloque_jour, annonce, reg, mem,
                               lambda sens: ouvrir_tendance(m, sens, I.atr[i], reg, mem, manuel=True) if m["type"] == "tendance"
                               else PS.ouvrir(SYM, ech, sens, I.atr[i], 0.7, {"sl": m["sl"], "tp": m["tp"]}, reg, mem,
                                              risque=reg["risque_pct"], magic=m["magic"], nom=m["nom"], manuel=True),
                               permis=permis):
            pos_m = next((p for p in PS.mes_positions() if p.magic == m["magic"]), None)
        equipe.append({"id": m["id"], "nom": m["nom"], "description": m["description"], "echeance": ech,
                       "sl": m.get("sl", m.get("stop_atr")), "tp": m.get("tp", 0), "test": m.get("test"),
                       "risque_pct": reg["risque_pct"], "achat": cond["achat"], "vente": cond["vente"],
                       "si_maintenant": "ACHAT" if s_v == 1 else ("VENTE" if s_v == -1 else "RIEN"),
                       "position": pos_m.ticket if pos_m else None,
                       "lancer": ["ACHAT"] if permis == (1,) else ["ACHAT", "VENTE"]})
        sens_global = sens_global or s
        cle = f"{SYM}_{ech}_{m['id']}"
        dern = mem.setdefault("dernieres", {}); derniere = bgs[-1]["t"]
        fin_bougie = derniere + 2 * PS.DUREES[ech] - decalage
        prochaine = fin_bougie if prochaine is None else min(prochaine, fin_bougie)
        if dern.get(cle) is None:
            dern[cle] = derniere; continue           # pas de vieux signal au démarrage
        if derniere <= dern[cle]:
            continue
        dern[cle] = derniere
        entree = {"t": derniere + PS.DUREES[ech] - decalage, "symbole": SYM, "nom": "Bitcoin", "echeance": ech,
                  "prix": round(bgs[-1]["close"], 2), "tactique": m["nom"]}
        # gestion de la position « tendance » : sortie quand l'élan casse, sinon stop suiveur
        if m["type"] == "tendance" and pos_m:
            sp = 1 if pos_m.type == mt5.POSITION_TYPE_BUY else -1
            if (sp == 1 and sa[i]) or (sp == -1 and sv[i]):
                PS.fermer(pos_m, "sortie elan")
                entree.update(decision="securise", titre=f"{m['nom']} · position fermée", raison="l'élan est devenu négatif : la tendance casse, on sort")
                PS.noter(entree); continue
            suivre_stop(pos_m, bgs[-1], mem)
        if s != 0:
            mot = "ACHAT" if s == 1 else "VENTE"
            if blocage:
                entree.update(decision="ignoré", titre=f"{m['nom']} · {mot} ignoré", raison=blocage)
            elif pos_m:
                entree.update(decision="ignoré", titre=f"{m['nom']} · {mot} ignoré", raison="cette tactique a déjà une position ouverte")
            else:
                if m["type"] == "tendance":
                    ok, texte = ouvrir_tendance(m, s, I.atr[i], reg, mem)
                else:
                    ok, texte = PS.ouvrir(SYM, ech, s, I.atr[i], 0.7, {"sl": m["sl"], "tp": m["tp"]}, reg, mem,
                                          risque=reg["risque_pct"], magic=m["magic"], nom=m["nom"])
                entree.update(decision="achat" if (ok and s == 1) else ("vente" if ok else "erreur"),
                              titre=f"{m['nom']} · " + (("ACHAT pris" if s == 1 else "VENTE prise") if ok else "ordre refusé"), raison=texte)
        else:
            _, resume, manque = T.raison_sans_trade(cond)
            entree.update(decision="rien", titre=f"{m['nom']} · pas de trade", raison=resume, manque=manque)
        PS.noter(entree)
    # graphique : bougies 4 h + moyennes 50 / 200
    if "H4" in cache and cache["H4"][0]:
        bgs, _, I, _ = cache["H4"]; n = PS.nbg(bgs)
        PS.ecrire(os.path.join(PS.DOSSIER_BOUGIES, f"{SYM}.json"),
                  {"symbole": SYM, "echeance": "H4", "bougies": bgs[-n:],
                   "ema_f": [round(x, 2) for x in I.ema(50)[-n:]], "ema_l": [round(x, 2) for x in I.ema(200)[-n:]]})
    positions = PS.mes_positions()
    pos_liste = [{"symbole": p.symbol, "nom": "Bitcoin", "ticket": p.ticket, "sens": 1 if p.type == mt5.POSITION_TYPE_BUY else -1,
                  "entree": p.price_open, "sl": p.sl, "tp": p.tp, "taille": p.volume, "profit": round(p.profit + p.swap, 2),
                  "ouvert": int(p.time) - decalage, "prix": p.price_current, "conf": 0.7,
                  "echeance": mem.get("echeances", {}).get(str(p.ticket)), "tactique": PS.TACTIQUE_DE.get(p.magic),
                  "manuel": (p.comment or "").startswith("BGM"),
                  "au_stop": PS.montant_a(p, p.sl), "a_objectif": PS.montant_a(p, p.tp)} for p in positions]
    mem["pic"] = max(mem.get("pic", a.equity), a.equity)
    mem["drawdown"] = round(max(mem.get("drawdown", 0.0), (mem["pic"] - a.equity) / mem["pic"] * 100), 2)
    courbe = mem.setdefault("courbe", [])
    if not courbe or maintenant - courbe[-1][0] >= 900:
        courbe.append([maintenant, round(a.equity, 2)]); mem["courbe"] = courbe[-3000:]
    nb = len(positions)
    signal = {"sens": "ACHAT" if sens_global == 1 else ("VENTE" if sens_global == -1 else "ATTENTE"), "conf": 0.7 if sens_global else 0.0}
    info_m = {"nom": "Bitcoin", "actif": True, "demande": True, "valide": True, "echeance": "H4 + 1 jour", "mode": "equipe",
              "verification": eq.get("test_equipe"), "echeances_validees": ["H4", "D1"], "signal": signal,
              "prix": round(t_ref.bid, 2) if t_ref else None, "blocage": blocage, "prochaine_analyse": prochaine,
              "conditions": {"achat": equipe[0]["achat"] if equipe else [], "vente": equipe[0]["vente"] if equipe else [],
                             "si_maintenant": next((e["si_maintenant"] for e in equipe if e["si_maintenant"] != "RIEN"), "RIEN"),
                             "equipe": equipe,
                             "robot": [{"texte": "Robot actif", "ok": bool(reg["actif"]), "detail": ""},
                                       {"texte": "Perte max du jour non atteinte", "ok": not bloque_jour, "detail": f"limite -{reg['perte_max_jour_pct']} %"},
                                       {"texte": "Pas de grosse annonce en ce moment", "ok": annonce is None, "detail": annonce.get("titre", "") if annonce else ""},
                                       {"texte": "Dans tes horaires de trading", "ok": not hors_heure, "detail": "" if (reg.get("horaires") or {}).get("actif") else "horaires désactivés (le BTC trade 24 h/24, 7 j/7)"},
                                       {"texte": "Positions ouvertes", "ok": True, "detail": f"{nb} sur {len(eq['membres'])} tactiques"}]}}
    PS.ecrire(PS.ETAT, {
        "source": "mt5-demo-btc", "marche": "BTC", "compte": a.login, "devise": a.currency, "depart": mem["depart"],
        "solde": round(a.balance, 2), "equity": round(a.equity, 2), "marge_libre": round(a.margin_free, 2),
        "position": None, "positions": pos_liste, "trades": PS.historique(mem), "courbe": mem["courbe"], "drawdown": mem["drawdown"],
        "maj": maintenant, "spot": round(t_ref.bid, 2) if t_ref else None, "signal": signal, "connecte": True,
        "reglages": reg, "marches": {SYM: info_m}, "decalage_serveur": decalage, "prochaine_analyse": prochaine,
        "statut": {"bloque_jour": bloque_jour, "hors_horaires": hors_heure, "equity_debut_jour": round(mem["equity_jour"], 2)},
        "equipe_test": {"test": eq.get("test_equipe"), "depuis_2019": eq.get("depuis_2019")},
    })
    PS.exporter_graphique(SYM)
    PS.demande_sans_suite(mem)
    PS.ecrire(PS.MEMOIRE, mem)


def main():
    charger_equipe()
    while not connecter():
        time.sleep(30)
    mem = PS.lire(PS.MEMOIRE, {})
    if "debut" not in mem:
        a = mt5.account_info()
        mem.update({"debut": int(time.time()), "depart": round(a.equity, 2), "pic": a.equity, "drawdown": 0.0})
    while True:
        reglages_vus = PS.date_fichier(PS.REGLAGES)
        try:
            tour(mem)
        except Exception as ex:
            PS.log("erreur BTC :", ex); traceback.print_exc()
            try: mt5.shutdown()
            except Exception: pass
            time.sleep(20); connecter()
        PS.attendre(mem, reglages_vus)   # 15 s, ou tout de suite si une commande / un réglage arrive


if __name__ == "__main__":
    main()
