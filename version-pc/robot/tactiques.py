"""Tactiques BillyGold (communes au LABO et au ROBOT) : indicateurs + familles de signaux + conditions lisibles.
Python pur (tourne sous Linux et sous le Python Windows de Wine)."""
import math, json, os, itertools
import strategie as S

ICI = os.path.dirname(os.path.abspath(__file__))

def _config(nom):
    """Chemin d'un reglage de strategie : a cote du code (production) ou dans
    ../config (le depot publie). Sans ce repli le robot n'a aucune tactique
    et ne trade jamais, sans le moindre message d'erreur."""
    ici = os.path.join(ICI, nom)
    if os.path.exists(ici):
        return ici
    cfg = os.path.join(os.path.dirname(ICI), "config", nom)
    return cfg if os.path.exists(cfg) else ici


# ---------- indicateurs ----------
def sma(v, n):
    out = [v[0]] * len(v); s = 0.0
    for i, x in enumerate(v):
        s += x
        if i >= n: s -= v[i - n]
        out[i] = s / min(i + 1, n)
    return out

def ecart_type(v, m, n):
    out = [0.0] * len(v)
    for i in range(len(v)):
        a = max(0, i - n + 1); w = v[a:i + 1]; mu = m[i]
        out[i] = math.sqrt(sum((x - mu) ** 2 for x in w) / len(w))
    return out

def plus_haut(v, n):  # plus haut des n bougies AVANT i
    out = [None] * len(v)
    for i in range(n, len(v)): out[i] = max(v[i - n:i])
    return out

def plus_bas(v, n):
    out = [None] * len(v)
    for i in range(n, len(v)): out[i] = min(v[i - n:i])
    return out

def supertrend(bgs, at, mult):
    d = [0] * len(bgs); hb = lb = None; sens = 1
    for i, b in enumerate(bgs):
        m = (b["high"] + b["low"]) / 2
        h, l = m + mult * at[i], m - mult * at[i]
        if i == 0: hb, lb = h, l; continue
        pc = bgs[i - 1]["close"]
        hb = min(h, hb) if pc <= hb else h
        lb = max(l, lb) if pc >= lb else l
        if sens == 1 and b["close"] < lb: sens = -1
        elif sens == -1 and b["close"] > hb: sens = 1
        d[i] = sens
    return d

def adx(bgs, n=14):
    out = [0.0] * len(bgs); tr_s = p_s = m_s = 0.0; dx_s = 0.0
    for i in range(1, len(bgs)):
        b, a = bgs[i], bgs[i - 1]
        up, dn = b["high"] - a["high"], a["low"] - b["low"]
        pdm = up if up > dn and up > 0 else 0; mdm = dn if dn > up and dn > 0 else 0
        tr = max(b["high"] - b["low"], abs(b["high"] - a["close"]), abs(b["low"] - a["close"]))
        tr_s = tr_s - tr_s / n + tr; p_s = p_s - p_s / n + pdm; m_s = m_s - m_s / n + mdm
        if tr_s:
            pdi, mdi = 100 * p_s / tr_s, 100 * m_s / tr_s
            dx = 100 * abs(pdi - mdi) / (pdi + mdi) if pdi + mdi else 0
            dx_s = dx_s + (dx - dx_s) / n
        out[i] = dx_s
    return out

class Ind:
    """Cache d'indicateurs pour une série."""
    def __init__(self, bgs):
        self.b = bgs; self.c = [x["close"] for x in bgs]; self._k = {}
        self.h = [x["high"] for x in bgs]; self.l = [x["low"] for x in bgs]
        self.atr = S.atr(bgs, 14); self.e200 = self.ema(200); self.rsi14 = self.rsi(14)
        self.heure = [((x["t"] // 3600) % 24) for x in bgs]  # heure courtier (GMT+2/+3)
        self.jour = [x["t"] // 86400 for x in bgs]
    def get(self, k, f):
        if k not in self._k: self._k[k] = f()
        return self._k[k]
    def ema(self, n): return self.get(("ema", n), lambda: S.ema(self.c, n))
    def rsi(self, n): return self.get(("rsi", n), lambda: S.rsi(self.c, n))
    def sma(self, n): return self.get(("sma", n), lambda: sma(self.c, n))
    def sd(self, n): return self.get(("sd", n), lambda: ecart_type(self.c, self.sma(n), n))
    def hh(self, n): return self.get(("hh", n), lambda: plus_haut(self.h, n))
    def ll(self, n): return self.get(("ll", n), lambda: plus_bas(self.l, n))
    def st(self, m): return self.get(("st", m), lambda: supertrend(self.b, S.atr(self.b, 10), m))
    def adx(self): return self.get("adx", lambda: adx(self.b))
    def macd(self):
        def f():
            m = [a - b for a, b in zip(self.ema(12), self.ema(26))]
            return m, S.ema(m, 9)
        return self.get("macd", f)

# ---------- familles de tactiques : renvoient une liste de signaux (+1/-1/0) ----------
def t_pullback(I, ef, el, e200):
    a, b, out = I.ema(ef), I.ema(el), [0] * len(I.c)
    for i in range(1, len(I.c)):
        c, r = I.c[i], I.rsi14[i]
        if a[i] > b[i] and c > a[i] and 45 <= r <= 72 and (not e200 or c > I.e200[i]): out[i] = 1
        elif a[i] < b[i] and c < a[i] and 28 <= r <= 55 and (not e200 or c < I.e200[i]): out[i] = -1
    return out

def t_croisement_rsi(I, ef, el, e200):
    a, b, out = I.ema(ef), I.ema(el), [0] * len(I.c)
    for i in range(1, len(I.c)):
        c, r, r0 = I.c[i], I.rsi14[i], I.rsi14[i - 1]
        if a[i] > b[i] and r0 < 50 <= r and (not e200 or c > I.e200[i]): out[i] = 1
        elif a[i] < b[i] and r0 > 50 >= r and (not e200 or c < I.e200[i]): out[i] = -1
    return out

def t_cassure_canal(I, n, e200):          # Donchian / « tortues »
    hh, ll, out = I.hh(n), I.ll(n), [0] * len(I.c)
    for i in range(n, len(I.c)):
        c = I.c[i]
        if c > hh[i] and (not e200 or c > I.e200[i]): out[i] = 1
        elif c < ll[i] and (not e200 or c < I.e200[i]): out[i] = -1
    return out

def t_cassure_ema200(I, rsi_min, adx_min):  # franchissement de la moyenne 200 avec élan
    out, ax = [0] * len(I.c), I.adx()
    for i in range(1, len(I.c)):
        c, c0, e, e0, r = I.c[i], I.c[i - 1], I.e200[i], I.e200[i - 1], I.rsi14[i]
        if ax[i] < adx_min: continue
        if c0 <= e0 and c > e and r >= rsi_min: out[i] = 1
        elif c0 >= e0 and c < e and r <= 100 - rsi_min: out[i] = -1
    return out

def t_bollinger_retour(I, k, e200):        # retour à la moyenne
    m, sd, out = I.sma(20), I.sd(20), [0] * len(I.c)
    for i in range(20, len(I.c)):
        c, r = I.c[i], I.rsi14[i]
        if c < m[i] - k * sd[i] and r < 35 and (not e200 or c > I.e200[i]): out[i] = 1
        elif c > m[i] + k * sd[i] and r > 65 and (not e200 or c < I.e200[i]): out[i] = -1
    return out

def t_rsi2(I, seuil, sortie_e):            # Connors RSI(2) dans le sens de la tendance
    r2, out = I.rsi(2), [0] * len(I.c)
    for i in range(1, len(I.c)):
        c = I.c[i]
        if c > I.e200[i] and r2[i] < seuil: out[i] = 1
        elif c < I.e200[i] and r2[i] > 100 - seuil: out[i] = -1
    return out

def t_macd(I, zero, e200):
    m, s = I.macd(); out = [0] * len(I.c)
    for i in range(1, len(I.c)):
        c = I.c[i]
        if m[i - 1] <= s[i - 1] and m[i] > s[i] and (not zero or m[i] < 0) and (not e200 or c > I.e200[i]): out[i] = 1
        elif m[i - 1] >= s[i - 1] and m[i] < s[i] and (not zero or m[i] > 0) and (not e200 or c < I.e200[i]): out[i] = -1
    return out

def t_supertrend(I, mult, e200):
    d, out = I.st(mult), [0] * len(I.c)
    for i in range(1, len(I.c)):
        c = I.c[i]
        if d[i - 1] == -1 and d[i] == 1 and (not e200 or c > I.e200[i]): out[i] = 1
        elif d[i - 1] == 1 and d[i] == -1 and (not e200 or c < I.e200[i]): out[i] = -1
    return out

def t_range_asie(I, fin_h, e200):           # cassure du range de la nuit (heure courtier)
    out = [0] * len(I.c); jour = None; hi = lo = None; pris = False
    for i in range(len(I.c)):
        h = I.heure[i]
        if I.jour[i] != jour: jour = I.jour[i]; hi = lo = None; pris = False
        if 1 <= h < fin_h:
            hi = I.h[i] if hi is None else max(hi, I.h[i]); lo = I.l[i] if lo is None else min(lo, I.l[i])
        elif hi is not None and fin_h <= h < 20 and not pris:
            c = I.c[i]
            if c > hi and (not e200 or c > I.e200[i]): out[i] = 1; pris = True
            elif c < lo and (not e200 or c < I.e200[i]): out[i] = -1; pris = True
    return out

def t_tendance_adx(I, ef, el, adx_min):     # croisement de moyennes seulement quand le marché tend
    a, b, ax, out = I.ema(ef), I.ema(el), I.adx(), [0] * len(I.c)
    for i in range(1, len(I.c)):
        if ax[i] < adx_min: continue
        if a[i - 1] <= b[i - 1] and a[i] > b[i]: out[i] = 1
        elif a[i - 1] >= b[i - 1] and a[i] < b[i]: out[i] = -1
    return out

TENDANCE = [(1.5, 3), (1.5, 4.5), (2, 4), (2, 6), (3, 6), (2.5, 7.5)]
RETOUR = [(1, 1), (1.5, 1.5), (2, 2), (1.5, 2.25), (2, 3), (3, 3)]
FAMILLES = {
    "pullback":        ("Repli dans la tendance (actuel 4 h)", t_pullback,
                        list(itertools.product([(9, 21), (10, 30), (20, 50), (50, 100)], [True, False])), TENDANCE),
    "croisement_rsi":  ("Moyennes + RSI qui passe 50 (actuel 1 h)", t_croisement_rsi,
                        list(itertools.product([(9, 21), (10, 30), (20, 50), (50, 100)], [True, False])), TENDANCE),
    "cassure_canal":   ("Cassure du plus haut / plus bas (tortues)", t_cassure_canal,
                        list(itertools.product([10, 20, 40, 55], [True, False])), TENDANCE),
    "cassure_ema200":  ("Franchissement de la moyenne 200 avec élan", t_cassure_ema200,
                        list(itertools.product([50, 55, 60], [0, 20, 25])), TENDANCE),
    "bollinger":       ("Retour à la moyenne (Bollinger)", t_bollinger_retour,
                        list(itertools.product([2.0, 2.5], [True, False])), RETOUR),
    "rsi2":            ("Achat de creux RSI(2) dans la tendance", t_rsi2,
                        list(itertools.product([5, 10, 15], [0])), RETOUR),
    "macd":            ("Croisement MACD", t_macd,
                        list(itertools.product([True, False], [True, False])), TENDANCE),
    "supertrend":      ("Retournement Supertrend", t_supertrend,
                        list(itertools.product([2.0, 3.0, 4.0], [True, False])), TENDANCE),
    "range_asie":      ("Cassure du range de la nuit (ouverture Londres)", t_range_asie,
                        list(itertools.product([9, 10], [True, False])), TENDANCE + RETOUR),
    "tendance_adx":    ("Croisement de moyennes + ADX (marché qui tend)", t_tendance_adx,
                        list(itertools.product([(9, 21), (20, 50), (50, 200)], [20, 25, 30])), TENDANCE),
}



# ---------- utilisé par le ROBOT ----------
MAGICS = {"pullback": 770101, "croisement_rsi": 770102, "cassure_canal": 770103, "cassure_ema200": 770104,
          "bollinger": 770105, "rsi2": 770106, "macd": 770107, "supertrend": 770108, "range_asie": 770109,
          "tendance_adx": 770110}
COURTS = {"pullback": "Repli", "croisement_rsi": "Moyennes + RSI", "cassure_canal": "Tortues",
          "cassure_ema200": "Moyenne 200", "bollinger": "Bollinger", "rsi2": "RSI 2", "macd": "MACD",
          "supertrend": "Supertrend", "range_asie": "Range de nuit", "tendance_adx": "ADX"}
EXPLICATIONS = {
    "pullback": "Achète les petits replis quand la tendance monte (et vend les rebonds quand elle descend).",
    "croisement_rsi": "Entre quand le RSI repasse 50 dans le sens des moyennes.",
    "cassure_canal": "Achète quand le prix dépasse son plus haut des dernières bougies, vend quand il casse son plus bas.",
    "range_asie": "Mesure le haut et le bas de la nuit, puis suit la cassure à l'ouverture de Londres (1 trade par jour max).",
}


def aplatir(p):
    out = []
    for x in p: out.extend(x if isinstance(x, (tuple, list)) else [x])
    return out


def equipes():
    """{symbole: {echeance: {"membres": [...], "test": {...}}}} — écrit par choisir_equipe.py."""
    try:
        return json.load(open(_config("equipe.json"), encoding="utf-8"))
    except Exception:
        return {}


def signaux(I, membre):
    return FAMILLES[membre["id"]][1](I, *aplatir(membre["params"]))


def _p(v):
    return f"{v:,.5g}".replace(",", " ") if v < 100 else f"{v:,.2f}".replace(",", " ").replace(".", ",")


def conditions(I, i, membre):
    """Conditions lisibles d'un membre de l'équipe sur la bougie i : {"achat": [...], "vente": [...]}."""
    f, p = membre["id"], aplatir(membre["params"])
    c, e2, r, r0 = I.c[i], I.e200[i], I.rsi14[i], I.rsi14[i - 1]
    A, V = [], []
    def ok(liste, texte, v, detail=""): liste.append({"texte": texte, "ok": bool(v), "detail": detail})
    if f == "range_asie":
        fin_h, e200 = p
        hi = lo = None
        j = i
        while j >= 0 and I.jour[j] == I.jour[i]:
            if 1 <= I.heure[j] < fin_h:
                hi = I.h[j] if hi is None else max(hi, I.h[j]); lo = I.l[j] if lo is None else min(lo, I.l[j])
            j -= 1
        deja = any(x != 0 for x in signaux(I, membre)[j + 1:i]) if hi is not None else False
        fen = fin_h <= I.heure[i] < 20
        txt_f = f"Fenêtre de cassure ({fin_h} h – 20 h heure courtier)"
        for L, s in ((A, 1), (V, -1)):
            ok(L, "Range de la nuit mesuré", hi is not None, f"haut {_p(hi)} · bas {_p(lo)}" if hi is not None else "pas encore")
            ok(L, txt_f, fen, f"il est {I.heure[i]} h courtier")
            ok(L, "Pas encore eu de cassure aujourd'hui", not deja)
        ok(A, "Clôture au-dessus du haut de la nuit", hi is not None and c > hi, f"prix {_p(c)}")
        ok(V, "Clôture sous le bas de la nuit", lo is not None and c < lo, f"prix {_p(c)}")
        if e200:
            ok(A, "Prix au-dessus de la moyenne 200", c > e2, f"moyenne 200 {_p(e2)}")
            ok(V, "Prix sous la moyenne 200", c < e2, f"moyenne 200 {_p(e2)}")
    elif f == "cassure_canal":
        n, e200 = p
        hh, ll = I.hh(n)[i], I.ll(n)[i]
        ok(A, f"Clôture au-dessus du plus haut des {n} dernières bougies", hh is not None and c > hh, f"prix {_p(c)} · plus haut {_p(hh or 0)}")
        ok(V, f"Clôture sous le plus bas des {n} dernières bougies", ll is not None and c < ll, f"prix {_p(c)} · plus bas {_p(ll or 0)}")
        if e200:
            ok(A, "Prix au-dessus de la moyenne 200", c > e2, f"moyenne 200 {_p(e2)}")
            ok(V, "Prix sous la moyenne 200", c < e2, f"moyenne 200 {_p(e2)}")
    elif f in ("pullback", "croisement_rsi"):
        ef, el, e200 = p
        a, b = I.ema(ef)[i], I.ema(el)[i]
        if e200:
            ok(A, "Tendance de fond haussière (prix au-dessus de la moyenne 200)", c > e2, f"prix {_p(c)} · moyenne 200 {_p(e2)}")
            ok(V, "Tendance de fond baissière (prix sous la moyenne 200)", c < e2, f"prix {_p(c)} · moyenne 200 {_p(e2)}")
        ok(A, f"Moyenne {ef} au-dessus de la moyenne {el}", a > b, f"{_p(a)} · {_p(b)}")
        ok(V, f"Moyenne {ef} sous la moyenne {el}", a < b, f"{_p(a)} · {_p(b)}")
        if f == "pullback":
            ok(A, f"Prix au-dessus de la moyenne {ef}", c > a, f"prix {_p(c)}")
            ok(A, "Élan acheteur sans excès (RSI entre 45 et 72)", 45 <= r <= 72, f"RSI {r:.0f}")
            ok(V, f"Prix sous la moyenne {ef}", c < a, f"prix {_p(c)}")
            ok(V, "Élan vendeur sans excès (RSI entre 28 et 55)", 28 <= r <= 55, f"RSI {r:.0f}")
        else:
            ok(A, "RSI qui repasse au-dessus de 50", r0 < 50 <= r, f"RSI {r0:.0f} → {r:.0f}")
            ok(V, "RSI qui repasse sous 50", r0 > 50 >= r, f"RSI {r0:.0f} → {r:.0f}")
    else:
        s = signaux(I, membre)[i]
        ok(A, "Signal d'achat de la tactique", s == 1); ok(V, "Signal de vente de la tactique", s == -1)
    return {"achat": A, "vente": V}


def raison_sans_trade(conds):
    na = sum(x["ok"] for x in conds["achat"]); nv = sum(x["ok"] for x in conds["vente"])
    sens, liste = ("achat", conds["achat"]) if na >= nv else ("vente", conds["vente"])
    return sens, f"{sum(x['ok'] for x in liste)}/{len(liste)} conditions pour un{'' if sens == 'achat' else 'e'} {sens}", \
        [x["texte"] for x in liste if not x["ok"]]
