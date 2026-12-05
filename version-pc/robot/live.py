"""BillyGold — widget de l'écran verrouillé + « activité en direct » des trades (16/11/2026).

Widget : l'app demande un jeton de LECTURE (GET /widget/jeton, identifié) ; le widget lit /widget/etat?jeton=… (sans mot de passe).
Activité en direct (comme Uber Eats) : l'app envoie ses jetons ActivityKit (POST /live/jetons) ;
une boucle surveille les positions de chaque compte et pousse à Apple (APNs) :
  - nouvelle position -> « start » (push-to-start, iOS 17.2+) : la bannière apparaît même app fermée ;
  - gain qui bouge -> « update » (au plus toutes les 20 s, ou si +/- 1 €) ;
  - position fermée -> « end » avec le résultat final, la bannière reste 15 min.
Clé Apple : <secrets>/apns.p8 + <secrets>/apns.env (KEY_ID, TEAM_ID, ENV=sandbox|production).
"""
import base64, hashlib, hmac, json, os, secrets, subprocess, threading, time

ICI = os.path.dirname(os.path.abspath(__file__))
STORE = os.path.join(ICI, "live.json")
SECRETS = os.environ.get("BG_SECRETS", os.path.expanduser("~/.billygold"))
SECRET_F = os.path.join(SECRETS, "widget_secret")
APNS_ENV = os.path.join(SECRETS, "apns.env")
APNS_P8 = os.path.join(SECRETS, "apns.p8")
BUNDLE = os.environ.get("BG_BUNDLE_GOLD", "com.exemple.billygold")   # identifiant de TON ipa (xtool ajoute un préfixe XTL-…)
MAX_ACTIVITES = 4
VERROU = threading.Lock()


def _journal(*a):
    print("live :", *a, flush=True)


# ---------- jeton de lecture du widget ----------
def _secret():
    if not os.path.exists(SECRET_F):
        open(SECRET_F, "w").write(secrets.token_hex(32)); os.chmod(SECRET_F, 0o600)
    return open(SECRET_F).read().strip()


def jeton_widget(ident):
    sig = hmac.new(_secret().encode(), ident.encode(), hashlib.sha256).hexdigest()[:24]
    return f"{ident}.{sig}"


def ident_du_jeton(j):
    ident, _, sig = (j or "").rpartition(".")
    if ident and hmac.compare_digest(jeton_widget(ident), j):
        return ident
    return None


def resume_widget(comptes, etat_compte):
    """Ce que le widget affiche : par compte, solde, gain du jour, positions ; plus les totaux."""
    l, tot_eq, tot_jour = [], 0.0, 0.0
    for c in comptes:
        e = etat_compte(c)
        if not e.get("joignable"):
            continue
        pos = [{"nom": p.get("nom") or p.get("symbole"), "sens": p.get("sens"), "profit": round(p.get("profit") or 0, 2)}
               for p in (e.get("detail_positions") or [])]
        l.append({"id": c["id"], "nom": c["nom"], "equity": round(e.get("equity") or 0, 2), "depart": e.get("depart") or 0,
                  "jour": e.get("jour") or 0, "devise": e.get("devise") or "EUR", "connecte": e.get("connecte"), "positions": pos})
        tot_eq += e.get("equity") or 0; tot_jour += e.get("jour") or 0
    return {"t": int(time.time()), "comptes": l, "total": round(tot_eq, 2), "jour": round(tot_jour, 2)}


# ---------- jetons ActivityKit ----------
def _lire():
    try:
        return json.load(open(STORE))
    except Exception:
        return {}


def _ecrire(d):
    tmp = STORE + ".tmp"
    json.dump(d, open(tmp, "w")); os.chmod(tmp, 0o600); os.replace(tmp, STORE)


def enregistrer_jetons(ident, d):
    """{"start": "<hex>"} et/ou {"activite": {"ticket": 123, "compte": "or", "jeton": "<hex>"}}"""
    hexa = lambda s: isinstance(s, str) and 16 <= len(s) <= 400 and all(ch in "0123456789abcdefABCDEF" for ch in s)
    with VERROU:
        st = _lire(); u = st.setdefault(ident, {})
        if hexa(d.get("start")):
            u["start"] = {"jeton": d["start"], "t": time.time()}
        if isinstance(d.get("actif"), bool):     # interrupteur « Trades en direct » de l'app
            u["coupe"] = not d["actif"]
            if u["coupe"]:
                u["activites"] = {}
        if str(d.get("demarre", "")).isdigit():   # l'app a démarré la bannière elle-même : pas de push-to-start en double
            u.setdefault("demarrees", {})[str(d["demarre"])] = time.time()
        a = d.get("activite") or {}
        if hexa(a.get("jeton")) and str(a.get("ticket", "")).isdigit() and not u.get("coupe"):
            u.setdefault("activites", {})[str(a["ticket"])] = {"jeton": a["jeton"], "compte": str(a.get("compte", ""))[:40], "t": time.time()}
        _ecrire(st)
    return 200, {"ok": True}


# ---------- envoi à Apple (APNs, HTTP/2 via curl) ----------
_jwt = {"t": 0, "v": ""}


def _conf():
    c = {}
    try:
        for l in open(APNS_ENV):
            if "=" in l and not l.strip().startswith("#"):
                k, v = l.strip().split("=", 1); c[k] = v
    except OSError:
        pass
    return c


def pret():
    c = _conf()
    return bool(c.get("KEY_ID") and c.get("TEAM_ID") and os.path.exists(APNS_P8))


def _jeton_apple():
    if time.time() - _jwt["t"] < 40 * 60:
        return _jwt["v"]
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature
    c = _conf()
    b64 = lambda b: base64.urlsafe_b64encode(b).rstrip(b"=").decode()
    tete = b64(json.dumps({"alg": "ES256", "kid": c["KEY_ID"]}).encode())
    corps = b64(json.dumps({"iss": c["TEAM_ID"], "iat": int(time.time())}).encode())
    cle = serialization.load_pem_private_key(open(APNS_P8, "rb").read(), None)
    r, s = decode_dss_signature(cle.sign(f"{tete}.{corps}".encode(), ec.ECDSA(hashes.SHA256())))
    sig = b64(r.to_bytes(32, "big") + s.to_bytes(32, "big"))
    _jwt.update(t=time.time(), v=f"{tete}.{corps}.{sig}")
    return _jwt["v"]


def pousser(jeton, charge, priorite=10):
    """Envoie une poussée « liveactivity ». Renvoie (code HTTP, raison)."""
    c = _conf()
    hote = "api.push.apple.com" if c.get("ENV") == "production" else "api.sandbox.push.apple.com"
    cmd = ["curl", "-s", "--http2", "-o", "-", "-w", "\n%{http_code}", "--max-time", "15",
           "-H", f"authorization: bearer {_jeton_apple()}", "-H", "apns-push-type: liveactivity",
           "-H", f"apns-topic: {BUNDLE}.push-type.liveactivity", "-H", f"apns-priority: {priorite}",
           "-H", f"apns-expiration: {int(time.time()) + 3600}",
           "-d", json.dumps(charge), f"https://{hote}/3/device/{jeton}"]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=20).stdout.strip().splitlines()
        code = int(out[-1]) if out else 0
        return code, (out[0] if len(out) > 1 else "")
    except Exception as ex:
        return 0, str(ex)


def _etat_contenu(p, ferme=False, profit=None, e=None, courbe=None):
    """v2 (16/11 soir) : + durée, tactique, montants au stop / à l'objectif, gain du jour du compte, mini-courbe du trade."""
    e = e or {}
    d = {"profit": round(profit if profit is not None else (p.get("profit") or 0), 2), "prix": p.get("prix") or 0,
         "sl": p.get("sl") or 0, "tp": p.get("tp") or 0, "protege": bool(p.get("protege")), "ferme": ferme, "t": int(time.time()),
         "ouvert": float(p.get("ouvert") or 0), "tactique": str(p.get("tactique") or ("Manuel" if p.get("manuel") else ""))[:24],
         "manuel": bool(p.get("manuel")), "courbe": [round(x, 2) for x in (courbe or [])][-30:],
         "devise": str(e.get("devise") or "EUR")}
    for k_src, k in (("au_stop", "auStop"), ("a_objectif", "aObjectif")):
        if p.get(k_src) is not None:
            d[k] = round(float(p.get(k_src)), 2)
    if e.get("jour") is not None:
        d["jourCompte"] = round(float(e.get("jour")), 2)
    if e.get("equity"):
        d["equity"] = round(float(e.get("equity")), 2)
    return d


def _attributs(c, p):
    return {"ticket": int(p.get("ticket") or 0), "compte": c["id"], "nomCompte": c["nom"], "symbole": p.get("symbole") or "",
            "nom": p.get("nom") or p.get("symbole") or "", "sens": int(p.get("sens") or 1), "entree": p.get("entree") or 0,
            "taille": p.get("taille") or 0}


# mémoire de la boucle : dernier envoi par ticket, positions vues
_dernier = {}     # ticket -> {"profit", "t", "pos", "compte"}


def tour(utilisateurs, comptes_de, etat_compte):
    if not pret():
        return
    st = _lire(); change = False
    for ident, u in list(st.items()):
        fiche = utilisateurs.get(ident)
        if not fiche or u.get("coupe") or not (u.get("start") or u.get("activites")):
            continue
        ouvertes = {}
        for c in comptes_de(fiche):
            e = etat_compte(c)
            if not e.get("joignable"):
                continue
            for p in e.get("detail_positions") or []:
                ouvertes[str(p.get("ticket"))] = (c, p, e)
        acts = u.setdefault("activites", {})
        demarrees = u.setdefault("demarrees", {})
        # 1) nouvelles positions : on démarre la bannière (push-to-start), une seule fois par ticket
        for tk, (c, p, e) in ouvertes.items():
            if tk in acts or tk in demarrees or not u.get("start") or len(acts) + len(demarrees) >= MAX_ACTIVITES * 2:
                continue
            sens = "Achat" if p.get("sens") == 1 else "Vente"
            charge = {"aps": {"timestamp": int(time.time()), "event": "start", "content-state": _etat_contenu(p, e=e, courbe=[0, p.get("profit") or 0]),
                              "attributes-type": "TradeAttributs", "attributes": _attributs(c, p),
                              "alert": {"title": f"BillyGold · {sens} {p.get('nom') or p.get('symbole')}",
                                        "body": f"Nouveau trade sur {c['nom']} — suis-le en direct"}}}
            code, raison = pousser(u["start"]["jeton"], charge, 10)
            _journal(ident, "start", tk, code, raison[:120])
            demarrees[tk] = time.time(); change = True
            if code == 410 or "BadDeviceToken" in raison:
                u.pop("start", None)
        # 2) mises à jour et fins
        for tk, a in list(acts.items()):
            if tk in ouvertes:
                c, p, e = ouvertes[tk]
                prec = _dernier.get(tk)
                prof = p.get("profit") or 0
                courbe = ((prec or {}).get("courbe") or [0]) + [prof]
                if prec and abs(prof - prec["profit"]) < 1 and time.time() - prec["t"] < 60:
                    continue
                if prec and time.time() - prec["t"] < 20:
                    continue
                code, raison = pousser(a["jeton"], {"aps": {"timestamp": int(time.time()), "event": "update",
                                                           "content-state": _etat_contenu(p, e=e, courbe=courbe)}}, 5)
                _dernier[tk] = {"profit": prof, "t": time.time(), "pos": p, "e": e, "courbe": courbe[-30:]}
                if code not in (200,):
                    _journal(ident, "update", tk, code, raison[:120])
                if code == 410 or "BadDeviceToken" in raison or "ExpiredToken" in raison:
                    acts.pop(tk, None); change = True
            else:
                prec = _dernier.get(tk, {})
                p = prec.get("pos") or {}
                charge = {"aps": {"timestamp": int(time.time()), "event": "end", "dismissal-date": int(time.time()) + 15 * 60,
                                  "content-state": _etat_contenu(p, ferme=True, profit=prec.get("profit"), e=prec.get("e"), courbe=prec.get("courbe")),
                                  "alert": {"title": "BillyGold · trade fermé",
                                            "body": f"{p.get('nom', 'Position')} : {prec.get('profit', 0):+.2f} €"}}}
                code, raison = pousser(a["jeton"], charge, 10)
                _journal(ident, "end", tk, code, raison[:120])
                acts.pop(tk, None); _dernier.pop(tk, None); demarrees.pop(tk, None); change = True
        # nettoyage des tickets démarrés qui n'existent plus
        for tk in list(demarrees):
            if tk not in ouvertes and tk not in acts and time.time() - demarrees[tk] > 3600:
                demarrees.pop(tk); change = True
    if change:
        with VERROU:
            frais = _lire()
            for ident, u in st.items():
                f = frais.setdefault(ident, {})
                f["demarrees"] = u.get("demarrees", {})
                if "start" not in u:
                    f.pop("start", None)
                f["activites"] = {tk: v for tk, v in f.get("activites", {}).items() if tk in u.get("activites", {}) or v.get("t", 0) > time.time() - 30}
            _ecrire(frais)


def boucle(utilisateurs_fn, comptes_de, etat_compte):
    while True:
        try:
            tour(utilisateurs_fn(), comptes_de, etat_compte)
        except Exception as ex:
            _journal("erreur", ex)
        time.sleep(10)
