"""BillyGold — AIDE AUX NOUVEAUX UTILISATEURS.
1) Guide d'arrivée : où en est le compte (créé, avertissement accepté, MT5 branché) + la VRAIE raison
   d'un échec de connexion MT5 (lue dans le journal du robot), en mots simples.
2) « J'ai un problème » : messages entre un utilisateur et l'administrateur, DANS l'app.
   Chaque nouveau message emporte une photo de l'état de son robot, pour aider sans fouiller.
   Notification iPhone par l'app BillyGold elle-même (APNs, jetons « alerte » envoyés par l'app).
3) Avertissement sur les risques : accepté (date + version) avant de brancher un compte.
Utilisé par passerelle.py (import support as AIDE)."""
import json, os, re, secrets, subprocess, threading, time

import live

ICI = os.path.dirname(os.path.abspath(__file__))
FICHIER = os.path.join(ICI, "support.json")     # {"tickets": [...], "jetons": {ident: [hex…]}}
VERROU = threading.Lock()
PROPRIETAIRE = os.environ.get("BG_PROPRIETAIRE", "admin")

VERSION_AVERTISSEMENT = 1
MAX_TEXTE = 2000


def _lire():
    try:
        return json.load(open(FICHIER, encoding="utf-8"))
    except (OSError, ValueError):
        return {"tickets": [], "jetons": {}}


def _ecrire(d):
    tmp = FICHIER + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)
    os.chmod(tmp, 0o600); os.replace(tmp, FICHIER)


# ---------- 1) pourquoi MT5 ne se connecte pas ----------
def _journal_robot(rid, n=4000):
    try:
        b = open(os.path.join(ICI, "comptes", rid, "robot.log"), "rb").read()[-n:]
    except OSError:
        return ""
    try:
        return b.decode("utf-8")
    except UnicodeDecodeError:
        return b.decode("cp1252", errors="replace")   # le Python Windows du robot écrit en cp1252


def erreur_mt5(rid):
    """Dernière erreur de connexion du robot <rid> depuis son dernier démarrage -> {cause, titre, conseil, brut} ou None."""
    log = _journal_robot(rid).split("robot du compte")[-1]
    if re.search(r"pas un compte d.mo", log):
        return {"cause": "reel", "titre": "Ce compte est un compte RÉEL",
                "conseil": "Le robot n’accepte que les comptes démo (argent fictif). Crée un compte démo dans l’app MetaTrader 5 et mets-le ici.", "brut": ""}
    m = None
    for m in re.finditer(r"connexion MT5 impossible \((-?\d+), '([^']*)'\)", log):
        pass
    if not m:
        return None
    code, msg = int(m.group(1)), m.group(2)
    brut = f"{code} {msg}"
    if code == -6 or "authoriz" in msg.lower():
        return {"cause": "identifiants", "titre": "MetaTrader refuse ton numéro ou ton mot de passe",
                "conseil": "Vérifie les 3 cases : le numéro (Login), le mot de passe PRINCIPAL (pas celui « investisseur ») et le serveur, "
                           "écrit exactement comme dans l’app MT5 (ex. MetaQuotes-Demo). Un compte démo MetaQuotes expire s’il n’est pas utilisé pendant 30 jours.",
                "brut": brut}
    if code in (-10003, -10004, -10005) or "ipc" in msg.lower():
        return {"cause": "robot", "titre": "Le robot n’arrive pas à démarrer MetaTrader",
                "conseil": "Ce n’est pas ta faute : le problème vient du serveur. Il réessaie tout seul. Si ça dure plus de 15 minutes, écris avec « J’ai un problème ».",
                "brut": brut}
    return {"cause": "autre", "titre": "Connexion à MetaTrader impossible",
            "conseil": "Vérifie le numéro, le mot de passe principal et le nom du serveur. Si tout est juste, écris avec « J’ai un problème ».",
            "brut": brut}


def arrivee(ident, u, ouvert, comptes, etat_compte):
    """Étapes du guide d'arrivée pour l'app."""
    av = (u.get("avertissement") or {}).get("version", 0) >= VERSION_AVERTISSEMENT or bool(u.get("gratuit"))
    robots = []
    for c in comptes:
        if not c.get("robot"):
            continue
        attente = os.path.exists(os.path.join(ICI, "comptes", c["id"], "mt5_attente.json"))
        e = {} if attente else etat_compte(c)
        err = None if attente or e.get("connecte") else erreur_mt5(c["id"])
        if attente:
            etat = "mt5_en_attente"
        elif e.get("connecte"):
            etat = "connecte"
        elif err:
            etat = "erreur"
        else:
            etat = "connexion"     # le robot démarre (1 à 3 min)
        login = ""
        try:
            login = str(json.load(open(os.path.join(ICI, "comptes", c["id"], "mt5_attente.json" if attente else "mt5_compte.json"))).get("login", ""))
        except (OSError, ValueError):
            pass
        robots.append({"id": c["id"], "nom": c["nom"], "etat": etat, "erreur": err, "login": login,
                       "trades": e.get("trades", 0), "positions": e.get("positions", 0)})
    return {"avertissement": av, "acces": ouvert, "comptes": robots,
            "fini": av and ouvert and bool(robots) and all(r["etat"] == "connecte" for r in robots)}


# ---------- 3) avertissement ----------
def accepter_avertissement(fiche, ip):
    fiche["avertissement"] = {"version": VERSION_AVERTISSEMENT, "t": int(time.time()), "ip": ip}


def avertissement_ok(fiche):
    return (fiche.get("avertissement") or {}).get("version", 0) >= VERSION_AVERTISSEMENT


# ---------- 2) messages ----------
def _photo(ident, u, ouvert, comptes, etat_compte, appli):
    """Ce que l'administrateur voit avec le message : accès, chaque robot, fin du journal."""
    robots = []
    for c in comptes:
        e = etat_compte(c)
        r = {k: e.get(k) for k in ("nom", "joignable", "connecte", "login", "serveur", "equity", "devise", "positions", "trades",
                                   "actif", "dernier_trade", "maj", "reel")}
        r["id"] = c["id"]
        if c.get("robot"):
            r["mt5_en_attente"] = os.path.exists(os.path.join(ICI, "comptes", c["id"], "mt5_attente.json"))
            r["erreur"] = None if e.get("connecte") else erreur_mt5(c["id"])
            r["journal"] = [l for l in _journal_robot(c["id"], 2500).splitlines() if l.strip()][-12:]
        robots.append(r)
    return {"t": int(time.time()), "acces": {"ouvert": ouvert},
            "avertissement": avertissement_ok(u), "robots": robots, "appli": appli}


def _nettoyer(texte):
    return str(texte or "").strip()[:MAX_TEXTE]


def ecrire_message(ident, u, ouvert, comptes, etat_compte, d):
    """Utilisateur -> administrateur. d = {texte, ticket?, appli?}. Nouveau ticket si pas de ticket ouvert donné."""
    texte = _nettoyer(d.get("texte"))
    if len(texte) < 3:
        return 400, {"ok": False, "message": "Écris ton problème en quelques mots."}
    photo = _photo(ident, u, ouvert, comptes, etat_compte, str(d.get("appli", ""))[:40])
    with VERROU:
        s = _lire()
        mes = [t for t in s["tickets"] if t["ident"] == ident]
        if sum(1 for t in mes for m in t["messages"] if m["de"] == ident and m["t"] > time.time() - 3600) >= 20:
            return 429, {"ok": False, "message": "Trop de messages d’un coup. Attends un peu la réponse."}
        t = next((x for x in mes if x["id"] == str(d.get("ticket", ""))), None)
        if t is None:
            t = {"id": secrets.token_hex(5), "ident": ident, "cree": int(time.time()), "resolu": False, "messages": []}
            s["tickets"].append(t)
        t["resolu"] = False
        t["messages"].append({"de": ident, "t": int(time.time()), "texte": texte})
        t["photo"] = photo          # toujours la plus récente
        t["lu_admin"] = False; t["lu_user"] = True; t["maj"] = int(time.time())
        _ecrire(s)
        tid = t["id"]
    threading.Thread(target=notifier, args=(PROPRIETAIRE, f"BillyGold · message de {ident}", texte[:180], {"aide": tid}), daemon=True).start()
    return 200, {"ok": True, "message": "Envoyé. Tu verras la réponse ici.", "ticket": tid}


def repondre(d):
    """Administrateur -> utilisateur. d = {ticket, texte}."""
    texte = _nettoyer(d.get("texte"))
    if not texte:
        return 400, {"ok": False, "message": "Réponse vide."}
    with VERROU:
        s = _lire()
        t = next((x for x in s["tickets"] if x["id"] == str(d.get("ticket", ""))), None)
        if not t:
            return 404, {"ok": False, "message": "Message introuvable."}
        t["messages"].append({"de": PROPRIETAIRE, "t": int(time.time()), "texte": texte})
        t["lu_admin"] = True; t["lu_user"] = False; t["maj"] = int(time.time())
        _ecrire(s)
        ident = t["ident"]
    threading.Thread(target=notifier, args=(ident, "BillyGold · on t’a répondu", texte[:180], {"aide": t["id"]}), daemon=True).start()
    return 200, {"ok": True}


def changer_statut(d):
    with VERROU:
        s = _lire()
        t = next((x for x in s["tickets"] if x["id"] == str(d.get("ticket", ""))), None)
        if not t:
            return 404, {"ok": False}
        t["resolu"] = bool(d.get("resolu")); t["lu_admin"] = True
        _ecrire(s)
    return 200, {"ok": True}


def marquer_lu(ident, admin=False):
    with VERROU:
        s = _lire(); change = False
        for t in s["tickets"]:
            if admin and not t.get("lu_admin"):
                t["lu_admin"] = True; change = True
            elif not admin and t["ident"] == ident and not t.get("lu_user"):
                t["lu_user"] = True; change = True
        if change:
            _ecrire(s)
    return 200, {"ok": True}


def mes_messages(ident):
    l = sorted([{k: t.get(k) for k in ("id", "cree", "maj", "resolu", "messages", "lu_user")} for t in _lire()["tickets"] if t["ident"] == ident],
               key=lambda t: -(t.get("maj") or 0))
    return {"tickets": l, "non_lus": sum(1 for t in l if not t.get("lu_user"))}


def tous_les_messages():
    l = sorted(_lire()["tickets"], key=lambda t: (t.get("resolu", False), -(t.get("maj") or 0)))
    return {"tickets": l, "non_lus": sum(1 for t in l if not t.get("lu_admin")), "ouverts": sum(1 for t in l if not t.get("resolu"))}


def non_lus_admin():
    return sum(1 for t in _lire()["tickets"] if not t.get("lu_admin"))


# ---------- notifications iPhone (app BillyGold) ----------
def enregistrer_jeton(ident, d):
    j = str((d or {}).get("jeton", "")).lower()
    if not re.fullmatch(r"[0-9a-f]{64,200}", j):
        return 400, {"ok": False}
    with VERROU:
        s = _lire(); J = s.setdefault("jetons", {})
        for k in list(J):                 # un iPhone n'appartient qu'à un compte
            J[k] = [x for x in J[k] if x != j]
        J[ident] = (J.get(ident, []) + [j])[-5:]
        s["jetons"] = {k: v for k, v in J.items() if v}
        _ecrire(s)
    return 200, {"ok": True}


def _pousser(jeton, titre, texte, extra):
    c = live._conf()
    hote = "api.push.apple.com" if c.get("ENV") == "production" else "api.sandbox.push.apple.com"
    charge = {"aps": {"alert": {"title": titre, "body": texte}, "sound": "default"}, **extra}
    cmd = ["curl", "-s", "--http2", "-o", "-", "-w", "\n%{http_code}", "--max-time", "15",
           "-H", f"authorization: bearer {live._jeton_apple()}", "-H", "apns-push-type: alert",
           "-H", f"apns-topic: {live.BUNDLE}", "-H", "apns-priority: 10",
           "-d", json.dumps(charge), f"https://{hote}/3/device/{jeton}"]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=20).stdout.strip().splitlines()
        return (int(out[-1]) if out else 0), (out[0] if len(out) > 1 else "")
    except Exception as ex:
        return 0, str(ex)


def notifier(ident, titre, texte, extra=None):
    if not live.pret():
        return
    for j in list(_lire().get("jetons", {}).get(ident, [])):
        code, raison = _pousser(j, titre, texte, extra or {})
        print("aide notif", ident, j[:8], code, raison[:100], flush=True)
        if code == 410 or "BadDeviceToken" in raison or "Unregistered" in raison:
            with VERROU:
                s = _lire(); s.setdefault("jetons", {})[ident] = [x for x in s["jetons"].get(ident, []) if x != j]
                _ecrire(s)
