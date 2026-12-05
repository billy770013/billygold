#!/usr/bin/env python3
"""BillyGold — PASSERELLE MULTI-UTILISATEURS (15/11/2026).
Une seule app BillyGold pour tout le monde : écran de connexion (identifiant + mot de passe).
- Chaque utilisateur = son compte démo MT5 + son terminal + son robot + son serveur (serveur.py BG_COMPTE=<id>,
  service billygold-compte@<id>). Billy = le serveur historique (8772, avec le BTC), mot de passe = celui de Pour Billy.
- Créer un compte depuis l'app : code d'invitation (<secrets>/invitation) + identifiant + mot de passe + compte démo MT5.
- Page web à lien secret pour l'identifiant de l'iPhone (UDID), obligatoire chez Apple pour installer l'app de test.
nginx : /billygold-app/ -> 127.0.0.1:8774 (pas de auth_basic : la passerelle vérifie elle-même)."""
import base64, hashlib, hmac, http.client, json, os, re, secrets, shutil, subprocess, threading, time, urllib.parse, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import sys as _sys
_sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import live   # 16/11 : widget + activité en direct (APNs)
import depots_build as DEPOTS   # 20/11 : dépôt d'un projet .zip -> compilé avec le compte de Billy
import support as AIDE

# Identifiant du compte administrateur. Mets BG_PROPRIETAIRE dans l'environnement
# pour en choisir un autre. C'est le seul compte qui voit /admin/.
PROPRIETAIRE = os.environ.get("BG_PROPRIETAIRE", "admin")

# Dossier des secrets (jetons, clés Apple, canaux de notification).
# Rien de tout ça n'est dans le dépôt : chacun met les siens.
SECRETS = os.environ.get("BG_SECRETS", os.path.expanduser("~/.billygold"))

# Identifiants des ipa (profils d'installation iPhone). Mets les tiens.
BUNDLE_GOLD = os.environ.get("BG_BUNDLE_GOLD", "com.exemple.billygold")   # identifiant de TON ipa          # guide d'arrivée, « J'ai un problème », avertissement sur les risques

ICI = os.path.dirname(os.path.abspath(__file__))
PORT = 8774
UTIL = os.path.join(ICI, "utilisateurs.json")
WINE_PF = os.path.join(ICI, "wine11", "drive_c", "Program Files")
MODELE = os.path.join(WINE_PF, "MT5 modele")
PUBLIC = os.environ.get("BG_PUBLIC", "https://exemple.tld")   # l'adresse publique de TON serveur
IPHONES = os.path.join(ICI, "iphones.json")
OTA = "/srv/billybuild/i-3ca553629d7f2fd0/billygold"
MAX_UTILISATEURS = 8
VERROU = threading.Lock()
ECHECS = {}


def lire(chemin, defaut):
    try:
        return json.load(open(chemin, encoding="utf-8"))
    except Exception:
        return defaut


def ecrire(chemin, obj, prive=False):
    tmp = chemin + ".tmp"
    json.dump(obj, open(tmp, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    if prive:
        os.chmod(tmp, 0o600)
    os.replace(tmp, chemin)


def hacher(mdp, sel=None):
    sel = sel or secrets.token_bytes(16)
    return "scrypt$" + sel.hex() + "$" + hashlib.scrypt(mdp.encode(), salt=sel, n=16384, r=8, p=1).hex()


def verifier(mdp, h):
    try:
        _, s, v = h.split("$")
        return hmac.compare_digest(hacher(mdp, bytes.fromhex(s)).split("$")[2], v)
    except Exception:
        return False


def utilisateurs():
    return lire(UTIL, {}).get("utilisateurs", {})


MAX_ROBOTS = 10        # robots démo en plus de ceux de Billy (or + BTC) : ~300 Mo de mémoire chacun
MAX_PAR_PERSONNE = 4


def comptes_de(u):
    """Les comptes démo d'un utilisateur : [{id, nom, port, marche, robot}] (robot = instance billygold-compte@id)."""
    if u.get("type") == "build":            # 15/11 : compte créé sur le site BillyBuild (aucun robot)
        return u.get("comptes") or []
    if u.get("comptes"):
        return u["comptes"]
    return [{"id": u.get("compte") or "or", "nom": "Compte 1", "port": u["port"], "marche": "or", "robot": bool(u.get("compte"))}]


def tous_les_robots(U):
    return [c for u in U.values() for c in comptes_de(u) if c.get("robot")]


def port_libre(U):
    return max([c["port"] for u in U.values() for c in comptes_de(u)] + [8779]) + 1


def creer_robot(rid, port):
    """Dossier, terminal MT5 à part, canal ntfy, service : tout ce qu'il faut pour un robot de plus."""
    os.makedirs(os.path.join(ICI, "comptes", rid, "bougies"), exist_ok=True)
    os.chmod(os.path.join(ICI, "comptes", rid), 0o700)
    dest = os.path.join(WINE_PF, f"MT5 {rid}")
    if not os.path.isdir(dest):
        shutil.copytree(MODELE, dest, symlinks=True)
    canal = os.path.join(SECRETS, f"ntfy_{rid}")
    if not os.path.exists(canal):
        open(canal, "w").write("billygold-" + secrets.token_urlsafe(16) + "\n"); os.chmod(canal, 0o600)


def brancher_mt5(rid, port, d):
    subprocess.run(["systemctl", "enable", "--now", f"billygold-compte@{rid}"], capture_output=True)
    for _ in range(30):   # le serveur du robot démarre
        try:
            st, _, b = mandat(port, "POST", "/api/compte-mt5", json.dumps({"login": str(d.get("login", "")).strip(), "password": d.get("password", ""),
                                                                            "server": d.get("server", "")}).encode(), {"Content-Type": "application/json"})
            return json.loads(b)
        except OSError:
            time.sleep(1)
    return {"ok": True, "message": "Le robot démarre."}


def supprimer_robot(rid):
    subprocess.run(["systemctl", "disable", "--now", f"billygold-compte@{rid}"], capture_output=True)
    subprocess.run(["pkill", "-9", "-f", f"pont_compte.py {rid}$"]); subprocess.run(["pkill", "-9", "-f", f"MT5 {rid}.terminal64.exe"])
    time.sleep(2)
    shutil.rmtree(os.path.join(ICI, "comptes", rid), ignore_errors=True)
    shutil.rmtree(os.path.join(WINE_PF, f"MT5 {rid}"), ignore_errors=True)
    try: os.remove(os.path.join(SECRETS, f"ntfy_{rid}"))
    except OSError: pass


def ajouter_compte(ident, d):
    if not str(d.get("login", "")).strip().isdigit():
        return 400, {"ok": False, "message": "Numéro de compte MT5 : seulement des chiffres."}
    nom = re.sub(r"[^\w ’'.-]", "", str(d.get("nom", "")).strip())[:20]
    with VERROU:
        tout = lire(UTIL, {"utilisateurs": {}}); U = tout["utilisateurs"]; u = U[ident]
        cs = comptes_de(u)
        if sum(1 for c in cs if c.get("robot")) >= MAX_PAR_PERSONNE:
            return 409, {"ok": False, "message": f"{MAX_PAR_PERSONNE} comptes démo maximum par personne."}
        if len(tous_les_robots(U)) >= MAX_ROBOTS:
            return 409, {"ok": False, "message": "Plus de place sur le serveur. Préviens Billy."}
        n = 2
        while any(c["id"] == f"{ident}{n}" for c in tous_les_robots(U)) or os.path.exists(os.path.join(ICI, "comptes", f"{ident}{n}")):
            n += 1
        rid, port = f"{ident}{n}", port_libre(U)
        creer_robot(rid, port)
        cs = cs + [{"id": rid, "nom": nom or f"Compte {len(cs) + 1}", "port": port, "marche": "or", "robot": True}]
        u["comptes"] = cs
        ecrire(UTIL, tout, prive=True)
    mettre_en_attente(rid, d)
    synchroniser(ident, nouveau=rid)
    return 200, {"ok": True, "message": "Compte enregistré. Le robot se connecte (1 à 3 minutes).", "id": rid}


def retirer_compte(ident, rid):
    with VERROU:
        tout = lire(UTIL, {"utilisateurs": {}}); u = tout["utilisateurs"][ident]
        cs = comptes_de(u)
        c = next((x for x in cs if x["id"] == rid), None)
        if not c or not c.get("robot"):
            return 400, {"ok": False, "message": "Ce compte ne peut pas être retiré."}
        if len(cs) <= 1:
            return 400, {"ok": False, "message": "Il te faut au moins un compte."}
        u["comptes"] = [x for x in cs if x["id"] != rid]
        ecrire(UTIL, tout, prive=True)
    supprimer_robot(rid)
    return 200, {"ok": True, "message": "Compte retiré."}


def accepter_avertissement(ident, ip):
    with VERROU:
        tout = lire(UTIL, {"utilisateurs": {}}); u = tout["utilisateurs"].get(ident)
        if not u:
            return 404, {"ok": False}
        AIDE.accepter_avertissement(u, ip)
        ecrire(UTIL, tout, prive=True)
    return 200, {"ok": True}


def corriger_mt5(fiche, d):
    """21/11 : l'utilisateur corrige le numéro / mot de passe / serveur MT5 d'un de ses comptes (guide d'arrivée)."""
    c = next((x for x in comptes_de(fiche) if x["id"] == str(d.get("compte", "")) and x.get("robot")), None)
    if not c:
        return 404, {"ok": False, "message": "Compte introuvable."}
    if not str(d.get("login", "")).strip().isdigit():
        return 400, {"ok": False, "message": "Numéro de compte MT5 : seulement des chiffres."}
    if not d.get("password") or not str(d.get("server", "")).strip():
        return 400, {"ok": False, "message": "Mets le mot de passe et le serveur."}
    if os.path.exists(os.path.join(ICI, "comptes", c["id"], "mt5_attente.json")) or not actif(fiche):
        mettre_en_attente(c["id"], d)
        return 200, {"ok": True, "message": "Enregistré. Le robot l’utilisera à la prochaine synchronisation."}
    r = brancher_mt5(c["id"], c["port"], d)
    return 200, {"ok": bool(r.get("ok", True)), "message": r.get("message") or "Enregistré. Le robot se reconnecte (1 à 3 minutes)."}


def qui(entete, ip):
    """Basic auth -> (identifiant, fiche) ou (None, None)."""
    if not entete or not entete.startswith("Basic "):
        return None, None
    try:
        ident, mdp = base64.b64decode(entete[6:]).decode().split(":", 1)
    except Exception:
        return None, None
    ident = ident.strip().lower()
    n, t0 = ECHECS.get(ip, (0, 0))
    if n >= 10 and time.time() - t0 < 900:
        return None, None
    u = utilisateurs().get(ident)
    if u and verifier(mdp, u["hash"]):
        ECHECS.pop(ip, None)
        return ident, u
    ECHECS[ip] = (n + 1, time.time())
    return None, None


def mandat(port, methode, chemin, corps, entetes):
    c = http.client.HTTPConnection("127.0.0.1", port, timeout=40)
    h = {k: v for k, v in entetes.items() if k.lower() in ("content-type", "accept-encoding")}
    c.request(methode, chemin, body=corps, headers=h)
    r = c.getresponse()
    return r.status, {k: v for k, v in r.getheaders() if k.lower() in ("content-type", "content-encoding", "cache-control")}, r.read()


def creer(d):
    # Pas de code d'invitation : le lien du site suffit. Le robot démarre dès que le compte MT5 est branché.
    ident = str(d.get("identifiant", "")).strip().lower()
    mdp = str(d.get("motDePasse", ""))
    if not re.fullmatch(r"[a-z0-9]{3,16}", ident):
        return 400, {"ok": False, "message": "Identifiant : 3 à 16 lettres ou chiffres, sans espace."}
    if len(mdp) < 6:
        return 400, {"ok": False, "message": "Mot de passe : 6 caractères minimum."}
    login = str(d.get("login", "")).strip()
    if not login.isdigit():
        return 400, {"ok": False, "message": "Numéro de compte MT5 : seulement des chiffres."}
    with VERROU:
        tout = lire(UTIL, {"utilisateurs": {}})
        U = tout["utilisateurs"]
        if ident in U or ident in (PROPRIETAIRE, "modele"):
            return 409, {"ok": False, "message": "Cet identifiant est déjà pris."}
        if len(tous_les_robots(U)) >= MAX_ROBOTS:
            return 409, {"ok": False, "message": "Plus de place sur le serveur. Préviens Billy."}
        port = port_libre(U)
        creer_robot(ident, port)
        U[ident] = {"hash": hacher(mdp), "cree": int(time.time()),
                    "comptes": [{"id": ident, "nom": "Compte 1", "port": port, "marche": "or", "robot": True}]}
        ecrire(UTIL, tout, prive=True)
    mettre_en_attente(ident, d)
    synchroniser(ident)
    return 200, {"ok": True, "message": "Compte créé !"}



# ---------- ACCÈS ----------
# Version libre : pas d'abonnement, pas de paiement. Tout compte créé a accès.
# Le seul verrou qui reste est « bloqué », posé à la main par l'administrateur.


def actif(u):
    """Accès ouvert ? Oui, sauf compte bloqué par l'administrateur."""
    return not u.get("bloque")


def mettre_en_attente(rid, d):
    """Compte MT5 gardé de côté, branché au robot à la synchronisation suivante."""
    f = os.path.join(ICI, "comptes", rid, "mt5_attente.json")
    ecrire(f, {"login": str(d.get("login", "")).strip(), "password": d.get("password", ""), "server": d.get("server", "")}, prive=True)


def synchroniser(ident, nouveau=None):
    """Démarre les robots d'un utilisateur s'il a accès, les arrête sinon (fichiers et compte MT5 gardés)."""
    U = utilisateurs(); u = U.get(ident)
    if not u:
        return
    ouvert = actif(u)
    for c in comptes_de(u):
        if not c.get("robot"):
            continue
        rid, svc = c["id"], f"billygold-compte@{c['id']}"
        attente = os.path.join(ICI, "comptes", rid, "mt5_attente.json")
        if ouvert:
            tourne = subprocess.run(["systemctl", "is-active", "--quiet", svc]).returncode == 0
            if not tourne or os.path.exists(attente):
                d = lire(attente, None)
                if d:
                    brancher_mt5(rid, c["port"], d)   # active le service + envoie le compte MT5
                    os.remove(attente)
                else:
                    subprocess.run(["systemctl", "enable", "--now", svc], capture_output=True)
        else:
            if subprocess.run(["systemctl", "is-active", "--quiet", svc]).returncode == 0:
                subprocess.run(["systemctl", "disable", "--now", svc], capture_output=True)
                subprocess.run(["pkill", "-9", "-f", f"pont_compte.py {rid}$"]); subprocess.run(["pkill", "-9", "-f", f"MT5 {rid}.terminal64.exe"])
                print("robot arrêté :", rid, flush=True)


def veilleur():
    """Toutes les 10 min : remet en route les robots des comptes non bloqués."""
    while True:
        time.sleep(600)
        for ident in utilisateurs():
            try:
                synchroniser(ident)
            except Exception as ex:
                print("veilleur :", ident, ex, flush=True)


# ---------- TABLEAU DE BORD ADMIN (15/11/2026) : Billy voit et gère tous les utilisateurs ----------
from datetime import datetime as _dt
from zoneinfo import ZoneInfo as _Zone


def _etat_compte(c):
    """Résumé d'un compte (robot) : connecté, solde, gain du jour, positions…"""
    try:
        st, _, b = mandat(c["port"], "GET", f"/api/etat?marche={c['marche']}", None, {})
        e = json.loads(b)
    except Exception:
        return {"id": c["id"], "nom": c["nom"], "joignable": False}
    debut = _dt.now(_Zone("Europe/Paris")).replace(hour=0, minute=0, second=0, microsecond=0).timestamp()
    tr = e.get("trades") or []
    jour = sum(t.get("pnl", 0) for t in tr if t.get("t", 0) >= debut) + sum(p.get("profit", 0) for p in (e.get("positions") or []))
    m = e.get("mt5") or {}
    return {"id": c["id"], "nom": c["nom"], "joignable": True, "connecte": bool(e.get("connecte")), "reel": bool(m.get("reel")),
            "login": m.get("login") or (str(e.get("compte")) if e.get("compte") else ""), "serveur": m.get("serveur", ""),
            "equity": e.get("equity"), "depart": e.get("depart"), "devise": e.get("devise", "EUR"), "jour": round(jour, 2),
            "positions": len(e.get("positions") or []), "trades": len(tr), "actif": bool((e.get("reglages") or {}).get("actif", True)),
            "refus_reel": bool(m.get("refus_reel")), "connexion_ko": bool(m.get("connexion_ko")),
            "dernier_trade": max([t.get("t", 0) for t in tr] or [0]), "limites": m.get("limites"),
            # 16/11 : le détail pour l'admin (positions, derniers trades, réglages, stats)
            "marche": c["marche"], "solde": e.get("solde") or e.get("balance"), "maj": e.get("maj"),
            "detail_positions": [{k: x.get(k) for k in ("ticket", "symbole", "nom", "sens", "taille", "entree", "prix", "sl", "tp",
                                                        "profit", "ouvert", "echeance", "tactique", "manuel", "au_stop", "a_objectif")}
                                 | {"protege": (x.get("sl") or 0) > 0 and ((x.get("sl") or 0) - (x.get("entree") or 0)) * (1 if x.get("sens") == 1 else -1) >= -1e-9}
                                 for x in (e.get("positions") or [])],
            "derniers_trades": [{k: t.get(k) for k in ("t", "symbole", "nom", "sens", "pnl", "raison", "lot")} for t in sorted(tr, key=lambda t: t.get("t", 0))[-15:]][::-1],
            "reglages": {k: (e.get("reglages") or {}).get(k) for k in ("actif", "securiser", "securiser_euros", "risque_pct", "perte_max_jour_pct",
                                                                         "pause_annonces", "echeance", "mode", "horaires")},
            "stats": {k: (e.get("stats") or {}).get(k) for k in ("nb", "taux", "total", "aujourdhui", "semaine", "facteur_profit")},
            "marge_libre": e.get("marge_libre"), "drawdown": e.get("drawdown"), "statut": e.get("statut"),
            # 16/11 : ce que trade chaque robot (marchés activés) + positions restées sur un marché désactivé
            "marches_actifs": [{"symbole": k, "nom": v.get("nom") or k, "echeance": v.get("echeance")}
                               for k, v in (e.get("marches") or {}).items() if isinstance(v, dict) and v.get("actif")],
            "marches_noms": {k: (v.get("nom") or k) for k, v in (e.get("marches") or {}).items() if isinstance(v, dict)}}


def _serveur():
    mem = {}
    for l in open("/proc/meminfo"):
        k, v = l.split(":"); mem[k] = int(v.split()[0])
    du = shutil.disk_usage("/")
    svc = {}
    for nom in ("billygold", "billygold-passerelle", "ipa-builder"):
        svc[nom] = subprocess.run(["systemctl", "is-active", "--quiet", nom]).returncode == 0
    return {"ram_pct": round((1 - mem["MemAvailable"] / mem["MemTotal"]) * 100), "ram_go": round(mem["MemTotal"] / 1048576, 1),
            "disque_pct": round(du.used / du.total * 100), "disque_libre_go": round(du.free / 1e9, 1),
            "charge": round(os.getloadavg()[0], 2), "uptime_j": round(float(open("/proc/uptime").read().split()[0]) / 86400, 1),
            "services": svc, "robots_max": MAX_ROBOTS}


def tableau_admin():
    from concurrent.futures import ThreadPoolExecutor
    U = utilisateurs(); pa = partages()
    taches = [(i, c) for i, u in U.items() for c in comptes_de(u)]
    with ThreadPoolExecutor(8) as ex:
        etats = list(ex.map(lambda ic: _etat_compte(ic[1]), taches))
    par_user = {}
    for (i, _), e in zip(taches, etats):
        par_user.setdefault(i, []).append(e)
    users = []
    for i, u in U.items():
        statut = "bloque" if u.get("bloque") else "ouvert"
        users.append({"ident": i, "nom": pa["noms"].get(i, ""), "cree": u.get("cree"), "statut": statut,
                      "bloque": bool(u.get("bloque")), "reel": bool((u.get("reel") or {}).get("autorise")), "limites": u.get("reel"),
                      "comptes": par_user.get(i, []), "apps": pa["apps"].get(i, []), "proprietaire": i == PROPRIETAIRE})
    users.sort(key=lambda x: (not x["proprietaire"], -(x.get("cree") or 0)))
    tous = [c for x in users for c in x["comptes"]]
    iph = [{"nom": f.get("nom"), "produit": f.get("produit"), "quand": f.get("quand"), "ok": f.get("enregistre"), "udid": u[-6:]}
           for u, f in lire(IPHONES, {}).items()]
    return {"genere": int(time.time()), "serveur": _serveur(), "utilisateurs": users, "iphones": iph,
            "totaux": {"utilisateurs": len(users),
                       "robots": sum(1 for c in tous if c.get("joignable")), "robots_connectes": sum(1 for c in tous if c.get("connecte")),
                       "positions": sum(c.get("positions", 0) for c in tous), "comptes_reels": sum(1 for c in tous if c.get("reel")),
                       "jour_eur": round(sum(c.get("jour", 0) for c in tous if c.get("devise", "EUR") == "EUR"), 2)}}


def action_admin(d):
    ident, quoi = str(d.get("ident", "")), d.get("action")
    if quoi in ("supprimer", "bloquer") and ident == PROPRIETAIRE:
        return 400, {"ok": False, "message": "Pas sur ton propre compte."}
    with VERROU:
        tout = lire(UTIL, {"utilisateurs": {}}); u = tout["utilisateurs"].get(ident)
        if not u:
            return 404, {"ok": False, "message": "Utilisateur introuvable."}
        msg = "OK"
        if quoi == "gratuit":
            return 410, {"ok": False, "message": "Plus d’abonnement dans cette version : tout compte non bloqué a accès."}
        elif quoi == "bloquer":
            u["bloque"] = bool(d.get("oui")); msg = "Bloqué : robots arrêtés, app verrouillée." if u["bloque"] else "Débloqué."
        elif quoi == "reel":
            r = u.setdefault("reel", {"perte_max_trade": 100, "perte_max_jour": 300, "lot_max": 1.0})
            r["autorise"] = bool(d.get("oui")); msg = "Comptes réels autorisés." if r["autorise"] else "Comptes réels interdits (ses robots réels s'arrêteront à la prochaine connexion)."
        elif quoi == "mdp":
            nouveau = "".join(secrets.choice("abcdefghjkmnpqrstuvwxyz23456789") for _ in range(8))
            u["hash"] = hacher(nouveau); msg = f"Nouveau mot de passe : {nouveau}"
        elif quoi == "nom":
            pa = partages(); pa["noms"][ident] = re.sub(r"[^\w ’'.-]", "", str(d.get("nom", "")))[:20]; ecrire(PARTAGES, pa); msg = "Nom changé."
        elif quoi == "supprimer":
            del tout["utilisateurs"][ident]
        else:
            if quoi != "robot":
                return 400, {"ok": False, "message": "Action inconnue."}
        ecrire(UTIL, tout, prive=True)
    if quoi == "supprimer":
        for c in comptes_de(u):
            if c.get("robot"):
                supprimer_robot(c["id"])
        pa = partages(); pa["apps"].pop(ident, None); pa["noms"].pop(ident, None); ecrire(PARTAGES, pa)
        return 200, {"ok": True, "message": f"{ident} supprimé (robots, fichiers, comptes)."}
    if quoi == "robot":   # mettre en pause / relancer un robot (réglage « Robot actif » de ce compte)
        c = next((x for x in comptes_de(u) if x["id"] == d.get("compte")), None)
        if not c:
            return 404, {"ok": False, "message": "Compte introuvable."}
        st, _, b = mandat(c["port"], "POST", f"/api/reglages?marche={c['marche']}", json.dumps({"actif": bool(d.get("oui"))}).encode(), {"Content-Type": "application/json"})
        return 200, {"ok": True, "message": "Robot relancé." if d.get("oui") else "Robot en pause (plus de nouvelle position)."}
    if quoi in ("bloquer", "gratuit"):
        threading.Thread(target=synchroniser, args=(ident,), daemon=True).start()
    return 200, {"ok": True, "message": msg}


COMMANDES_ADMIN = ("moitie", "fermer", "stop_entree", "securiser_maintenant", "fermer_tout", "tout_couper")
REGLAGES_ADMIN = ("actif", "securiser", "securiser_euros", "risque_pct", "perte_max_jour_pct", "pause_annonces")


def _compte_de(ident, compte_id):
    u = utilisateurs().get(ident)
    return next((c for c in comptes_de(u) if c["id"] == compte_id), None) if u else None


def commande_admin(d):
    """16/11 : Billy agit sur le compte d'un utilisateur (encaisser ½, stop à l'entrée, fermer, sécuriser, tout fermer)."""
    c = _compte_de(str(d.get("ident", "")), d.get("compte"))
    if not c:
        return 404, {"ok": False, "message": "Compte introuvable."}
    if d.get("commande") not in COMMANDES_ADMIN:
        return 400, {"ok": False, "message": "Commande inconnue."}
    corps = {"action": d["commande"]}
    if d.get("ticket") is not None:
        corps["ticket"] = int(d["ticket"])
    try:
        st, _, b = mandat(c["port"], "POST", f"/api/commande?marche={c['marche']}", json.dumps(corps).encode(), {"Content-Type": "application/json"})
        r = json.loads(b)
    except Exception as ex:
        return 502, {"ok": False, "message": f"Le robot ne répond pas ({ex.__class__.__name__})."}
    journal_actions(d, r)
    return 200, {"ok": bool(r.get("ok")), "fait": bool(r.get("fait")), "message": r.get("message") or ""}


def reglage_admin(d):
    c = _compte_de(str(d.get("ident", "")), d.get("compte"))
    if not c:
        return 404, {"ok": False, "message": "Compte introuvable."}
    v = {k: d["valeurs"][k] for k in REGLAGES_ADMIN if isinstance(d.get("valeurs"), dict) and k in d["valeurs"]}
    if not v:
        return 400, {"ok": False, "message": "Rien à changer."}
    try:
        st, _, b = mandat(c["port"], "POST", f"/api/reglages?marche={c['marche']}", json.dumps(v).encode(), {"Content-Type": "application/json"})
        r = json.loads(b)
    except Exception as ex:
        return 502, {"ok": False, "message": f"Le robot ne répond pas ({ex.__class__.__name__})."}
    journal_actions(d, {"message": "réglages " + json.dumps(v, ensure_ascii=False)})
    return 200, {"ok": True, "message": "Réglage enregistré.", "reglages": {k: r.get(k) for k in REGLAGES_ADMIN}}


def securiser_tous():
    """Bouton « Sécuriser tout le monde » (la nuit) : chaque compte, chaque position en gain -> moitié / stop à l'entrée."""
    from concurrent.futures import ThreadPoolExecutor
    taches = [(i, c) for i, u in utilisateurs().items() for c in comptes_de(u)]
    def un(ic):
        i, c = ic
        code, r = commande_admin({"ident": i, "compte": c["id"], "commande": "securiser_maintenant"})
        return {"ident": i, "compte": c["nom"], "message": r.get("message", "")}
    with ThreadPoolExecutor(8) as ex:
        res = list(ex.map(un, taches))
    return 200, {"ok": True, "message": "\n".join(f"{x['ident']} · {x['compte']} : {x['message']}" for x in res), "details": res}


def journal_actions(d, r):
    """Trace de tout ce que l'admin fait sur les comptes des autres (fichier privé)."""
    try:
        with open(os.path.join(ICI, "admin_actions.log"), "a") as f:
            f.write(f"{time.strftime('%Y-%m-%d %H:%M:%S')} {d.get('ident')} {d.get('compte')} {d.get('commande') or ''} "
                    f"{d.get('ticket') or ''} -> {r.get('message', '')}\n")
        os.chmod(os.path.join(ICI, "admin_actions.log"), 0o600)
    except OSError:
        pass


def journal_admin(compte_id):
    for u in utilisateurs().values():
        for c in comptes_de(u):
            if c["id"] == compte_id:
                f = os.path.join(ICI, "comptes", compte_id, "robot.log") if c.get("robot") else os.path.join(ICI, "robot.log")
                try:
                    def dec(b):   # le Python Windows du robot écrit en cp1252
                        try: return b.decode("utf-8")
                        except UnicodeDecodeError: return b.decode("cp1252", errors="replace")
                    lignes = [dec(l) for l in open(f, "rb").read().splitlines()[-80:]]
                except OSError:
                    lignes = ["(pas encore de journal)"]
                return 200, {"lignes": lignes}
    return 404, {"lignes": []}

# ---------- identifiant de l'iPhone (UDID) : page publique à lien secret ----------
def jeton():
    return open(os.path.join(SECRETS, "iphone_jeton")).read().strip()


def profil_udid():
    url = f"{PUBLIC}/billygold-app/iphone/{jeton()}/udid"
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
 <key>PayloadContent</key><dict>
  <key>URL</key><string>{url}</string>
  <key>DeviceAttributes</key><array><string>UDID</string><string>PRODUCT</string><string>DEVICE_NAME</string></array>
 </dict>
 <key>PayloadOrganization</key><string>BillyGold</string>
 <key>PayloadDisplayName</key><string>BillyGold — identifiant de l’iPhone</string>
 <key>PayloadDescription</key><string>Envoie seulement l’identifiant de cet iPhone pour pouvoir installer l’app BillyGold. Rien d’autre n’est lu ni installé.</string>
 <key>PayloadIdentifier</key><string>{BUNDLE_GOLD}.udid</string>
 <key>PayloadUUID</key><string>6B0A3C52-8D7E-4B7A-9C1D-2F4E5A6B7C8D</string>
 <key>PayloadType</key><string>Profile Service</string>
 <key>PayloadVersion</key><integer>1</integer>
</dict></plist>""".encode()


def enregistrer_iphone(udid, produit, nom):
    I = lire(IPHONES, {})
    fiche = {"udid": udid, "produit": produit, "nom": nom, "quand": int(time.time()), "enregistre": False, "erreur": ""}
    I[udid] = fiche; ecrire(IPHONES, I, prive=True)
    try:
        import jwt
        env = {}
        for l in open(os.path.join(SECRETS, "asc.env")):
            if "=" in l:
                k, v = l.strip().split("=", 1); env[k] = v.strip().strip('"\'')
        tok = jwt.encode({"iss": env["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
                         open(os.path.join(SECRETS, "asc.p8")).read(), algorithm="ES256", headers={"kid": env["ASC_KEY_ID"]})
        h = {"Authorization": "Bearer " + tok, "Content-Type": "application/json"}
        deja = json.load(urllib.request.urlopen(urllib.request.Request(
            "https://api.appstoreconnect.apple.com/v1/devices?limit=200&filter[udid]=" + urllib.parse.quote(udid), headers=h), timeout=30))["data"]
        if not deja:
            nom_apple = re.sub(r"[^\w .'-]", "", f"BillyGold {nom}")[:50] or "BillyGold"
            corps = json.dumps({"data": {"type": "devices", "attributes": {"name": nom_apple, "udid": udid, "platform": "IOS"}}}).encode()
            urllib.request.urlopen(urllib.request.Request("https://api.appstoreconnect.apple.com/v1/devices", data=corps, headers=h, method="POST"), timeout=30)
        fiche["enregistre"] = True
        # l'app doit être recompilée pour que son profil contienne ce nouvel iPhone
        urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:5967/lancer?id=billygold", data=b"", method="POST"), timeout=15)
        fiche["build_demande"] = int(time.time())
    except Exception as ex:
        fiche["erreur"] = ex.read().decode()[:300] if hasattr(ex, "read") else str(ex)
        print("iPhone :", fiche["erreur"], flush=True)
    I = lire(IPHONES, {}); I[udid] = fiche; ecrire(IPHONES, I, prive=True)


_PROFILS = {}


def udid_dans_app(udid):
    """Vrai test : l'iPhone est-il dans le profil de la dernière app publiée ? (lu dans l'ipa, mis en cache par version)"""
    import zipfile
    stamp = lire(os.path.join(OTA, "derniere.json"), {}).get("stamp", "")
    if stamp not in _PROFILS:
        try:
            z = zipfile.ZipFile(os.path.join(OTA, stamp, "App.ipa"))
            nom = next(n for n in z.namelist() if n.endswith(".app/embedded.mobileprovision"))
            _PROFILS[stamp] = z.read(nom).decode("latin-1")
        except Exception:
            return False
    return udid.upper() in _PROFILS[stamp].upper()


def etat_iphone(udid):
    f = lire(IPHONES, {}).get(udid or "", {})
    pret = bool(f.get("enregistre")) and udid_dans_app(udid)
    return {"iphone": bool(f), "nom": f.get("nom", ""), "ok": f.get("enregistre", False), "erreur": bool(f.get("erreur")),
            "app_prete": pret, "installer": f"{PUBLIC}/billybuild/i-3ca553629d7f2fd0/billygold/installer.html",
            "code": open(os.path.join(SECRETS, "invitation")).read().strip() if pret else ""}


# ---------- BILLYBUILD dans l'app (15/11/2026) : Billy compile tout ; les autres installent ce que Billy leur partage ----------
BUILD = 5967                                   # ipa_builder.py
PARTAGES = os.path.join(ICI, "partages.json")  # {"apps": {ident: [id projet, ...]}, "noms": {ident: "nom affiché"}}


def partages():
    d = lire(PARTAGES, {})
    d.setdefault("apps", {}); d.setdefault("noms", {})
    return d


def build_projets():
    return json.loads(mandat(BUILD, "GET", "/projets", None, {})[2])


def profil_contient(projet, udids):
    """La dernière ipa publiée de ce projet s'installe-t-elle sur ces iPhone ? (UDID dans son profil)"""
    import zipfile
    try:
        der = lire(f"/srv/billybuild/i-3ca553629d7f2fd0/{projet}/derniere.json", {})
        z = zipfile.ZipFile(f"/srv/billybuild/i-3ca553629d7f2fd0/{projet}/{der['stamp']}/App.ipa")
        prof = z.read(next(n for n in z.namelist() if n.endswith(".app/embedded.mobileprovision"))).decode("latin-1").upper()
        return all(u.upper() in prof for u in udids)
    except Exception:
        return False


def udids_de(ident):
    return [u for u, f in lire(IPHONES, {}).items() if f.get("enregistre") and f.get("ident") in (ident, None)]


def partager(ident_cible, projet, oui):
    with VERROU:
        d = partages(); l = d["apps"].setdefault(ident_cible, [])
        if oui and projet not in l: l.append(projet)
        if not oui and projet in l: l.remove(projet)
        ecrire(PARTAGES, d)
    recompile = False
    if oui and not profil_contient(projet, udids_de(ident_cible)):   # sa dernière version ne s'installerait pas chez lui
        try:
            mandat(BUILD, "POST", f"/lancer?id={urllib.parse.quote(projet)}", b"", {}); recompile = True
        except OSError:
            pass
    return {"ok": True, "recompile": recompile}


def admin(ident):
    """Le propriétaire, et tout compte marqué « admin » : accès complet."""
    return ident == PROPRIETAIRE or bool(utilisateurs().get(ident, {}).get("admin"))


def droit_cinema(ident):
    u = utilisateurs().get(ident)
    return bool(u and not u.get("bloque") and (admin(ident) or "billyfin" in partages()["apps"].get(ident, [])))

def signature_cinema(contenu):
    with open("/etc/billyfin-invitations/billybuild-signature", "rb") as fichier:
        return hmac.new(fichier.read(), contenu.encode(), hashlib.sha256).hexdigest()

def acces_cinema(ident):
    nom = base64.urlsafe_b64encode(ident.encode()).decode().rstrip("=")
    return nom + "." + signature_cinema("lecture:" + nom)

def verifier_cinema(entete):
    if not entete.startswith("Bearer ") or len(entete) > 400:
        return None
    nom, sep, signe = entete[7:].partition(".")
    if not sep or not re.fullmatch(r"[A-Za-z0-9_-]+", nom) or not re.fullmatch(r"[a-f0-9]{64}", signe):
        return None
    if not hmac.compare_digest(signe, signature_cinema("lecture:" + nom)):
        return None
    try:
        ident = base64.urlsafe_b64decode(nom+"===").decode()
    except ValueError:
        return None
    if not droit_cinema(ident):
        return None
    return signature_cinema("profil:" + ident)

AUTORISATIONS_CINEMA = {}
VERROU_CINEMA = threading.Lock()

def autoriser_iphone_cinema(h, ident):
    if not droit_cinema(ident):
        return h._json(403, {})
    try:
        challenge = json.loads(h._corps(512)).get("challenge")
    except (ValueError, AttributeError):
        return h._json(400, {})
    if not isinstance(challenge, str) or not re.fullmatch("[a-f0-9]{64}", challenge):
        return h._json(400, {})
    code = secrets.token_urlsafe(32)
    with VERROU_CINEMA:
        maintenant = time.monotonic()
        for k in list(AUTORISATIONS_CINEMA):
            if AUTORISATIONS_CINEMA[k][0] <= maintenant:
                del AUTORISATIONS_CINEMA[k]
        AUTORISATIONS_CINEMA[code] = (maintenant+90, challenge, ident)
    return h._json(200, {"code":code})

def echanger_iphone_cinema(h):
    try:
        d = json.loads(h._corps(1024))
        code,preuve = d["code"],d["preuve"]
        if not isinstance(code,str) or not isinstance(preuve,str) or not re.fullmatch("[a-f0-9]{64}",preuve):
            raise ValueError()
    except (TypeError, ValueError, KeyError):
        return h._json(400,{})
    with VERROU_CINEMA:
        entree = AUTORISATIONS_CINEMA.get(code)
        if not entree or entree[0]<=time.monotonic() or not hmac.compare_digest(entree[1],hashlib.sha256(preuve.encode()).hexdigest()):
            return h._json(403,{})
        del AUTORISATIONS_CINEMA[code]
    if not droit_cinema(entree[2]):
        return h._json(403,{})
    return h._json(200,{"lecture":acces_cinema(entree[2])})

def route_build(h, ident, p):
    """/build/... : Billy = tout BillyBuild ; les autres = seulement les apps partagées, en lecture + installation."""
    q = urllib.parse.urlsplit(h.path).query
    if h.command == "POST" and p == "/build/notif":       # 18/11 : jeton APNs de l'iPhone -> notifications de mises à jour
        try:
            d = json.loads(h._corps() or b"{}")
        except ValueError:
            d = {}
        return h._json(200, enregistrer_jeton_build(ident, d))
    if h.command == "POST" and p == "/build/cinema-autoriser":
        return autoriser_iphone_cinema(h, ident)
    # 20/11 : dépôt d'un projet d'app en .zip (tout utilisateur non bloqué)
    if h.command == "POST" and p == "/build/deposer":
        nom = urllib.parse.parse_qs(q).get("nom", [""])[0]
        try:
            r = DEPOTS.deposer(h.rfile, int(h.headers.get("Content-Length", "0") or 0), ident, nom, admin(ident))
        except DEPOTS.Refus as e:
            return h._json(400, {"ok": False, "message": str(e)})
        if not admin(ident):
            with VERROU:   # partage direct (sans relancer : l'agent sécurité passe d'abord)
                d = partages(); l = d["apps"].setdefault(ident, [])
                if r["id"] not in l: l.append(r["id"])
                ecrire(PARTAGES, d)
        dossier = os.path.join(DEPOTS.RACINE, ident, r["id"])
        threading.Thread(target=DEPOTS.verifier_puis_lancer, daemon=True,
                         args=(r["id"], dossier, lambda i: mandat(BUILD, "POST", f"/lancer?id={urllib.parse.quote(i)}", b"", {}))).start()
        return h._json(200, r)
    if h.command == "GET" and p == "/build/depots":
        pr = build_projets()
        e = json.loads(mandat(BUILD, "GET", "/etat?depuis=999999", None, {})[2])
        pr["en_cours_id"] = e.get("id") if e.get("en_cours") else None
        if admin(ident) and "tous" in q:
            tous = []
            for qui in set(DEPOTS._lire(DEPOTS.PROPRIOS, {}).values()):
                tous += [{**x, "qui": partages()["noms"].get(qui, qui)} for x in DEPOTS.mes_depots(qui, pr)]
            return h._json(200, {"depots": tous})
        return h._json(200, {"depots": DEPOTS.mes_depots(ident, pr)})
    if h.command == "POST" and p == "/build/depot-supprimer":
        id_ = urllib.parse.parse_qs(q).get("id", [""])[0]
        try:
            DEPOTS.supprimer(ident, id_, admin(ident))
        except DEPOTS.Refus as e:
            return h._json(400, {"ok": False, "message": str(e)})
        with VERROU:
            d = partages()
            for l in d["apps"].values():
                if id_ in l: l.remove(id_)
            ecrire(PARTAGES, d)
        return h._json(200, {"ok": True})
    if h.command == "POST" and p == "/build/depot-relancer":
        id_ = urllib.parse.parse_qs(q).get("id", [""])[0]
        qui = DEPOTS._lire(DEPOTS.PROPRIOS, {}).get(id_)
        if not qui or (qui != ident and not admin(ident)):
            return h._json(400, {"ok": False, "message": "Projet inconnu."})
        if DEPOTS.lire_etat(id_).get("statut") == "bloque" and not admin(ident):
            return h._json(403, {"ok": False, "message": "Bloqué par l'agent sécurité : seul Billy peut autoriser."})
        DEPOTS.maj_etat(id_, statut="lance", message="Compilation demandée…", aide=None)
        mandat(BUILD, "POST", f"/lancer?id={urllib.parse.quote(id_)}", b"", {})
        return h._json(200, {"ok": True})
    if admin(ident):
        if h.command == "GET" and p == "/build/projets":
            d = build_projets(); pa = partages()
            U = utilisateurs()
            I = lire(IPHONES, {})
            tel = lambda i: next((f.get("nom") or f.get("produit") for f in sorted(I.values(), key=lambda f: -f.get("quand", 0)) if f.get("ident") == i), "")
            d["personnes"] = sorted([{"ident": i, "nom": pa["noms"].get(i, i), "apps": pa["apps"].get(i, []), "iphone": tel(i),
                                      "cree": U[i].get("cree"), "site": U[i].get("type") == "build"} for i in U if not admin(i)],
                                    key=lambda x: -(x.get("cree") or 0))
            d["places"] = places()
            return h._json(200, d)
        if h.command == "GET" and p == "/build/etat":
            return h._json(200, json.loads(mandat(BUILD, "GET", "/etat?" + q, None, {})[2]))
        if h.command == "POST" and p in ("/build/lancer", "/build/tout", "/build/retirer", "/build/auto"):
            return h._json(200, json.loads(mandat(BUILD, "POST", p[len("/build"):] + "?" + q, b"", {})[2]))
        if h.command == "POST" and p == "/build/partager":
            try:
                d = json.loads(h._corps() or b"{}")
            except ValueError:
                d = {}
            if d.get("ident") not in utilisateurs() or admin(d.get("ident")):
                return h._json(400, {"ok": False, "message": "Personne inconnue."})
            if d.get("nom"):
                with VERROU:
                    pa = partages(); pa["noms"][d["ident"]] = re.sub(r"[^\w ’'.-]", "", str(d["nom"]))[:20]; ecrire(PARTAGES, pa)
            if d.get("projet"):
                if d["projet"] not in [x["id"] for x in build_projets()["projets"]]:
                    return h._json(400, {"ok": False, "message": "Projet inconnu."})
                return h._json(200, partager(d["ident"], d["projet"], bool(d.get("oui"))))
            return h._json(200, {"ok": True})
        return h._json(404, {})
    # les autres : seulement leurs apps, sans l'historique ni le journal de compilation
    if h.command == "GET" and p == "/build/projets":
        mes = partages()["apps"].get(ident, []) + ["billybuild"]   # 18/11 : tout le monde voit BillyBuild (mise à jour de l'app elle-même)
        out = []
        for x in build_projets()["projets"]:
            if x["id"] in mes:
                v = (x.get("versions") or [])[:1]
                out.append({"id": x["id"], "nom": x["nom"], "emoji": x.get("emoji", "📱"), "icone": x.get("icone"),
                            "versions": [{k: vv for k, vv in v[0].items() if k in ("stamp", "date", "version", "changements", "taille_mo", "manifest", "build")}] if v else [],
                            "installable": profil_contient(x["id"], udids_de(ident))})
        return h._json(200, {"projets": out})
    return h._json(404, {})


# ---------- NOTIFICATIONS BILLYBUILD (18/11/2026) ----------
# Chaque iPhone envoie son jeton APNs (/build/notif). Toutes les 30 s on regarde les versions publiées par BillyBuild :
# une nouvelle version -> notification « X est prête » à Billy (toutes les apps) et aux autres (leurs apps partagées + BillyBuild).
NOTIFS_BUILD = os.path.join(ICI, "build_notifs.json")      # {ident: [jetons APNs]}
VUS_BUILD = os.path.join(ICI, "build_notifs_vus.json")     # {projet: stamp déjà annoncé}
BUNDLE_BUILD = os.environ.get("BG_BUNDLE_BUILD", "com.exemple.billybuild")   # identifiant de TON ipa


def enregistrer_jeton_build(ident, d):
    j = str((d or {}).get("jeton", "")).lower()
    if not re.fullmatch(r"[0-9a-f]{64,200}", j):
        return {"ok": False}
    with VERROU:
        tout = lire(NOTIFS_BUILD, {})
        for k in list(tout):                      # un iPhone n'appartient qu'à un compte
            tout[k] = [x for x in tout[k] if x != j]
        tout[ident] = (tout.get(ident, []) + [j])[-5:]
        ecrire(NOTIFS_BUILD, {k: v for k, v in tout.items() if v}, prive=True)
    return {"ok": True}


def pousser_alerte_build(jeton, titre, texte, extra):
    c = live._conf()
    hote = "api.push.apple.com" if c.get("ENV") == "production" else "api.sandbox.push.apple.com"
    charge = {"aps": {"alert": {"title": titre, "body": texte}, "sound": "default"}, **extra}
    cmd = ["curl", "-s", "--http2", "-o", "-", "-w", "\n%{http_code}", "--max-time", "15",
           "-H", f"authorization: bearer {live._jeton_apple()}", "-H", "apns-push-type: alert",
           "-H", f"apns-topic: {BUNDLE_BUILD}", "-H", "apns-priority: 10",
           "-d", json.dumps(charge), f"https://{hote}/3/device/{jeton}"]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=20).stdout.strip().splitlines()
        return (int(out[-1]) if out else 0), (out[0] if len(out) > 1 else "")
    except Exception as ex:
        return 0, str(ex)


def annoncer_version(p, v):
    inscrits = lire(NOTIFS_BUILD, {})
    if p["id"] == "billybuild":
        titre = f"🆕 Nouvelle version de BillyBuild {v.get('version') or ''}".strip()
    else:
        titre = f"{p.get('emoji') or '📱'} {p['nom']} {v.get('version') or ''} est prête".strip()
    ch = v.get("changements") or []
    texte = (str(ch[0]) if ch else "Appuie pour l'installer.")[:160]
    retires = []
    for ident, jetons in inscrits.items():
        if not admin(ident):
            if p["id"] not in partages()["apps"].get(ident, []) + ["billybuild"]:
                continue
            if not profil_contient(p["id"], udids_de(ident)):   # cette version ne s'installerait pas sur son iPhone
                continue
        for j in jetons:
            code, raison = pousser_alerte_build(j, titre, texte, {"projet": p["id"]})
            print(f"notif build {p['id']} -> {ident} : {code} {raison[:80]}", flush=True)
            if code == 410 or "BadDeviceToken" in raison or "Unregistered" in raison:
                retires.append(j)
    if retires:
        with VERROU:
            tout = lire(NOTIFS_BUILD, {})
            ecrire(NOTIFS_BUILD, {k: [x for x in l if x not in retires] for k, l in tout.items()}, prive=True)


def surveiller_builds():
    vus = lire(VUS_BUILD, None)
    while True:
        try:
            projets = build_projets()["projets"]
            der = {x["id"]: (x.get("versions") or [{}])[0] for x in projets}
            if vus is None:                       # premier passage : on retient sans rien annoncer
                vus = {k: v.get("stamp") for k, v in der.items()}
                ecrire(VUS_BUILD, vus)
            for x in projets:
                v = der[x["id"]]
                if v.get("stamp") and vus.get(x["id"]) != v["stamp"]:
                    vus[x["id"]] = v["stamp"]
                    ecrire(VUS_BUILD, vus)
                    annoncer_version(x, v)
        except Exception as ex:
            print("notifs build :", ex, flush=True)
        time.sleep(30)


# ---------- SITE PUBLIC BILLYBUILD (15/11/2026) ----------
# <adresse du serveur>/billybuild/rejoindre/ (nginx -> /site/) : créer un compte -> profil (UDID) -> installer l'app BillyBuild.
# Inscription automatique ; Billy choisit ensuite les apps de chacun dans son app BillyBuild.
SITE_PUBLIC = f"{PUBLIC}/billybuild/rejoindre"
OTA_BUILD = "/srv/billybuild/i-3ca553629d7f2fd0/billybuild"
MAX_IPHONES = 100
APPS_VITRINE = ("billygold", "contactflow", "billycam", "billyzip", "billymine", "craftopia", "billychat", "billycode", "billybuild")   # icônes montrées sur le site                                   # limite Apple : 100 iPhone par an et par compte développeur
INSCRIPTIONS = {}                                   # ip -> [horodatages] (5 comptes par heure et par adresse)


def asc_entetes():
    import jwt
    env = {}
    for l in open(os.path.join(SECRETS, "asc.env")):
        if "=" in l:
            k, v = l.strip().split("=", 1); env[k] = v.strip().strip('"\'')
    tok = jwt.encode({"iss": env["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
                     open(os.path.join(SECRETS, "asc.p8")).read(), algorithm="ES256", headers={"kid": env["ASC_KEY_ID"]})
    return {"Authorization": "Bearer " + tok, "Content-Type": "application/json"}


_PLACES = {"t": 0, "n": None}


def places():
    """Nombre d'iPhone enregistrés chez Apple (cache 10 min)."""
    if time.time() - _PLACES["t"] > 600:
        try:
            d = json.load(urllib.request.urlopen(urllib.request.Request(
                "https://api.appstoreconnect.apple.com/v1/devices?limit=200&filter[platform]=IOS&filter[status]=ENABLED", headers=asc_entetes()), timeout=30))
            _PLACES.update(t=time.time(), n=len(d["data"]))
        except Exception as ex:
            print("places :", ex, flush=True)
    return {"utilisees": _PLACES["n"], "max": MAX_IPHONES}


def telegram(texte):
    try:
        env = dict(l.strip().split("=", 1) for l in open("/opt/minecraft/mcbedrock/backup.env") if "=" in l)
        tok, qui_ = env["BOT_TOKEN"].strip('"\''), env["ADMIN_ID"].strip('"\'')
        urllib.request.urlopen(f"https://api.telegram.org/bot{tok}/sendMessage",
                               data=urllib.parse.urlencode({"chat_id": qui_, "text": texte}).encode(), timeout=15)
    except Exception as ex:
        print("telegram :", ex, flush=True)


def ident_par_jeton(j):
    if not re.fullmatch(r"[0-9a-f]{32}", j or ""):
        return None
    return next((i for i, u in utilisateurs().items() if u.get("jeton_build") and hmac.compare_digest(u["jeton_build"], j)), None)


def jeton_build(ident):
    with VERROU:
        tout = lire(UTIL, {"utilisateurs": {}}); u = tout["utilisateurs"][ident]
        if not u.get("jeton_build"):
            u["jeton_build"] = os.urandom(16).hex(); ecrire(UTIL, tout, prive=True)
        return u["jeton_build"]


def site_inscription(d, ip):
    ident = str(d.get("identifiant", "")).strip().lower(); mdp = str(d.get("motDePasse", ""))
    if not re.fullmatch(r"[a-z0-9]{3,16}", ident):
        return 400, {"ok": False, "message": "Identifiant : 3 à 16 lettres ou chiffres, sans espace."}
    if len(mdp) < 6:
        return 400, {"ok": False, "message": "Mot de passe : 6 caractères minimum."}
    recents = [t for t in INSCRIPTIONS.get(ip, []) if time.time() - t < 3600]
    if len(recents) >= 5:
        return 429, {"ok": False, "message": "Trop de comptes créés depuis cette connexion. Réessaie dans une heure."}
    with VERROU:
        tout = lire(UTIL, {"utilisateurs": {}}); U = tout["utilisateurs"]
        if ident in U or ident in (PROPRIETAIRE, "modele", "admin"):
            return 409, {"ok": False, "message": "Cet identifiant est déjà pris."}
        U[ident] = {"hash": hacher(mdp), "cree": int(time.time()), "type": "build", "jeton_build": os.urandom(16).hex()}
        ecrire(UTIL, tout, prive=True)
        j = U[ident]["jeton_build"]
    INSCRIPTIONS[ip] = recents + [time.time()]
    threading.Thread(target=telegram, args=(f"📲 Nouveau compte BillyBuild : {ident}\nChoisis ses apps dans ton app BillyBuild.",), daemon=True).start()
    return 200, {"ok": True, "jeton": j}


def site_connexion(d, ip):
    ident, u = qui("Basic " + base64.b64encode(f"{d.get('identifiant', '')}:{d.get('motDePasse', '')}".encode()).decode(), ip)
    if not ident:
        return 401, {"ok": False, "message": "Identifiant ou mot de passe incorrect."}
    return 200, {"ok": True, "jeton": jeton_build(ident)}


def profil_build(j):
    url = f"{SITE_PUBLIC}/{j}/udid"
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
 <key>PayloadContent</key><dict>
  <key>URL</key><string>{url}</string>
  <key>DeviceAttributes</key><array><string>UDID</string><string>PRODUCT</string><string>DEVICE_NAME</string></array>
 </dict>
 <key>PayloadOrganization</key><string>BillyBuild</string>
 <key>PayloadDisplayName</key><string>BillyBuild — identifiant de l’iPhone</string>
 <key>PayloadDescription</key><string>Envoie seulement l’identifiant de cet iPhone pour pouvoir installer les apps BillyBuild. Rien d’autre n’est lu ni installé.</string>
 <key>PayloadIdentifier</key><string>{BUNDLE_BUILD}.udid</string>
 <key>PayloadUUID</key><string>9C2E7A41-5B3D-4F6A-8E1C-7D2B9A0F4E63</string>
 <key>PayloadType</key><string>Profile Service</string>
 <key>PayloadVersion</key><integer>1</integer>
</dict></plist>""".encode()


def enregistrer_iphone_build(udid, produit, nom, ident):
    I = lire(IPHONES, {})
    fiche = {**I.get(udid, {}), "udid": udid, "produit": produit, "nom": nom, "quand": int(time.time()), "ident": ident, "erreur": ""}
    I[udid] = fiche; ecrire(IPHONES, I, prive=True)
    try:
        h = asc_entetes()
        deja = json.load(urllib.request.urlopen(urllib.request.Request(
            "https://api.appstoreconnect.apple.com/v1/devices?limit=200&filter[udid]=" + urllib.parse.quote(udid), headers=h), timeout=30))["data"]
        if not deja:
            p = places()
            if p["utilisees"] is not None and p["utilisees"] >= MAX_IPHONES:
                raise RuntimeError("complet")
            nom_apple = re.sub(r"[^\w .'-]", "", f"{ident} {nom}")[:50] or ident
            corps = json.dumps({"data": {"type": "devices", "attributes": {"name": nom_apple, "udid": udid, "platform": "IOS"}}}).encode()
            urllib.request.urlopen(urllib.request.Request("https://api.appstoreconnect.apple.com/v1/devices", data=corps, headers=h, method="POST"), timeout=30)
            _PLACES["t"] = 0
        fiche["enregistre"] = True
        if not profil_contient("billybuild", [udid]):          # l'app BillyBuild doit être recompilée avec ce nouvel iPhone
            mandat(BUILD, "POST", "/lancer?id=billybuild", b"", {}); fiche["build_demande"] = int(time.time())
        telegram(f"📱 {ident} a enregistré son iPhone ({nom}). L'app BillyBuild se prépare pour lui.")
    except Exception as ex:
        fiche["erreur"] = "complet" if str(ex) == "complet" else (ex.read().decode()[:300] if hasattr(ex, "read") else str(ex))
        print("iPhone BillyBuild :", fiche["erreur"], flush=True)
    I = lire(IPHONES, {}); I[udid] = fiche; ecrire(IPHONES, I, prive=True)


def etat_site(ident):
    phones = [(u, f) for u, f in lire(IPHONES, {}).items() if f.get("ident") == ident]
    u, f = max(phones, key=lambda x: x[1].get("quand", 0)) if phones else (None, {})
    der = lire(os.path.join(OTA_BUILD, "derniere.json"), {})
    pret = bool(u) and bool(f.get("enregistre")) and profil_contient("billybuild", [u])
    return {"identifiant": ident, "iphone": bool(u), "nom_iphone": f.get("nom", ""), "enregistre": bool(f.get("enregistre")),
            "erreur": f.get("erreur", ""), "pret": pret, "places": places(),
            "installer": f"itms-services://?action=download-manifest&url={PUBLIC}/billybuild/i-3ca553629d7f2fd0/billybuild/{der.get('stamp', '')}/manifest.plist" if pret else ""}


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def _json(self, code, obj):
        b = json.dumps(obj, ensure_ascii=False).encode()
        self.send_response(code); self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Cache-Control", "no-store"); self.send_header("Content-Length", str(len(b))); self.end_headers()
        self.wfile.write(b)

    def _corps(self, maxi=5000):
        n = int(self.headers.get("Content-Length", "0") or 0)
        return self.rfile.read(n) if 0 < n <= maxi else b""

    def _ip(self):
        return self.headers.get("X-Real-IP") or self.client_address[0]

    def _iphone(self, p):
        """/iphone/<jeton>/..., sans mot de passe."""
        m = re.fullmatch(r"/iphone/([0-9a-f]{16,64})(/.*)?", p)
        if not m or not hmac.compare_digest(m.group(1), jeton()):
            return self._json(404, {})
        reste = (m.group(2) or "/").rstrip("/")
        if self.command == "GET" and reste == "":
            b = open(os.path.join(ICI, "iphone.html"), "rb").read()
            self.send_response(200); self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Cache-Control", "no-store"); self.send_header("Content-Length", str(len(b))); self.end_headers()
            return self.wfile.write(b)
        if self.command == "GET" and reste == "/udid.mobileconfig":
            b = profil_udid()
            self.send_response(200); self.send_header("Content-Type", "application/x-apple-aspen-config")
            self.send_header("Content-Length", str(len(b))); self.end_headers()
            return self.wfile.write(b)
        if self.command == "GET" and reste == "/etat":
            q = dict(urllib.parse.parse_qsl(urllib.parse.urlsplit(self.path).query))
            return self._json(200, etat_iphone(q.get("u")))
        if self.command == "POST" and reste == "/udid":
            brut = self._corps(20000).decode("latin-1")
            val = lambda k: (re.search(rf"<key>{k}</key>\s*<string>([^<]{{1,80}})</string>", brut) or [None, ""])[1]
            udid = val("UDID")
            ok = bool(re.fullmatch(r"[0-9A-Fa-f-]{24,40}", udid or ""))
            if ok:
                threading.Thread(target=enregistrer_iphone, args=(udid, val("PRODUCT"), val("DEVICE_NAME")), daemon=True).start()
            self.send_response(301)
            self.send_header("Location", f"{PUBLIC}/billygold-app/iphone/{jeton()}/" + (f"?u={urllib.parse.quote(udid)}" if ok else ""))
            return self.end_headers()
        return self._json(404, {})

    def _site(self, p):
        """/site/... : le site public BillyBuild."""
        reste = p[len("/site"):].rstrip("/")
        if self.command == "GET" and reste in ("", "/index.html") or re.fullmatch(r"/[0-9a-f]{32}", reste) and self.command == "GET":
            b = open(os.path.join(ICI, "site_billybuild.html"), "rb").read()
            self.send_response(200); self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Cache-Control", "no-store"); self.send_header("Content-Length", str(len(b))); self.end_headers()
            return self.wfile.write(b)
        m_app = re.fullmatch(r"/app/([a-z]{3,20})\.png", reste)
        if self.command == "GET" and m_app and m_app.group(1) in APPS_VITRINE:
            b = open(f"/srv/billybuild/i-3ca553629d7f2fd0/{m_app.group(1)}/icon512.png", "rb").read()
            self.send_response(200); self.send_header("Content-Type", "image/png"); self.send_header("Cache-Control", "public, max-age=3600")
            self.send_header("Content-Length", str(len(b))); self.end_headers()
            return self.wfile.write(b)
        if self.command == "GET" and reste == "/icone.png":
            b = open(os.path.join(OTA_BUILD, "icon512.png"), "rb").read()
            self.send_response(200); self.send_header("Content-Type", "image/png"); self.send_header("Content-Length", str(len(b))); self.end_headers()
            return self.wfile.write(b)
        if self.command == "POST" and reste in ("/inscription", "/connexion"):
            try:
                d = json.loads(self._corps() or b"{}")
            except ValueError:
                d = {}
            code, r = site_inscription(d, self._ip()) if reste == "/inscription" else site_connexion(d, self._ip())
            return self._json(code, r)
        m = re.fullmatch(r"/([0-9a-f]{32})(/[a-z.]+)", reste)
        ident = ident_par_jeton(m.group(1)) if m else None
        if not ident:
            return self._json(404, {})
        j, action = m.group(1), m.group(2)
        if self.command == "GET" and action == "/profil.mobileconfig":
            b = profil_build(j)
            self.send_response(200); self.send_header("Content-Type", "application/x-apple-aspen-config")
            self.send_header("Content-Length", str(len(b))); self.end_headers()
            return self.wfile.write(b)
        if self.command == "GET" and action == "/etat":
            return self._json(200, etat_site(ident))
        if self.command == "POST" and action == "/udid":
            brut = self._corps(20000).decode("latin-1")
            val = lambda k: (re.search(rf"<key>{k}</key>\s*<string>([^<]{{1,80}})</string>", brut) or [None, ""])[1]
            udid = val("UDID")
            if re.fullmatch(r"[0-9A-Fa-f-]{24,40}", udid or ""):
                threading.Thread(target=enregistrer_iphone_build, args=(udid, val("PRODUCT"), val("DEVICE_NAME"), ident), daemon=True).start()
            self.send_response(301); self.send_header("Location", f"{SITE_PUBLIC}/{j}/"); return self.end_headers()
        return self._json(404, {})

    def _servir(self):
        u = urllib.parse.urlsplit(self.path); p = u.path
        if p.startswith("/site"):
            return self._site(p)
        if p.startswith("/iphone/"):
            return self._iphone(p)
        if self.command == "GET" and p.rstrip("/") == "/widget/etat":   # widget de l'iPhone : jeton de lecture, sans mot de passe
            ident_w = live.ident_du_jeton((urllib.parse.parse_qs(u.query).get("jeton") or [""])[0])
            fiche_w = utilisateurs().get(ident_w) if ident_w else None
            if not fiche_w or not actif(fiche_w):
                return self._json(403, {})
            return self._json(200, live.resume_widget(comptes_de(fiche_w), _etat_compte))
        if self.command == "POST" and p.rstrip("/") == "/creer":
            try:
                d = json.loads(self._corps() or b"{}")
            except ValueError:
                d = {}
            code, r = creer(d)
            return self._json(code, r)
        if self.command == "POST" and p == "/cinema/echanger":
            return echanger_iphone_cinema(self)
        if self.command == "GET" and p == "/cinema/verifier":
            profil = verifier_cinema(self.headers.get("Authorization", ""))
            return self._json(200, {"profil": profil}) if profil else self._json(403, {})
        ident, fiche = qui(self.headers.get("Authorization"), self._ip())
        if not ident:
            self.send_response(401); self.send_header("WWW-Authenticate", 'Basic realm="BillyGold"'); self.send_header("Content-Length", "0"); self.end_headers()
            return
        cs = comptes_de(fiche)
        if p.startswith("/aide/") or p.rstrip("/") == "/avertissement/accepter":   # marche même pour un compte bloqué
            route = p.rstrip("/")
            d = {}
            if self.command == "POST":
                try:
                    d = json.loads(self._corps() or b"{}")
                except ValueError:
                    d = {}
            if fiche.get("bloque"):
                return self._json(403, {"ok": False, "message": "Compte bloqué."})
            if self.command == "GET" and route == "/aide/arrivee":
                return self._json(200, AIDE.arrivee(ident, fiche, actif(fiche), cs, _etat_compte))
            if self.command == "GET" and route == "/aide/messages":
                return self._json(200, AIDE.mes_messages(ident))
            if self.command == "POST":
                if route == "/aide/messages":
                    code, r = AIDE.ecrire_message(ident, fiche, actif(fiche), cs, _etat_compte, d)
                elif route == "/aide/lu":
                    code, r = AIDE.marquer_lu(ident, admin=ident == PROPRIETAIRE and bool(d.get("admin")))
                elif route == "/aide/jeton":
                    code, r = AIDE.enregistrer_jeton(ident, d)
                elif route == "/aide/mt5":
                    code, r = corriger_mt5(fiche, d)
                elif route == "/avertissement/accepter":
                    code, r = accepter_avertissement(ident, self._ip())
                else:
                    code, r = 404, {}
                return self._json(code, r)
            return self._json(404, {})
        if p.startswith("/admin/"):
            if ident != PROPRIETAIRE:
                return self._json(404, {})
            if self.command == "GET" and p.rstrip("/") == "/admin/tableau":
                return self._json(200, tableau_admin())
            if self.command == "GET" and p.rstrip("/") == "/admin/support":
                return self._json(200, AIDE.tous_les_messages())
            if self.command == "POST" and p.rstrip("/") in ("/admin/support/repondre", "/admin/support/statut"):
                try:
                    d = json.loads(self._corps() or b"{}")
                except ValueError:
                    d = {}
                code, r = AIDE.repondre(d) if p.rstrip("/").endswith("repondre") else AIDE.changer_statut(d)
                return self._json(code, r)
            if self.command == "GET" and p.rstrip("/") == "/admin/journal":
                code, r = journal_admin((urllib.parse.parse_qs(u.query).get("compte") or [""])[0])
                return self._json(code, r)
            if self.command == "POST" and p.rstrip("/") in ("/admin/commande", "/admin/reglage", "/admin/securiser-tous"):
                try:
                    d = json.loads(self._corps() or b"{}")
                except ValueError:
                    d = {}
                route = p.rstrip("/")
                code, r = (commande_admin(d) if route == "/admin/commande" else reglage_admin(d) if route == "/admin/reglage" else securiser_tous())
                return self._json(code, r)
            if self.command == "POST" and p.rstrip("/") == "/admin/action":
                try:
                    d = json.loads(self._corps() or b"{}")
                except ValueError:
                    d = {}
                code, r = action_admin(d)
                return self._json(code, r)
            return self._json(404, {})
        if p.startswith("/build/") and not fiche.get("bloque"):
            try:
                return route_build(self, ident, p.rstrip("/"))
            except OSError:
                return self._json(503, {"erreur": "BillyBuild ne répond pas."})
        if p.rstrip("/") != "/moi" and not actif(fiche):
            return self._json(403, {"erreur": "bloque", "message": "Ce compte a été bloqué par l’administrateur."})
        if p.rstrip("/") == "/moi":
            return self._json(200, {"identifiant": ident, "proprietaire": ident == PROPRIETAIRE, "admin": admin(ident), "btc": any(c["marche"] == "btc" for c in cs),
                                    "reel_autorise": bool((fiche.get("reel") or {}).get("autorise")),
                                    "avertissement_ok": AIDE.avertissement_ok(fiche),
                                    "aide_non_lus": AIDE.mes_messages(ident)["non_lus"],
                                    "admin_messages": AIDE.non_lus_admin() if ident == PROPRIETAIRE else 0,
                                    "abonnement": {"actif": True, "libre": True},
                                    "comptes": [{"id": c["id"], "nom": c["nom"], "marche": c["marche"], "retirable": bool(c.get("robot")) and len(cs) > 1} for c in cs]})
        if self.command == "GET" and p.rstrip("/") == "/widget/jeton":
            return self._json(200, {"jeton": live.jeton_widget(ident)})
        if self.command == "POST" and p.rstrip("/") == "/live/jetons":
            try:
                d = json.loads(self._corps() or b"{}")
            except ValueError:
                d = {}
            code, r = live.enregistrer_jetons(ident, d)
            return self._json(code, r)
        if self.command == "POST" and p.rstrip("/") in ("/comptes/ajouter", "/comptes/retirer"):
            try:
                d = json.loads(self._corps() or b"{}")
            except ValueError:
                d = {}
            code, r = ajouter_compte(ident, d) if p.rstrip("/") == "/comptes/ajouter" else retirer_compte(ident, str(d.get("id", "")))
            return self._json(code, r)
        if p.startswith("/build/"):
            try:
                return route_build(self, ident, p.rstrip("/"))
            except OSError:
                return self._json(503, {"erreur": "BillyBuild ne répond pas."})
        if not p.startswith("/api/"):
            return self._json(404, {})
        if not cs:   # 21/11 : compte créé sur le site BillyBuild (ex. Tom) : pas encore de compte MT5 -> réponse claire au lieu d'un plantage
            return self._json(409, {"erreur": "sans_mt5", "message": "Pas encore de compte MT5 : ajoute ton compte démo dans Profil → Mon compte."})
        # quel compte ? (?compte=<id>, sinon le premier) -> son serveur + son marché
        q = urllib.parse.parse_qs(u.query)
        c = next((x for x in cs if x["id"] == (q.get("compte") or [""])[0]), None) \
            or next((x for x in cs if x["marche"] == (q.get("marche") or [""])[0]), cs[0])   # anciennes versions de l'app : ?marche= seulement
        if p.rstrip("/") == "/api/compte-mt5" and not c.get("robot"):
            return self._json(404, {})
        q["marche"] = [c["marche"]]; q.pop("compte", None)
        chemin = p + "?" + urllib.parse.urlencode(q, doseq=True)
        corps = self._corps() if self.command == "POST" else None
        try:
            st, h, b = mandat(c["port"], self.command, chemin, corps, dict(self.headers))
        except OSError:
            return self._json(503, {"erreur": "Ton robot redémarre, réessaie dans une minute."})
        self.send_response(st)
        for k, v in h.items():
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(b))); self.end_headers()
        self.wfile.write(b)

    do_GET = _servir
    do_POST = _servir


if __name__ == "__main__":
    threading.Thread(target=veilleur, daemon=True).start()
    threading.Thread(target=surveiller_builds, daemon=True).start()   # 18/11 : notifications de mises à jour BillyBuild
    threading.Thread(target=live.boucle, args=(lambda: utilisateurs(), comptes_de, _etat_compte), daemon=True).start()   # 16/11 : activité en direct
    threading.Thread(target=DEPOTS.surveiller, daemon=True,   # 20/11 : agent dépanneur des projets déposés
                     args=(lambda: json.loads(mandat(BUILD, "GET", "/etat", None, {})[2]), None)).start()
    ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
