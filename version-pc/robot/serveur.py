#!/usr/bin/env python3
"""Serveur BillyGold (Linux) :
- sert le site + l'API de l'app (VRAIES données du compte démo MT5) ;
- surveille et relance la chaîne MT5 (Xvfb, terminal MT5 sous Wine, robot) ;
- calendrier des annonces économiques importantes (pause du robot) ;
- alertes Telegram à chaque ouverture / fermeture de trade ;
- commandes d'urgence et réglages envoyés par l'app."""
import gzip, json, os, subprocess, sys, threading, time, urllib.parse, urllib.request
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo
PARIS = ZoneInfo("Europe/Paris")
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ICI = os.path.dirname(os.path.abspath(__file__))


def page(nom):
    """Chemin d'un fichier de l'interface.

    En production, les pages sont posées à côté de serveur.py. Dans le dépôt
    elles vivent dans web/, un cran au-dessus : sans ce repli, le tableau de
    bord répond 404 à qui lance le projet tel qu'il est publié.
    """
    ici = os.path.join(ICI, nom)
    if os.path.exists(ici):
        return ici
    voisin = os.path.join(os.path.dirname(ICI), "web", nom)
    return voisin if os.path.exists(voisin) else ici
# Un AUTRE compte (15/11/2026, le collègue de Billy) = même code, lancé avec BG_COMPTE=<id> :
# ses fichiers dans comptes/<id>/, son terminal MT5 + son robot (pont_compte.py), pas de BTC, pas de Telegram à Billy.
COMPTE_ID = os.environ.get("BG_COMPTE", "")
# Version PC (lanceur.py) : un seul utilisateur, MetaTrader 5 installé normalement
# sur Windows, toutes les données dans version-pc/donnees/ (ignoré par git).
PC = os.environ.get("BG_PC") == "1"
DATA = (os.environ.get("BG_DONNEES") or os.path.join(os.path.dirname(ICI), "donnees")) if PC else \
       (os.path.join(ICI, "comptes", COMPTE_ID) if COMPTE_ID else ICI)
if PC:
    os.makedirs(os.path.join(DATA, "bougies"), exist_ok=True)
def _proprietaire():
    """(port, identifiant du propriétaire) de ce robot, lus dans utilisateurs.json (écrit par passerelle.py)."""
    for ident, u in json.load(open(os.path.join(ICI, "utilisateurs.json")))["utilisateurs"].items():
        for c in u.get("comptes", []):
            if c["id"] == COMPTE_ID:
                return c["port"], ident
    raise SystemExit(f"robot {COMPTE_ID} inconnu dans utilisateurs.json")
PORT, PROPRIETAIRE = (int(os.environ["BG_PORT"]), "") if os.environ.get("BG_PORT") else (_proprietaire() if COMPTE_ID else (8772, os.environ.get("BG_PROPRIETAIRE", "admin")))
ETAT = os.path.join(DATA, "etat_mt5.json")
REGLAGES = os.path.join(DATA, "reglages.json")
COMMANDES = os.path.join(DATA, "commandes.json")
ANNONCES = os.path.join(DATA if PC else ICI, "annonces.json")   # calendrier commun
ALERTES_VUES = os.path.join(DATA, "alertes_vues.json")
BOUGIES = os.path.join(DATA, "bougies")
JOURNAL = os.path.join(DATA, "journal.json")
RESUMES = os.path.join(DATA, "resumes_envoyes.json")
MEMOIRE = os.path.join(DATA, "memoire_robot.json")
WINE_ENV = dict(os.environ, WINEPREFIX=os.path.join(ICI, "wine11"), WINEDEBUG="-all",
                DISPLAY=":99", WINEDLLOVERRIDES="mscoree,mshtml=")
MT5_DIR = os.path.join(ICI, "wine11", "drive_c", "Program Files", "MetaTrader 5")
# Bitcoin (09/11/2026) : MetaTrader BlackBull À PART + robot pont_btc.py, avec ses propres fichiers
BB_DIR = os.path.join(ICI, "wine11", "drive_c", "Program Files", "BlackBull Markets MT5")
FICHIERS = {
    "or": {"etat": ETAT, "reglages": REGLAGES, "commandes": COMMANDES, "journal": JOURNAL, "bougies": BOUGIES,
           "vues": ALERTES_VUES, "emoji": "🥇", "nom": "BillyGold" + (f" ({COMPTE_ID})" if COMPTE_ID else "")},
    "btc": {"etat": os.path.join(ICI, "etat_btc.json"), "reglages": os.path.join(ICI, "reglages_btc.json"),
            "commandes": os.path.join(ICI, "commandes_btc.json"), "journal": os.path.join(ICI, "journal_btc.json"),
            "bougies": os.path.join(ICI, "bougies_btc"), "vues": os.path.join(ICI, "alertes_vues_btc.json"),
            "emoji": "₿", "nom": "BillyGold BTC"},
}
if COMPTE_ID or PC:   # un seul marché (l'or), pas de BTC
    del FICHIERS["btc"]
COMPTE_DIR = os.path.join(ICI, "wine11", "drive_c", "Program Files", f"MT5 {COMPTE_ID}") if COMPTE_ID else None
def F(m):
    return FICHIERS.get(m if m in FICHIERS else "or")
PY_DIR = os.path.join(ICI, "wine11", "drive_c", "Python311")
MARCHES = ["XAUUSD", "XAGUSD", "EURUSD", "USDJPY", "AUDUSD", "USDCHF", "US500", "US30", "USTEC", "DE40"]
VERROU = threading.Lock()


def lire(chemin, defaut):
    try:
        return json.load(open(chemin, encoding="utf-8"))
    except Exception:
        return defaut


def ecrire(chemin, obj, indent=1):
    """Écriture atomique. Sous Windows, os.replace échoue si quelqu'un lit le
    fichier au même instant : on réessaie un court moment."""
    tmp = chemin + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=indent)
    for essai in range(20):
        try:
            os.replace(tmp, chemin)
            return
        except PermissionError:
            if essai == 19:
                raise
            time.sleep(0.05)


# ---------- surveillance de la chaîne MT5 ----------

def tourne(motif, exact=False):
    return subprocess.run(["pgrep", "-x" if exact else "-f", motif], stdout=subprocess.DEVNULL).returncode == 0


def lancer(cmd, cwd, journal):
    subprocess.Popen(cmd, cwd=cwd, env=WINE_ENV, stdin=subprocess.DEVNULL,
                     stdout=open(journal, "a"), stderr=subprocess.STDOUT)


def surveiller_compte():
    """Chaîne MT5 d'un autre compte : son terminal (portable, à part) + son robot, seulement quand il a donné son compte démo."""
    while True:
        try:
            if os.path.exists(os.path.join(COMPTE_DIR, "demarrage.ini")):
                if not tourne("Xvfb", exact=True):
                    subprocess.Popen(["Xvfb", ":99", "-screen", "0", "1024x768x24"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    time.sleep(3)
                if not tourne(f"MT5 {COMPTE_ID}.terminal64.exe"):
                    lancer(["wine", "terminal64.exe", "/portable", "/config:demarrage.ini"], COMPTE_DIR, os.path.join(DATA, "terminal.log"))
                    time.sleep(8)   # le robot peut démarrer tout de suite : il attend lui-même que le terminal soit connecté
                garde_algo(os.path.join(DATA, "etat_mt5.json"))
                if not tourne(f"pont_compte.py {COMPTE_ID}$"):
                    lancer(["wine", "python.exe", r"Z:\opt\billysoft\billygold\pont_compte.py", COMPTE_ID], PY_DIR, os.path.join(DATA, "robot.log"))
        except Exception as ex:
            print("surveillance :", ex, flush=True)
        time.sleep(20)


_derniere_garde = {}
def garde_algo(fichier_etat):
    """16/11 : si MT5 a coupé « Algo Trading » (ça arrive après une mise à jour automatique du terminal, qui ignore
    alors /config), on rappuie sur Ctrl+E dans sa fenêtre sur l'écran virtuel, comme le ferait un humain."""
    try:
        e = json.load(open(fichier_etat))
        if e.get("algo") is not False or time.time() - e.get("maj", 0) > 300: return
        login = str(e.get("compte") or "")
        if not login or time.time() - _derniere_garde.get(login, 0) < 120: return
        _derniere_garde[login] = time.time()
        env = dict(os.environ, DISPLAY=":99")
        r = subprocess.run(["xdotool", "search", "--name", f"^{login} - "], capture_output=True, text=True, env=env, timeout=10)
        fen = r.stdout.split()
        if not fen: print(f"garde algo : fenêtre MT5 {login} introuvable", flush=True); return
        subprocess.run(["xdotool", "windowactivate", "--sync", fen[0]], env=env, timeout=10)
        subprocess.run(["xdotool", "key", "--window", fen[0], "ctrl+e"], env=env, timeout=10)
        print(f"garde algo : Algo Trading était coupé sur {login}, Ctrl+E envoyé", flush=True)
    except Exception as ex:
        print("garde algo :", ex, flush=True)

ROBOT_PC = {"proc": None}
VERROU_ROBOT = threading.RLock()


def arreter_robot_pc():
    """Arrêt en douceur : on ferme le tuyau, le robot s'arrête de lui-même.
    Puis on force si besoin, arbre de processus compris (l'exe PyInstaller
    lance un second processus que terminate() ne toucherait pas)."""
    with VERROU_ROBOT:
        pr = ROBOT_PC["proc"]
        ROBOT_PC["proc"] = None
        if not pr or pr.poll() is not None:
            return
        try:
            pr.stdin.close()
        except Exception:
            pass
        try:
            pr.wait(8)
            return
        except subprocess.TimeoutExpired:
            pass
        if os.name == "nt":
            subprocess.run(["taskkill", "/F", "/T", "/PID", str(pr.pid)], capture_output=True)
        else:
            pr.kill()
        try:
            pr.wait(5)
        except subprocess.TimeoutExpired:
            pass


def surveiller_pc():
    """Version PC : le robot (robot_pc.py) tourne dans son propre processus.
    On le démarre, et on le relance s'il s'arrête — sauf s'il a refusé un
    compte réel (code 2) ou si MetaTrader5 manque (code 3) : relancer ne
    changerait rien, on attend qu'un nouveau compte soit saisi."""
    try:
        cmd = json.loads(os.environ.get("BG_ROBOT_CMD") or "null")
    except ValueError:
        cmd = None
    cmd = cmd or [sys.executable, os.path.join(ICI, "robot_pc.py")]
    arret_definitif = {"code": None}
    plantages = []
    while True:
        with VERROU_ROBOT:
            tour_surveillance(cmd, arret_definitif, plantages)
        time.sleep(5)


def tour_surveillance(cmd, arret_definitif, plantages):
    if ROBOT_PC.pop("relancer", False):
        arret_definitif["code"] = None
        plantages.clear()
    if True:
        try:
            pr = ROBOT_PC["proc"]
            if pr is not None and pr.poll() is not None:
                if pr.returncode in (2, 3, 5):
                    arret_definitif["code"] = pr.returncode
                elif pr.returncode != 0:
                    # Un robot qui plante en boucle : on arrête au 3e plantage
                    # rapide et on le dit à l'écran, au lieu de relancer sans fin.
                    plantages.append(time.time())
                    del plantages[:-3]
                    if len(plantages) == 3 and plantages[-1] - plantages[0] < 120:
                        arret_definitif["code"] = 4
                        with open(os.path.join(DATA, "robot.log"), "a", encoding="utf-8") as j:
                            j.write(time.strftime("%Y-%m-%d %H:%M:%S") + " ROBOT_PLANTE\n")
                ROBOT_PC["proc"] = None
            if ROBOT_PC["proc"] is None and arret_definitif["code"] is None:
                journal = open(os.path.join(DATA, "robot.log"), "a", encoding="utf-8")
                env = dict(os.environ, BG_DONNEES=DATA, PYTHONIOENCODING="utf-8", PYTHONUNBUFFERED="1")
                # stdin=PIPE : le robot surveille ce tuyau. Quand ce serveur s'arrête
                # (fenêtre fermée, plantage), le tuyau se ferme et le robot s'arrête
                # aussi. Sans ça il pourrait continuer à trader sans que personne
                # ne le sache. Il partage aussi la console : la fermer le coupe.
                try:
                    ROBOT_PC["proc"] = subprocess.Popen(
                        cmd, cwd=ICI, env=env, stdin=subprocess.PIPE, stdout=journal, stderr=subprocess.STDOUT)
                finally:
                    # Le robot a sa propre copie du fichier : on lâche la nôtre, sinon
                    # Windows refuse ensuite d'effacer robot.log.
                    journal.close()
        except Exception as ex:
            print("surveillance :", ex, flush=True)


def surveiller():
    if PC:
        return surveiller_pc()
    if COMPTE_ID:
        return surveiller_compte()
    while True:
        try:
            if not tourne("Xvfb", exact=True):
                subprocess.Popen(["Xvfb", ":99", "-screen", "0", "1024x768x24"],
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                time.sleep(3)
            if not tourne(r"MetaTrader 5.terminal64.exe"):          # terminal de l'OR
                lancer(["wine", "terminal64.exe", r"/config:C:\Program Files\MetaTrader 5\demarrage.ini"],
                       MT5_DIR, "/tmp/mt5term.log")
                time.sleep(60)
            garde_algo(os.path.join(ICI, "etat_mt5.json"))
            if not tourne("pont_serveur.py"):
                lancer(["wine", "python.exe", r"Z:\opt\billysoft\billygold\pont_serveur.py"],
                       PY_DIR, os.path.join(ICI, "robot.log"))
            if os.path.exists(os.path.join(ICI, "BTC_ARRETE")):   # 15/11 : Billy a arrêté le BTC (supprimer ce fichier pour le relancer)
                pass
            elif os.path.isdir(BB_DIR) and not tourne(r"BlackBull Markets MT5.terminal64.exe"):   # terminal du BITCOIN
                lancer(["wine", "terminal64.exe", "/portable", "/config:demarrage.ini"], BB_DIR, os.path.join(ICI, "terminal_btc.log"))
                time.sleep(60)
            if os.path.isdir(BB_DIR) and not os.path.exists(os.path.join(ICI, "BTC_ARRETE")) and not tourne("pont_btc.py"):
                lancer(["wine", "python.exe", r"Z:\opt\billysoft\billygold\pont_btc.py"],
                       PY_DIR, os.path.join(ICI, "robot_btc.log"))
        except Exception as ex:
            print("surveillance :", ex, flush=True)
        time.sleep(60)


# ---------- calendrier des annonces ----------

def calendrier():
    while True:
        evts = []
        for url in ("https://nfs.faireconomy.media/ff_calendar_thisweek.json",
                    "https://nfs.faireconomy.media/ff_calendar_nextweek.json"):
            try:
                req = urllib.request.Request(url, headers={"User-Agent": "BillyGold/1.0"})
                for e in json.load(urllib.request.urlopen(req, timeout=20)):
                    if e.get("impact") != "High" or not e.get("date"):
                        continue
                    evts.append({"t": int(datetime.fromisoformat(e["date"]).timestamp()), "pays": e.get("country"),
                                 "titre": e.get("title", ""), "prevision": e.get("forecast", ""),
                                 "precedent": e.get("previous", "")})
            except Exception as ex:
                print("calendrier :", url, ex, flush=True)
        if evts:
            uniques = {(e["t"], e["pays"], e["titre"]): e for e in evts}
            ecrire(ANNONCES, sorted(uniques.values(), key=lambda e: e["t"]))
        time.sleep(3600)


# ---------- alertes Telegram ----------

def telegram(texte):
    if COMPTE_ID and PROPRIETAIRE != os.environ.get("BG_PROPRIETAIRE", "admin"):   # les trades des autres ne vont pas sur le Telegram du propriétaire
        return
    env = {}
    for l in open("/opt/minecraft/mcbedrock/backup.env", encoding="utf-8"):
        if "=" in l:
            k, v = l.strip().split("=", 1); env[k] = v.strip().strip('"\'')
    donnees = urllib.parse.urlencode({"chat_id": env["ADMIN_ID"], "text": texte, "parse_mode": "HTML"}).encode()
    urllib.request.urlopen(f"https://api.telegram.org/bot{env['BOT_TOKEN']}/sendMessage", data=donnees, timeout=20)


def ntfy(titre, texte, tags="", priorite="high"):
    """Vraie notification iPhone via l'app ntfy (canal secret)."""
    canal = open(os.path.join(os.environ.get("BG_SECRETS", os.path.expanduser("~/.billygold")),
                              "ntfy" + (f"_{COMPTE_ID}" if COMPTE_ID else ""))).read().strip()
    req = urllib.request.Request(f"https://ntfy.sh/{canal}", data=texte.encode("utf-8"), method="POST",
                                 headers={"Title": titre.encode("utf-8"), "Tags": tags, "Priority": priorite})
    urllib.request.urlopen(req, timeout=20)


def type_compte():
    """« RÉEL » / « démo » (écrit par pont_compte.py à la connexion ; Billy or/BTC = démo)."""
    return "RÉEL" if COMPTE_ID and lire(os.path.join(DATA, "type_compte.json"), {}).get("reel") else "démo"


def montant(v, dev):
    return f"{'+' if v >= 0 else '−'}{abs(v):,.2f} {'€' if dev == 'EUR' else '$'}".replace(",", " ").replace(".", ",")


def alertes():
    tous_vues = {m: lire(F(m)["vues"], None) for m in FICHIERS}
    while True:
      for marche in FICHIERS:
        FX = F(marche); vues = tous_vues[marche]
        try:
            e = lire(FX["etat"], {})
            if e.get("maj"):
                pos = {str(p["ticket"]): p for p in e.get("positions", [])}
                # clé ticket-heure : une position peut avoir 2 sorties (moitié encaissée puis fin)
                trades = {f"{t['ticket']}-{t['t']}": t for t in e.get("trades", [])}
                if vues is None or not vues.get("v2"):  # premier passage : on ne renvoie pas l'existant
                    vues = {"positions": list(pos) + (vues or {}).get("positions", []), "trades": list(trades), "v2": True}
                actives = lire(FX["reglages"], {}).get("alertes", True)
                dev = e.get("devise", "EUR")
                for k, p in pos.items():
                    if k not in vues["positions"]:
                        vues["positions"].append(k)
                        tac = (f" · {p['tactique']}" if p.get("tactique") else "") + (" · lancé à la main" if p.get("manuel") else "")
                        if actives:
                            try:
                                ntfy(f"{'🟢 ACHAT' if p['sens'] == 1 else '🔴 VENTE'} {p['nom']}{tac} · {p['taille']} lot",
                                     f"Entrée {p['entree']} · stop {p['sl']} · objectif {p['tp']} (compte {type_compte()})", "moneybag")
                            except Exception as ex:
                                print("ntfy :", ex, flush=True)
                            telegram(f"{FX['emoji']} <b>{FX['nom']} — trade ouvert</b> (compte {type_compte()})\n"
                                     f"{'🟢 ACHAT' if p['sens'] == 1 else '🔴 VENTE'} {p['nom']}{tac} · {p['taille']} lot\n"
                                     f"Entrée {p['entree']} · stop {p['sl']} · objectif {p['tp']}")
                for k, t in trades.items():
                    if k not in vues["trades"]:
                        vues["trades"].append(k)
                        tac = f" · {t['tactique']}" if t.get("tactique") else ""
                        if actives:
                            emoji = "✅" if t["pnl"] >= 0 else "❌"
                            compte = f"{e.get('equity', 0):,.0f}".replace(",", " ") + (" $" if dev == "USD" else " €")
                            try:
                                ntfy(f"{emoji} {montant(t['pnl'], dev)} · {t['nom']}{tac} ({t['raison']})",
                                     f"{t['sens']} {t['entree']} → {t['sortie']} · compte {compte} ({type_compte()})",
                                     "white_check_mark" if t["pnl"] >= 0 else "x")
                            except Exception as ex:
                                print("ntfy :", ex, flush=True)
                            telegram(f"{emoji} <b>{FX['nom']} — trade fermé</b> ({t['raison']})\n"
                                     f"{t['sens']} {t['nom']}{tac} · {t['entree']} → {t['sortie']}\n"
                                     f"Résultat : <b>{montant(t['pnl'], dev)}</b> · compte {compte}")
                vues["positions"] = vues["positions"][-500:]; vues["trades"] = vues["trades"][-2000:]
                ecrire(FX["vues"], vues); tous_vues[marche] = vues
        except Exception as ex:
            print("alertes :", marche, ex, flush=True)
      time.sleep(20)


# ---------- résumés du jour / de la semaine ----------

def bilan(debut, fin, titre_periode, marche="or"):
    e = lire(F(marche)["etat"], {})
    dev = e.get("devise", "EUR")
    tr = [t for t in e.get("trades", []) if debut <= t["t"] < fin]
    total = sum(t["pnl"] for t in tr)
    gagnants = sum(1 for t in tr if t["pnl"] > 0)
    eq = e.get("equity", 0); dep = e.get("depart", eq) or eq
    lignes = [f"{len(tr)} trade(s) · {gagnants} gagnant(s) · résultat {montant(total, dev) if tr else '0 €'}",
              f"Compte {type_compte()} : {eq:,.2f} €".replace(",", " ").replace(".", ",") +
              f" ({(eq - dep) / dep * 100:+.2f} % depuis le début)".replace(".", ",")]
    for t in tr[:6]:
        lignes.append(f"{'✅' if t['pnl'] >= 0 else '❌'} {t['sens']} {t['nom']} {montant(t['pnl'], dev)} ({t['raison']})")
    pos = e.get("positions", [])
    lignes.append(f"Positions ouvertes : {len(pos)}" + "".join(
        f"\n• {'ACHAT' if p['sens'] == 1 else 'VENTE'} {p['nom']} {montant(p['profit'], dev)} latent" for p in pos))
    return f"📊 {F(marche)['nom']} — {titre_periode}", "\n".join(lignes).replace(" €", " $" if dev == "USD" else " €")


def resumes():
    while True:
        try:
            r = reglages()
            maint = datetime.now(PARIS)
            envoyes = lire(RESUMES, {})
            jour = maint.strftime("%Y-%m-%d")
            if r.get("resumes", True) and maint.weekday() < 5 and maint.hour == 22 and envoyes.get("jour") != jour:
                d0 = maint.replace(hour=0, minute=0, second=0, microsecond=0).timestamp()
                for marche in FICHIERS:
                    if marche == "btc" and (not os.path.exists(F("btc")["etat"]) or os.path.exists(os.path.join(ICI, "BTC_ARRETE"))): continue
                    titre, texte = bilan(d0, d0 + 86400, f"bilan du {maint.strftime('%d/%m')}", marche)
                    ntfy(titre, texte, "bar_chart", "default"); telegram(f"<b>{titre}</b>\n{texte}")
                envoyes["jour"] = jour
            semaine = maint.strftime("%G-%V")
            if r.get("resumes", True) and maint.weekday() == 6 and maint.hour == 19 and envoyes.get("semaine") != semaine:
                lundi = (maint - timedelta(days=6)).replace(hour=0, minute=0, second=0, microsecond=0).timestamp()
                for marche in FICHIERS:
                    if marche == "btc" and (not os.path.exists(F("btc")["etat"]) or os.path.exists(os.path.join(ICI, "BTC_ARRETE"))): continue
                    titre, texte = bilan(lundi, maint.timestamp() + 1, f"bilan de la semaine ({semaine.split('-')[1]})", marche)
                    ntfy(titre, texte, "bar_chart", "default"); telegram(f"<b>{titre}</b>\n{texte}")
                envoyes["semaine"] = semaine
            ecrire(RESUMES, envoyes)
        except Exception as ex:
            print("résumés :", ex, flush=True)
        time.sleep(60)


# ---------- statistiques ----------

def statistiques(trades):
    if not trades:
        return {"nb": 0}
    gains = [t["pnl"] for t in trades if t["pnl"] > 0]
    pertes = [t["pnl"] for t in trades if t["pnl"] <= 0]
    jours = {}
    for t in trades:
        j = datetime.fromtimestamp(t["t"], PARIS).strftime("%d/%m/%Y")
        jours[j] = jours.get(j, 0) + t["pnl"]
    par_marche = {}
    for t in trades:
        m = par_marche.setdefault(t.get("nom", t.get("symbole", "?")), {"nb": 0, "pnl": 0.0, "gagnants": 0})
        m["nb"] += 1; m["pnl"] = round(m["pnl"] + t["pnl"], 2); m["gagnants"] += t["pnl"] > 0
    meilleur_j = max(jours.items(), key=lambda x: x[1]); pire_j = min(jours.items(), key=lambda x: x[1])
    maint = datetime.now(PARIS)
    d0 = maint.replace(hour=0, minute=0, second=0, microsecond=0)
    lundi = d0 - timedelta(days=d0.weekday())
    aujourdhui = round(sum(t["pnl"] for t in trades if t["t"] >= d0.timestamp()), 2)
    semaine = round(sum(t["pnl"] for t in trades if t["t"] >= lundi.timestamp()), 2)
    return {"nb": len(trades), "gagnants": len(gains), "taux": round(len(gains) / len(trades) * 100, 1),
            "total": round(sum(t["pnl"] for t in trades), 2),
            "gain_moyen": round(sum(gains) / len(gains), 2) if gains else 0,
            "perte_moyenne": round(sum(pertes) / len(pertes), 2) if pertes else 0,
            "facteur_profit": round(sum(gains) / -sum(pertes), 2) if pertes and sum(pertes) else None,
            "meilleur_trade": max(t["pnl"] for t in trades), "pire_trade": min(t["pnl"] for t in trades),
            "meilleur_jour": {"jour": meilleur_j[0], "pnl": round(meilleur_j[1], 2)},
            "pire_jour": {"jour": pire_j[0], "pnl": round(pire_j[1], 2)}, "par_marche": par_marche,
            "aujourdhui": aujourdhui, "semaine": semaine}


# ---------- réglages ----------

def reglages(marche="or"):
    r = {"echeance": "H4", "actif": True, "risque_pct": 1.0, "perte_max_jour_pct": 3.0, "pause_annonces": True,
         "annonces_minutes": 30, "horaires": {"actif": False, "debut": 8, "fin": 22},
         "marches": {"XAUUSD": True}, "alertes": True, "resumes": True, "mode": "equipe", "securiser": True,
         "securiser_euros": 100}
    if marche == "btc":   # équipe BTC : échéances fixes (4 h + 1 jour), « sécuriser » non testé -> coupé
        r.update({"echeance": "H4", "marches": {"BTCUSD": True}, "securiser": False})
    r.update(lire(F(marche)["reglages"], {}))
    return r


def modifier_reglages(d, marche="or"):
    with VERROU:
        r = reglages(marche)
        if d.get("echeance") in ("M30", "H1", "H4"): r["echeance"] = d["echeance"]
        if d.get("mode") in ("equipe", "simple"): r["mode"] = d["mode"]
        for k in ("actif", "pause_annonces", "alertes", "resumes", "securiser"):
            if isinstance(d.get(k), bool): r[k] = d[k]
        if d.get("risque_pct") in (0.5, 1, 1.0, 2, 2.0): r["risque_pct"] = float(d["risque_pct"])
        if d.get("perte_max_jour_pct") in (2, 3, 5, 2.0, 3.0, 5.0): r["perte_max_jour_pct"] = float(d["perte_max_jour_pct"])
        if d.get("annonces_minutes") in (15, 30, 60): r["annonces_minutes"] = int(d["annonces_minutes"])
        if isinstance(d.get("securiser_euros"), (int, float)) and not isinstance(d.get("securiser_euros"), bool):
            r["securiser_euros"] = round(min(10000.0, max(0.0, float(d["securiser_euros"]))), 2)   # 0 = règle des € coupée
        pl = d.get("plafonds")   # compte RÉEL : pertes max réglées par l'utilisateur (15/11), bornes larges
        if isinstance(pl, dict):
            try:
                # 17/11 : valeurs libres au centime (Billy : « si je veux 56 je mets 56 »)
                r["plafonds"] = {"perte_max_trade": round(min(10000.0, max(0.5, float(pl["perte_max_trade"]))), 2),
                                 "perte_max_jour": round(min(50000.0, max(1.0, float(pl["perte_max_jour"]))), 2),
                                 "lot_max": round(min(50.0, max(0.01, float(pl["lot_max"]))), 2),
                                 "part_max_pct": round(min(100.0, max(1.0, float(pl.get("part_max_pct", 10)))), 1)}
            except (KeyError, TypeError, ValueError):
                pass
        h = d.get("horaires")
        if isinstance(h, dict):
            r["horaires"] = {"actif": bool(h.get("actif", False)),
                             "debut": min(23, max(0, int(h.get("debut", 8)))), "fin": min(24, max(0, int(h.get("fin", 22))))}
        m = d.get("marches")
        if isinstance(m, dict) and marche == "or":
            r["marches"] = {k: bool(v) for k, v in m.items() if k in MARCHES}
        ecrire(F(marche)["reglages"], r)
        return r


VERROU_LANCER = threading.Lock()


def lancer_trade(d, marche="or"):
    """Bouton « Lancer maintenant » sous une tactique : demande au robot d'ouvrir tout de suite un trade pour cette
    tactique (même stop / objectif / taille), sans attendre la fin de la bougie. Répond avec le vrai résultat du robot."""
    sens = {"ACHAT": 1, "VENTE": -1, 1: 1, -1: -1}.get(d.get("sens"))
    tactique, symbole = d.get("tactique"), d.get("symbole") or ("BTCUSD" if marche == "btc" else "XAUUSD")
    if sens is None or not isinstance(tactique, str) or not isinstance(symbole, str):
        return {"ok": False, "fait": False, "message": "Demande incomplète."}
    e = lire(F(marche)["etat"], {})
    eq = ((((e.get("marches") or {}).get(symbole) or {}).get("conditions") or {}).get("equipe")) or []
    m = next((x for x in eq if x.get("id") == tactique), None)
    if m is None and not (tactique == "robot" and (((e.get("marches") or {}).get(symbole) or {}).get("actif"))):
        return {"ok": False, "fait": False, "message": "Tactique introuvable sur ce marché."}
    if time.time() - (e.get("maj") or 0) > 90:
        return {"ok": False, "fait": False, "message": "Le robot ne répond pas en ce moment : rien n'a été lancé. Réessaie dans une minute."}
    memoire = os.path.join(ICI, "memoire_btc.json") if marche == "btc" else MEMOIRE
    with VERROU_LANCER:      # un seul lancement à la fois (double appui = le 2e attend, puis le robot le refuse)
        with VERROU:
            c = lire(F(marche)["commandes"], {"id": 0})
            nouv = {"id": int(c.get("id", 0)) + 1, "action": "lancer", "tactique": tactique, "symbole": symbole,
                    "sens": sens, "t": int(time.time())}
            ecrire(F(marche)["commandes"], nouv)
        fin = time.time() + 20
        while time.time() < fin:
            time.sleep(0.15)
            mem = lire(memoire, {})
            if int(mem.get("commande_id", 0)) >= nouv["id"]:
                r = mem.get("resultat") or {}
                if r.get("id") == nouv["id"]:
                    return {"ok": True, "fait": bool(r.get("ok")), "message": r.get("texte") or ""}
                return {"ok": True, "fait": False, "message": "Le robot a reçu la demande mais n'a rien lancé."}
    return {"ok": True, "fait": False,
            "message": "Le robot n'a pas répondu à temps. Regarde tes positions avant de recommencer."}


def commande(d, marche="or"):
    if d.get("action") == "lancer":
        return lancer_trade(d, marche)
    if d.get("action") not in ("fermer", "moitie", "fermer_tout", "tout_couper", "stop_entree", "securiser_maintenant"):
        return {"ok": False, "message": "Commande inconnue."}
    avant = {p.get("ticket"): p.get("taille") for p in lire(F(marche)["etat"], {}).get("positions") or []}
    with VERROU:
        c = lire(F(marche)["commandes"], {"id": 0})
        nouv = {"id": int(c.get("id", 0)) + 1, "action": d["action"], "ticket": d.get("ticket"), "t": int(time.time())}
        ecrire(F(marche)["commandes"], nouv)
    # Le robot se réveille dès que la commande est écrite : on attend qu'il l'ait exécutée (sa mémoire est écrite
    # à la fin du tour, juste après l'état) pour répondre avec le vrai résultat. 6 s max, sinon simple accusé d'envoi.
    memoire = os.path.join(ICI, "memoire_btc.json") if marche == "btc" else MEMOIRE
    fin = time.time() + 6
    while time.time() < fin:
        time.sleep(0.15)
        if int(lire(memoire, {}).get("commande_id", 0)) >= nouv["id"]:
            break
    else:
        return {"ok": True, "fait": False, "message": "Commande envoyée au robot."}
    ouvertes = {p.get("ticket"): p.get("taille") for p in lire(F(marche)["etat"], {}).get("positions") or []}
    if d["action"] == "fermer":
        reste = d.get("ticket") in ouvertes
        texte = "Position fermée."
    elif d["action"] == "moitie":
        tk = d.get("ticket")
        reste = tk in ouvertes and ouvertes[tk] == avant.get(tk)
        texte = "Moitié encaissée." if tk in ouvertes else "Position fermée."
        r = lire(memoire, {}).get("resultat") or {}
        if r.get("id") == nouv["id"] and not r.get("ok"):
            return {"ok": True, "fait": False, "message": r.get("texte") or "Impossible d'encaisser la moitié : lot trop petit."}
    elif d["action"] in ("stop_entree", "securiser_maintenant"):
        pos = {p.get("ticket"): p for p in lire(F(marche)["etat"], {}).get("positions") or []}
        vises = [pos[d.get("ticket")]] if d["action"] == "stop_entree" and d.get("ticket") in pos else list(pos.values())
        a_proteger = [p for p in vises if (p.get("profit") or 0) > 0]
        protege = lambda p: (p.get("sl") or 0) > 0 and (p["sl"] - p.get("entree", 0)) * (1 if p.get("sens") == 1 else -1) >= -1e-9
        proteges = [p for p in a_proteger if protege(p)]
        if d["action"] == "stop_entree" and not a_proteger:
            return {"ok": True, "fait": False, "message": "Pas possible : la position n'est pas en gain."}
        if not a_proteger:
            return {"ok": True, "fait": False, "message": "Aucune position en gain à sécuriser."}
        reste = False
        texte = (f"{len(proteges)}/{len(a_proteger)} position(s) protégée(s) (stop à l'entrée)."
                 if d["action"] == "securiser_maintenant" else ("Stop remonté à l'entrée." if proteges else "Demande envoyée (à vérifier)."))
    else:
        reste = bool(ouvertes)
        texte = "Tout est fermé." + (" Robot coupé." if d["action"] == "tout_couper" else "")
    if reste:
        return {"ok": True, "fait": False, "message": "Commande reçue par le robot, mais rien n'a bougé (marché fermé ?)."}
    return {"ok": True, "fait": True, "message": texte}


# ---------- compte démo MT5 d'un autre utilisateur (envoyé par l'app via la passerelle) ----------
def enregistrer_compte(d):
    login = str(d.get("login", "")).strip()
    mdp = str(d.get("password", ""))
    serveur = str(d.get("server", "")).strip() or "MetaQuotes-Demo"
    if not login.isdigit() or not (4 <= len(login) <= 12):
        return {"ok": False, "message": "Le numéro de compte, c’est seulement des chiffres."}
    if not (4 <= len(mdp) <= 64) or not all(c.isprintable() and c not in "\r\n" for c in mdp + serveur) or len(serveur) > 64:
        return {"ok": False, "message": "Mot de passe ou serveur pas valable."}
    if PC:
        return enregistrer_compte_pc(int(login), mdp, serveur, d.get("reel_autorise") is True)
    fic = os.path.join(DATA, "mt5_compte.json")
    ecrire(fic, {"login": int(login), "password": mdp, "server": serveur}); os.chmod(fic, 0o600)
    ini = ("[Common]\r\nLogin=%s\r\nPassword=%s\r\nServer=%s\r\nKeepPrivate=1\r\nNewsEnable=0\r\n[Experts]\r\nAllowLiveTrading=1\r\n"
           "AllowDllImport=0\r\nEnabled=1\r\nAccount=0\r\nProfile=0\r\n") % (login, mdp, serveur)
    # liste des serveurs du courtier : celle de BlackBull pour un compte BlackBull (démo ou réel), sinon celle de MetaQuotes
    import shutil
    src = BB_DIR if "blackbull" in serveur.lower() else MT5_DIR
    try:
        os.makedirs(os.path.join(COMPTE_DIR, "Config"), exist_ok=True)
        shutil.copy2(os.path.join(src, "Config", "servers.dat"), os.path.join(COMPTE_DIR, "Config", "servers.dat"))
    except OSError as ex:
        print("servers.dat :", ex, flush=True)
    chemin = os.path.join(COMPTE_DIR, "demarrage.ini")
    open(chemin, "wb").write(b"\xff\xfe" + ini.encode("utf-16-le")); os.chmod(chemin, 0o600)
    # nouveau compte : on redémarre son terminal + son robot (le surveillant les relance dans la minute)
    subprocess.run(["pkill", "-9", "-f", f"pont_compte.py {COMPTE_ID}$"]); subprocess.run(["pkill", "-9", "-f", f"MT5 {COMPTE_ID}.terminal64.exe"])   # Wine ignore le TERM
    for f in ("memoire_robot.json", "etat_mt5.json"):
        try: os.remove(os.path.join(DATA, f))
        except OSError: pass
    try: os.remove(os.path.join(DATA, "robot.log"))
    except OSError: pass
    return {"ok": True, "message": "Compte enregistré. Le robot se connecte (1 à 3 minutes)."}


def enregistrer_compte_pc(login, mdp, serveur, reel_autorise):
    """Écrit le compte dans donnees/mt5_compte.json (jamais dans git), puis
    relance le robot pour qu'il s'y connecte."""
    fic = os.path.join(DATA, "mt5_compte.json")
    with VERROU_ROBOT:
        arreter_robot_pc()
        ecrire(fic, {"login": login, "password": mdp, "server": serveur, "reel_autorise": reel_autorise})
        try:
            os.chmod(fic, 0o600)
        except OSError:
            pass
        for f in ("memoire_robot.json", "etat_mt5.json", "type_compte.json", "robot.log"):
            try:
                os.remove(os.path.join(DATA, f))
            except OSError:
                pass
        ROBOT_PC["relancer"] = True
    return {"ok": True, "message": "Compte enregistré. Le robot se connecte à MetaTrader 5…"}


def oublier_compte_pc():
    with VERROU_ROBOT:
        arreter_robot_pc()
        for f in ("mt5_compte.json", "memoire_robot.json", "etat_mt5.json", "type_compte.json", "robot.log"):
            try:
                os.remove(os.path.join(DATA, f))
            except OSError:
                pass
        ROBOT_PC["relancer"] = True
    return {"ok": True, "message": "Compte retiré."}


def erreur_mt5(journal):
    """Traduit la dernière erreur du robot en mots simples. None si tout va bien."""
    lignes = [l for l in journal.splitlines() if l.strip()]
    if any("MT5_ABSENT" in l for l in lignes[-5:]):
        return {"cause": "paquet", "titre": "Il manque un morceau à Python",
                "conseil": "Ferme cette fenêtre et relance LANCER.bat : il installera le paquet MetaTrader5. "
                           "Vérifie que tu as bien Python 64 bits, et une connexion Internet."}
    if any("ROBOT_PLANTE" in l or "COMPTE_ILLISIBLE" in l for l in lignes[-5:]):
        return {"cause": "plantage", "titre": "Le robot s'est arrêté sur une erreur",
                "conseil": "Entre de nouveau ton compte ci-dessous. Si ça recommence, ouvre le fichier "
                           "version-pc/donnees/robot.log et copie ses dernières lignes dans une issue GitHub "
                           "(sans ton mot de passe)."}
    if any("pas un compte démo" in l for l in lignes[-5:]):
        return {"cause": "reel", "titre": "Ce compte est un compte RÉEL",
                "conseil": "Le robot refuse l'argent réel par défaut. Utilise un compte démo, "
                           "ou coche « compte réel » dans le formulaire si tu sais ce que tu fais."}
    ko = [l for l in lignes if "connexion MT5 impossible" in l]
    if not ko:
        return None
    dernier = ko[-1]
    if "-6" in dernier or "authoriz" in dernier.lower():
        return {"cause": "identifiants", "titre": "MetaTrader refuse ton numéro, ton mot de passe ou le serveur",
                "conseil": "Vérifie les trois cases. Mets le mot de passe PRINCIPAL, pas celui « investisseur ». "
                           "Attention aux 0 et aux O, et aux majuscules. Un compte démo MetaQuotes expire "
                           "après 30 jours sans connexion : dans ce cas, crée-en un nouveau."}
    if any(c in dernier for c in ("-10003", "-10004", "-10005")) or "ipc" in dernier.lower():
        return {"cause": "terminal", "titre": "MetaTrader 5 ne s'ouvre pas",
                "conseil": "Installe MetaTrader 5 (metatrader5.com), ouvre-le une fois, puis réessaie. "
                           "S'il est déjà installé, ferme-le et laisse le robot l'ouvrir."}
    return {"cause": "autre", "titre": "Connexion à MetaTrader impossible",
            "conseil": "Vérifie ta connexion Internet et le nom exact du serveur (par exemple MetaQuotes-Demo)."}


def etat_mt5_pc():
    c = lire(os.path.join(DATA, "mt5_compte.json"), None)
    try:
        journal = open(os.path.join(DATA, "robot.log"), encoding="utf-8", errors="replace").read()[-4000:]
        journal = journal.split("robot du compte PC")[-1]
    except OSError:
        journal = ""
    e = lire(ETAT, {})
    connecte = time.time() - e.get("maj", 0) < 120
    err = None if connecte else erreur_mt5(journal)
    t = lire(os.path.join(DATA, "type_compte.json"), {})
    return {"pc": True, "configure": c is not None,
            "login": str((c or {}).get("login", "")), "serveur": (c or {}).get("server", ""),
            "connecte": connecte, "algo": e.get("algo", True) if connecte else None,
            "reel": bool(t.get("reel")), "reel_autorise": bool((c or {}).get("reel_autorise")),
            "limites": t.get("limites"), "erreur": err,
            "refus_reel": bool(err and err["cause"] == "reel"),
            "connexion_ko": bool(err and err["cause"] != "reel")}


def etat_mt5():
    """Pour l'app : le compte MT5 est-il branché ? (refus si compte réel, erreur de connexion)."""
    c = lire(os.path.join(DATA, "mt5_compte.json"), {})
    try:
        log = open(os.path.join(DATA, "robot.log"), encoding="utf-8", errors="replace").read()[-3000:].split("robot du compte")[-1]
    except OSError:
        log = ""
    connecte = time.time() - lire(ETAT, {}).get("maj", 0) < 300
    return {"login": str(c.get("login", "")), "serveur": c.get("server", ""), "connecte": connecte,
            "refus_reel": "pas un compte démo" in log, "connexion_ko": "connexion MT5 impossible" in log and not connecte,
            "reel": type_compte() == "RÉEL",
            "limites": {**(lire(os.path.join(DATA, "type_compte.json"), {}).get("limites") or {}), **(lire(REGLAGES, {}).get("plafonds") or {})} or None}

def hote_autorise(hote):
    """Contre le « DNS rebinding » : une page piégée qui se ferait passer pour
    ce serveur arriverait avec son propre nom de domaine. On n'accepte que
    localhost ou une adresse IP écrite en chiffres."""
    h = (hote or "").strip().lower()
    if h.startswith("["):
        return True                      # IPv6 littérale
    h = h.rsplit(":", 1)[0]
    if h in ("localhost", ""):
        return True
    import ipaddress
    try:
        ipaddress.ip_address(h)
        return True
    except ValueError:
        return False


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def _refuse_si_etranger(self, ecriture):
        """True (et répond 403) si la requête vient d'un autre site ouvert dans
        le navigateur. Sans ça, n'importe quelle page web pourrait fermer tes
        trades ou changer ton compte en visant 127.0.0.1. L'app iPhone n'envoie
        pas d'en-tête Origin : elle passe."""
        if not hote_autorise(self.headers.get("Host")):
            self.send_response(403); self.end_headers(); return True
        if ecriture:
            origine = self.headers.get("Origin")
            if origine and urllib.parse.urlsplit(origine).netloc.lower() != (self.headers.get("Host") or "").lower():
                self.send_response(403); self.end_headers(); return True
        return False

    def do_GET(self):
        if self._refuse_si_etranger(False):
            return
        u = urllib.parse.urlsplit(self.path); p = u.path.rstrip("/")
        q = dict(urllib.parse.parse_qsl(u.query))
        if PC and p in ("", "/index.html"):
            # Version PC : l'app (copie de l'app iPhone) est dans web/app/.
            self.send_response(302); self.send_header("Location", "/app/"); self.end_headers(); return
        if p.startswith("/app"):
            return self._app(p[4:].lstrip("/") or "index.html")
        if p in ("", "/dashboard", "/index.html", "/classique"):
            return self._fichier(page("dashboard.html"), "text/html; charset=utf-8")
        marche = "btc" if (q.get("marche") == "btc" or q.get("symbole") == "BTCUSD") and "btc" in FICHIERS else "or"
        FX = F(marche)
        if p == "/api/etat":
            data = lire(FX["etat"], {})
            data["marche"] = marche
            data["connecte"] = time.time() - data.get("maj", 0) < 300
            data["reglages"] = reglages(marche)
            data["stats"] = statistiques(data.get("trades", []))
            maintenant = time.time()
            data["annonces"] = [e for e in lire(ANNONCES, []) if e["t"] > maintenant - 3600][:12]
            data["journal"] = lire(FX["journal"], [])[:80]
            data["btc_dispo"] = "btc" in FICHIERS
            if PC:
                data["mt5"] = etat_mt5_pc()
            elif COMPTE_ID:
                data["mt5"] = etat_mt5()
            return self._json(data)
        if p == "/api/reglages":
            return self._json(reglages(marche))
        if p == "/api/bougies":
            sym = q.get("symbole", "XAUUSD")
            if sym not in MARCHES + ["BTCUSD"]:
                return self._json({"bougies": []})
            unite = q.get("unite")
            if unite in ("M15", "H1", "H4", "D1", "W1"):   # nouveau graphique : long historique, bougie en cours comprise
                b = lire(os.path.join(FX["bougies"], f"{sym}_{unite}.json"), None) or {"bougies": [], "echeance": unite}
            else:
                b = lire(os.path.join(FX["bougies"], f"{sym}.json"), {"bougies": []})
            e = lire(FX["etat"], {})
            debut = b["bougies"][0]["t"] if b.get("bougies") else 0
            dec = e.get("decalage_serveur", 7200)  # bougies en heure courtier, trades en heure réelle
            b["trades"] = [dict(t, t=t["t"] + dec, t_entree=(t["t_entree"] + dec) if t.get("t_entree") else None)
                           for t in e.get("trades", []) if t.get("symbole") == sym and t["t"] + dec >= debut]
            b["positions"] = [dict(x, ouvert=x["ouvert"] + dec) for x in e.get("positions", []) if x.get("symbole") == sym]
            b["decalage"] = dec  # pour afficher les heures des bougies en heure réelle
            return self._json(b)
        self.send_response(404); self.end_headers()

    def do_POST(self):
        if self._refuse_si_etranger(True):
            return
        u = urllib.parse.urlsplit(self.path); p = u.path.rstrip("/")
        if PC and p in ("/api/compte-mt5", "/api/oublier-compte"):
            # Le compte MT5 ne se change que depuis le PC lui-même, jamais
            # depuis un autre appareil du réseau (BG_RESEAU=1).
            if self.client_address[0] not in ("127.0.0.1", "::1", "::ffff:127.0.0.1"):
                return self._json({"ok": False, "message": "Le compte MetaTrader 5 se change depuis le PC, pas à distance."})
            if p == "/api/oublier-compte":
                return self._json(oublier_compte_pc())
            try:
                n = int(self.headers.get("Content-Length", "0"))
                d = json.loads(self.rfile.read(n)) if 0 < n < 4000 else {}
            except Exception:
                d = {}
            if not d:
                return self._json({"ok": False, "message": "Requête illisible. Recharge la page et réessaie."})
            return self._json(enregistrer_compte(d))
        if COMPTE_ID and p == "/api/compte-mt5":
            try:
                n = int(self.headers.get("Content-Length", "0"))
                d = json.loads(self.rfile.read(n)) if 0 < n < 2000 else {}
            except Exception:
                d = {}
            return self._json(enregistrer_compte(d))
        marche = "btc" if dict(urllib.parse.parse_qsl(u.query)).get("marche") == "btc" else "or"
        try:
            n = int(self.headers.get("Content-Length", "0"))
            d = json.loads(self.rfile.read(n)) if 0 < n < 5000 else {}
        except Exception:
            d = {}
        if d.get("marche") == "btc": marche = "btc"
        if "btc" not in FICHIERS: marche = "or"
        if p == "/api/reglages":
            return self._json(modifier_reglages(d, marche))
        if p == "/api/commande":
            return self._json(commande(d, marche))
        self.send_response(404); self.end_headers()

    def _json(self, obj):
        b = json.dumps(obj, ensure_ascii=False, separators=(",", ":")).encode()
        gz = len(b) > 2000 and "gzip" in (self.headers.get("Accept-Encoding") or "")
        if gz:
            b = gzip.compress(b, 5)
        self.send_response(200); self.send_header("Content-Type", "application/json; charset=utf-8")
        if gz:
            self.send_header("Content-Encoding", "gzip")
        self.send_header("Content-Length", str(len(b))); self.send_header("Cache-Control", "no-store"); self.end_headers()
        self.wfile.write(b)

    def _app(self, nom):
        """Un fichier de web/app/, et rien d'autre : pas de « .. », pas de
        sous-dossier, seulement les types de l'interface."""
        types = {".html": "text/html; charset=utf-8", ".css": "text/css; charset=utf-8",
                 ".js": "text/javascript; charset=utf-8", ".svg": "image/svg+xml", ".png": "image/png",
                 ".jpg": "image/jpeg", ".mp4": "video/mp4", ".woff2": "font/woff2"}
        ext = os.path.splitext(nom)[1].lower()
        if "/" in nom or "\\" in nom or nom.startswith(".") or ext not in types:
            self.send_response(404); self.end_headers(); return
        dossier = os.path.join(os.path.dirname(page("dashboard.html")), "app")
        return self._fichier(os.path.join(dossier, nom), types[ext])

    def _fichier(self, chemin, kind):
        try:
            b = open(chemin, "rb").read()
        except OSError:
            self.send_response(404); self.end_headers(); return
        self.send_response(200); self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(b))); self.send_header("Cache-Control", "no-store"); self.end_headers()
        self.wfile.write(b)


if __name__ == "__main__":
    if COMPTE_ID:
        os.makedirs(BOUGIES, exist_ok=True)
    # Par defaut le serveur n'ecoute que la machine elle-meme : rien ne sort.
    # BG_RESEAU=1 l'ouvre au reseau local, pour que l'iPhone puisse joindre
    # ce PC sans passer par un serveur en ligne. A ne faire que sur un reseau
    # de confiance : la page ne demande pas de mot de passe.
    reseau = os.environ.get("BG_RESEAU") == "1"
    hote = "0.0.0.0" if reseau else "127.0.0.1"
    if reseau:
        import socket as _s
        try:
            with _s.socket(_s.AF_INET, _s.SOCK_DGRAM) as d:
                d.connect(("10.255.255.255", 1)); ip = d.getsockname()[0]
        except OSError:
            ip = "l'adresse IP de ce PC"
        print(f"Ouvert au reseau local : http://{ip}:{PORT}")
        print("A mettre dans Secret.swift de l'app iPhone (meme Wi-Fi).")
    # On prend le port AVANT de lancer le robot : si BillyGold tourne déjà, ou
    # si un autre programme occupe le port, aucun second robot ne démarre.
    try:
        serveur_http = ThreadingHTTPServer((hote, PORT), H)
    except OSError:
        print(f"\n  Le port {PORT} est déjà pris : BillyGold tourne peut-être déjà,")
        print("  ou un autre programme l'utilise. Ferme l'autre fenêtre BillyGold,")
        print("  ou redémarre le PC, puis relance.\n")
        if PC:
            try:
                input("  Appuie sur Entrée pour fermer.")
            except EOFError:
                pass
        sys.exit(1)
    for f in ((surveiller, alertes, resumes) if COMPTE_ID else (surveiller, calendrier, alertes, resumes)):
        threading.Thread(target=f, daemon=True).start()
    serveur_http.serve_forever()
