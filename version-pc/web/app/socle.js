/* BillyGold PC — socle.js
   État global, réseau, format, icônes, composants, navigation entre les 4 espaces,
   fond animé, barre flottante + bouton « + », toast, feuilles, confirmation, fête, lancement.
   Copie web de l'app iPhone (Theme.swift, Motion.swift, BillyGoldApp.swift, Donnees.swift, Fete.swift, Lancement.swift).

   Règles d'appel des espaces (BG.enregistrerEspace(id, {titre, sousTitre?, icone, rendre(el, info)})) :
   - titre / sousTitre : texte, ou fonction(etat) qui renvoie un texte (sousTitre absent = pas de sous-titre).
   - rendre(el, {entree}) est appelé quand l'espace s'affiche (entree = true) puis après CHAQUE chargement
     de l'état (toutes les 20 s, entree = false) tant que l'espace est visible. Un espace caché qui a raté
     un chargement est rendu à son retour. el = conteneur du contenu (sous l'en-tête commun, géré par le socle).
   - Les éléments avec la classe « appar » (et style="--rang:N") apparaissent comme sur l'iPhone à l'entrée
     dans l'espace, pas aux rafraîchissements.
   - BG.ui.* renvoie des éléments DOM qu'on peut aussi glisser dans un texte HTML (`${BG.ui.etiquette('x')}`)
     grâce à toString() = outerHTML (les clics sont alors perdus : utiliser appendChild pour les boutons). */
(function () {
  'use strict';
  const BG = window.BG = window.BG || {};

  /* ===================== État, événements ===================== */
  BG.etat = null;
  BG.reglages = null;
  BG.erreur = null;
  BG.espaces = BG.espaces || {};
  const ORDRE = ['accueil', 'marche', 'robot', 'bilan'];
  const DEFAUT_ESPACES = {
    accueil: { titre: 'Accueil', icone: 'house.fill' },
    marche: { titre: 'Marché', icone: 'chart.xyaxis.line' },
    robot: { titre: 'Robot', icone: 'cpu.fill' },
    bilan: { titre: 'Bilan', icone: 'chart.bar.xaxis' },
  };
  const REGLAGES_DEFAUT = {
    echeance: 'H4', actif: true, risque_pct: 1.0, perte_max_jour_pct: 3.0, pause_annonces: true,
    annonces_minutes: 30, horaires: { actif: false, debut: 8, fin: 22 }, marches: { XAUUSD: true },
    alertes: true, resumes: true, mode: 'equipe', securiser: true,
  };
  BG.REGLAGES_DEFAUT = REGLAGES_DEFAUT;
  BG.ORDRE_ESPACES = ORDRE;

  const ecouteurs = {};
  BG.on = function (nom, fn) { (ecouteurs[nom] = ecouteurs[nom] || []).push(fn); return () => BG.off(nom, fn); };
  BG.off = function (nom, fn) { const l = ecouteurs[nom]; if (l) { const i = l.indexOf(fn); if (i >= 0) l.splice(i, 1); } };
  function emettre(nom, ...args) {
    (ecouteurs[nom] || []).slice().forEach(fn => { try { fn(...args); } catch (e) { console.error('[BG] écouteur', nom, e); } });
  }
  BG.emettre = emettre;

  const reduit = () => window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  BG.reduit = reduit;
  const el = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
  BG.el = el;
  const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  BG.esc = esc;
  const estReel = () => !!(BG.etat && BG.etat.mt5 && BG.etat.mt5.reel === true);
  BG.estReel = estReel;
  BG.motCompte = () => estReel() ? 'RÉEL' : 'démo';
  BG.estBTC = () => !!(BG.etat && BG.etat.marche === 'btc');

  /* ===================== Réseau ===================== */
  function url(route) {
    let r = String(route || '').replace(/^(\.\.\/)+/, '').replace(/^\/+/, '').replace(/^api\//, '');
    return '../api/' + r;
  }
  BG.url = url;
  async function attendre(u, opts, delai) {
    const ctl = new AbortController();
    const tm = setTimeout(() => ctl.abort(), delai || 20000);
    try { return await fetch(u, Object.assign({ cache: 'no-store', signal: ctl.signal }, opts || {})); }
    finally { clearTimeout(tm); }
  }
  async function lireJSON(r) { try { return await r.json(); } catch (e) { return null; } }
  BG.get = async function (route, delai) {
    const r = await attendre(url(route), { method: 'GET' }, delai);
    const j = await lireJSON(r);
    if (!r.ok && !j) throw new Error('Serveur indisponible (' + r.status + ').');
    return j;
  };
  BG.post = async function (route, corps, delai) {
    const r = await attendre(url(route), {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corps == null ? {} : corps),
    }, delai);
    const j = await lireJSON(r);
    if (!r.ok && !j) throw new Error('Serveur indisponible (' + r.status + ').');
    return j;
  };

  let enCours = null, encore = false, envoiReglages = false;
  BG.charger = function () {
    if (enCours) { encore = true; return enCours; }
    enCours = (async () => {
      try {
        const r = await attendre(url('etat?t=' + Math.floor(Date.now() / 1000)), {}, 20000);
        const j = await lireJSON(r);
        if (!r.ok || !j) {
          BG.erreur = (j && j.message) || ('Serveur indisponible (' + r.status + ').');
        } else {
          BG.etat = j; BG.erreur = null;
          if (!envoiReglages) BG.reglages = fusion(REGLAGES_DEFAUT, j.reglages || {});
        }
      } catch (e) {
        BG.erreur = 'Connexion impossible. Vérifie ta connexion internet.';
      }
      apresEtat();
      return BG.etat;
    })();
    return enCours.finally(() => {
      enCours = null;
      if (encore) { encore = false; BG.charger(); }
    });
  };
  function fusion(a, b) { const o = JSON.parse(JSON.stringify(a)); Object.keys(b || {}).forEach(k => { o[k] = b[k]; }); return o; }
  function rechargerPlusieurs(delais) { delais.forEach(d => d ? setTimeout(() => BG.charger(), d) : BG.charger()); }

  BG.envoyerReglages = async function (partiel) {
    partiel = partiel || {};
    const seulementPlafonds = Object.keys(partiel).length === 1 && partiel.plafonds;
    let corps;
    if (seulementPlafonds) corps = partiel;
    else {
      BG.reglages = fusion(BG.reglages || REGLAGES_DEFAUT, partiel);
      corps = BG.reglages;
      emettre('etat', BG.etat);   // l'écran suit tout de suite, comme sur l'iPhone
      rendreVisible();
    }
    envoiReglages = true;
    let rep = null;
    try {
      rep = await BG.post('reglages', corps);
      if (rep && !seulementPlafonds && typeof rep === 'object' && ('actif' in rep || 'echeance' in rep)) {
        BG.reglages = fusion(BG.reglages, rep);
      }
    } catch (e) {
      rep = { ok: false, message: e.name === 'AbortError' ? 'Pas de réponse du serveur.' : 'Connexion impossible. Vérifie ta connexion internet.' };
    } finally { envoiReglages = false; }
    rechargerPlusieurs([0, 2000, 4000]);
    return rep;
  };

  BG.commande = async function (corps) {
    let rep = null;
    try {
      rep = await BG.post('commande', corps, corps && corps.action === 'lancer' ? 30000 : 20000);
      if (rep && rep.message) BG.toast(rep.message);
    } catch (e) {
      rep = { ok: false, fait: false, message: 'Pas de réponse du serveur. Regarde tes positions avant de recommencer.' };
      BG.toast(rep.message);
    }
    rechargerPlusieurs([0, 2000]);
    return rep;
  };

  /* ===================== Format ===================== */
  const nf = {};
  function nombre(v, dec) {
    const k = dec;
    if (!nf[k]) nf[k] = new Intl.NumberFormat('fr-FR', { minimumFractionDigits: dec, maximumFractionDigits: dec });
    return nf[k].format(v);
  }
  function symboleDevise(d) {
    d = d || (BG.etat && BG.etat.devise) || 'EUR';
    return d === 'EUR' ? '€' : d === 'USD' ? '$' : d;
  }
  const MOIS = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
  const MOIS_C = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
  const JOURS = ['dimanche', 'lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi'];
  const JOURS_C = ['dim.', 'lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.'];
  const fmtTZ = {};
  function champs(date, tz) {
    if (!tz) return { y: date.getFullYear(), M: date.getMonth() + 1, d: date.getDate(), H: date.getHours(), m: date.getMinutes(), s: date.getSeconds(), w: date.getDay() };
    let f = fmtTZ[tz];
    if (!f) f = fmtTZ[tz] = new Intl.DateTimeFormat('en-GB', { timeZone: tz, year: 'numeric', month: 'numeric', day: 'numeric', hour: 'numeric', minute: 'numeric', second: 'numeric', hourCycle: 'h23' });
    const o = {};
    f.formatToParts(date).forEach(p => { o[p.type] = +p.value; });
    const y = o.year, M = o.month, d = o.day;
    return { y, M, d, H: o.hour % 24, m: o.minute, s: o.second, w: new Date(Date.UTC(y, M - 1, d)).getUTCDay() };
  }
  BG.champsDate = champs;
  const deux = n => (n < 10 ? '0' : '') + n;
  function formatDate(t, motif, tz) {
    const date = t instanceof Date ? t : new Date((t > 1e11 ? t : t * 1000));
    const c = champs(date, tz);
    return motif.replace(/'([^']*)'|EEEE|EEE|LLLL|MMMM|MMM|MM|M|dd|d|yyyy|yy|HH|H|mm|ss/g, (x, lit) => {
      if (lit !== undefined) return lit;
      switch (x) {
        case 'EEEE': return JOURS[c.w];
        case 'EEE': return JOURS_C[c.w];
        case 'LLLL': case 'MMMM': return MOIS[c.M - 1];
        case 'MMM': return MOIS_C[c.M - 1];
        case 'MM': return deux(c.M);
        case 'M': return String(c.M);
        case 'dd': return deux(c.d);
        case 'd': return String(c.d);
        case 'yyyy': return String(c.y);
        case 'yy': return deux(c.y % 100);
        case 'HH': return deux(c.H);
        case 'H': return String(c.H);
        case 'mm': return deux(c.m);
        case 'ss': return deux(c.s);
      }
      return x;
    });
  }
  const majuscule = s => s ? s.charAt(0).toUpperCase() + s.slice(1) : s;
  BG.fmt = {
    nombre,
    devise: symboleDevise,
    argent(v, o) {
      o = o || {};
      const dec = o.dec == null ? 2 : o.dec;
      if (v == null || isNaN(v)) return '—';
      const pre = v < 0 && Math.abs(v) >= Math.pow(10, -dec) / 2 ? '−' : (o.signe ? '+' : '');
      return pre + nombre(Math.abs(v), dec) + ' ' + symboleDevise(o.devise);
    },
    prix(v) {
      if (v == null || isNaN(v)) return '—';
      const a = Math.abs(v);
      return (v < 0 ? '−' : '') + nombre(a, a < 10 ? 5 : a < 300 ? 3 : 2);
    },
    ecart(v, ref) { return nombre(v, (ref == null ? v : ref) < 10 ? 5 : 2); },
    pct(v, o) {
      o = o || {};
      const dec = o.dec == null ? 1 : o.dec;
      if (v == null || isNaN(v)) return '—';
      const pre = v < 0 && Math.abs(v) >= Math.pow(10, -dec) / 2 ? '−' : (o.signe ? '+' : '');
      return pre + nombre(Math.abs(v), dec) + ' %';
    },
    heure(t, motif, tz) {
      if (t == null) return '—';
      return formatDate(t, motif || 'dd/MM HH:mm', tz === undefined ? 'Europe/Paris' : (tz === 'local' ? null : tz));
    },
    date: formatDate,
    majuscule,
    echeance(e) { return { M15: '15 min', M30: '30 min', H1: '1 heure', H4: '4 heures', D1: '1 jour', W1: '1 semaine' }[e] || e || '—'; },
    echeanceCourte(e) { return { M15: '15 min', M30: '30 min', H1: '1 h', H4: '4 h', D1: '1 jour', W1: '1 sem.' }[e] || e || '—'; },
    drapeau(p) { return { USD: '🇺🇸', EUR: '🇪🇺', GBP: '🇬🇧', JPY: '🇯🇵', AUD: '🇦🇺', CHF: '🇨🇭', CAD: '🇨🇦', NZD: '🇳🇿', CNY: '🇨🇳' }[p] || '🌐'; },
    couleurPnl(v) { return v > 0.004 ? '#30D159' : v < -0.004 ? '#FF453B' : 'rgba(255,255,255,.62)'; },
    court(a) {   // montant court du calendrier
      const s = a >= 0 ? '+' : '−', x = Math.abs(a);
      if (x >= 10000) return s + nombre(x / 1000, 0) + ' k';
      if (x >= 10) return s + nombre(x, 0);
      return s + nombre(x, 1);
    },
    duree(sec) {
      sec = Math.max(0, Math.floor(sec));
      const h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), s = sec % 60;
      return h > 0 ? `${h} h ${deux(m)} min ${deux(s)} s` : `${m} min ${deux(s)} s`;
    },
    ordreMarches: ['BTCUSD', 'XAUUSD', 'XAGUSD', 'US30', 'US500', 'USTEC', 'DE40', 'EURUSD', 'USDCHF', 'USDJPY', 'AUDUSD'],
  };

  /* ===================== Icônes (SF Symbols redessinés en SVG) ===================== */
  const S = (d, w) => `<path d="${d}" fill="none" stroke="currentColor" stroke-width="${w || 2}" stroke-linecap="round" stroke-linejoin="round"/>`;
  const F = (d, op) => `<path d="${d}" fill="currentColor"${op ? ` opacity="${op}"` : ''}/>`;
  const CF = (x, y, r, op) => `<circle cx="${x}" cy="${y}" r="${r}" fill="currentColor"${op ? ` opacity="${op}"` : ''}/>`;
  const CS = (x, y, r, w) => `<circle cx="${x}" cy="${y}" r="${r}" fill="none" stroke="currentColor" stroke-width="${w || 2}"/>`;
  const MS = (d, w) => `<path d="${d}" fill="none" stroke="#000" stroke-width="${w || 2.2}" stroke-linecap="round" stroke-linejoin="round"/>`;
  const MF = d => `<path d="${d}" fill="#000"/>`;
  const MC = (x, y, r) => `<circle cx="${x}" cy="${y}" r="${r}" fill="#000"/>`;
  let nMasque = 0;
  // Forme pleine percée par un dessin (comme les symboles « .fill » d'Apple)
  const troue = (forme, trou) => () => {
    const id = 'bgm' + (++nMasque);
    return `<defs><mask id="${id}" maskUnits="userSpaceOnUse" x="0" y="0" width="24" height="24"><rect width="24" height="24" fill="#fff"/>${trou}</mask></defs><g mask="url(#${id})">${forme}</g>`;
  };
  const ROND = CF(12, 12, 10);
  const OCTO = F('M8.1 2h7.8L22 8.1v7.8L15.9 22H8.1L2 15.9V8.1z');
  const TRIANGLE = F('M10.3 3.3a2 2 0 0 1 3.4 0l8.4 14.6a2 2 0 0 1-1.7 3H3.6a2 2 0 0 1-1.7-3z');
  const engrenage = (() => {
    let d = '';
    const n = 8, R = 10.2, r = 7.9;
    for (let i = 0; i < n * 4; i++) {
      const a = (i / (n * 4)) * Math.PI * 2 - Math.PI / 2;
      const rr = (i % 4 === 0 || i % 4 === 1) ? R : r;
      d += (i ? 'L' : 'M') + (12 + rr * Math.cos(a)).toFixed(2) + ' ' + (12 + rr * Math.sin(a)).toFixed(2);
    }
    return d + 'z';
  })();
  const ICONES = {
    'house.fill': F('M12 3.1 2.7 10.9a1 1 0 0 0 1.3 1.6l.9-.8v8.2A1.6 1.6 0 0 0 6.5 21.5h3.4v-5.8h4.2v5.8h3.4a1.6 1.6 0 0 0 1.6-1.6v-8.2l.9.8a1 1 0 0 0 1.3-1.6z'),
    'chart.xyaxis.line': S('M3.5 3v17.5H21') + S('M6.5 15.5l4-5 3.5 3 5.5-7.5', 2.2),
    'chart.line.uptrend.xyaxis': S('M3.5 3v17.5H21') + S('M6.5 15.5l4-5 3.5 3 5.5-7.5', 2.2),
    'cpu.fill': `<path fill-rule="evenodd" fill="currentColor" d="M8.2 5.5h7.6a2.7 2.7 0 0 1 2.7 2.7v7.6a2.7 2.7 0 0 1-2.7 2.7H8.2a2.7 2.7 0 0 1-2.7-2.7V8.2a2.7 2.7 0 0 1 2.7-2.7zM10 10v4h4v-4z"/>` + S('M9 2.5v2M12 2.5v2M15 2.5v2M9 19.5v2M12 19.5v2M15 19.5v2M2.5 9h2M2.5 12h2M2.5 15h2M19.5 9h2M19.5 12h2M19.5 15h2', 1.8),
    'cpu': S('M8.2 5.5h7.6a2.7 2.7 0 0 1 2.7 2.7v7.6a2.7 2.7 0 0 1-2.7 2.7H8.2a2.7 2.7 0 0 1-2.7-2.7V8.2a2.7 2.7 0 0 1 2.7-2.7zM10 10h4v4h-4z', 1.8) + S('M9 2.5v2M12 2.5v2M15 2.5v2M9 19.5v2M12 19.5v2M15 19.5v2M2.5 9h2M2.5 12h2M2.5 15h2M19.5 9h2M19.5 12h2M19.5 15h2', 1.8),
    'chart.bar.xaxis': S('M3 21h18') + F('M5 13.5a1 1 0 0 1 1-1h1.6a1 1 0 0 1 1 1V18.5H5zM10.2 7a1 1 0 0 1 1-1h1.6a1 1 0 0 1 1 1v11.5h-3.6zM15.4 10.5a1 1 0 0 1 1-1H18a1 1 0 0 1 1 1v8h-3.6z'),
    'chart.bar.fill': F('M3.5 13a1 1 0 0 1 1-1h3a1 1 0 0 1 1 1v8h-5zM9.5 7a1 1 0 0 1 1-1h3a1 1 0 0 1 1 1v14h-5zM15.5 3.5a1 1 0 0 1 1-1h3a1 1 0 0 1 1 1V21h-5z'),
    'plus': S('M12 4.5v15M4.5 12h15', 2.6),
    'minus': S('M5 12h14', 2.6),
    'xmark': S('M6 6l12 12M18 6 6 18', 2.4),
    'checkmark': S('M4.5 12.5l5 5L19.5 7', 2.6),
    'chevron.right': S('M9 4.5l7.5 7.5L9 19.5', 2.4),
    'chevron.left': S('M15 4.5 7.5 12l7.5 7.5', 2.4),
    'chevron.down': S('M4.5 8.5 12 16l7.5-7.5', 2.4),
    'chevron.up': S('M4.5 15.5 12 8l7.5 7.5', 2.4),
    'bolt.fill': F('M13.6 1.8 4.4 13.6h6.4L9.6 22.2l9.2-11.8h-6.4z'),
    'megaphone.fill': F('M3 9.8v4.4A1.6 1.6 0 0 0 4.6 15.8H6l1.6 5.2h2.6l-1.4-5.2h.4l9.3 4.7V3.5L9.2 8.2H4.6A1.6 1.6 0 0 0 3 9.8z') + S('M20.6 9.3a3.3 3.3 0 0 1 0 5.4', 1.8),
    'clock.arrow.circlepath': S('M3.8 12.5a8.5 8.5 0 1 0 2.6-6.6') + S('M3.5 3.5v4.4h4.4') + S('M12.2 7.8v4.6l3 2'),
    'pause.fill': F('M6 4.5A1.5 1.5 0 0 1 7.5 3h1.6a1.5 1.5 0 0 1 1.5 1.5v15A1.5 1.5 0 0 1 9.1 21H7.5A1.5 1.5 0 0 1 6 19.5zM13.4 4.5A1.5 1.5 0 0 1 14.9 3h1.6A1.5 1.5 0 0 1 18 4.5v15a1.5 1.5 0 0 1-1.5 1.5h-1.6a1.5 1.5 0 0 1-1.5-1.5z'),
    'play.fill': F('M6.5 4.3v15.4a1.1 1.1 0 0 0 1.7.95l12.2-7.7a1.1 1.1 0 0 0 0-1.9L8.2 3.35a1.1 1.1 0 0 0-1.7.95z'),
    'stop.fill': F('M5 7a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2z'),
    'forward.end.fill': F('M2.5 6v12a.9.9 0 0 0 1.4.75L11 13.4V18a.9.9 0 0 0 1.4.75l7.3-5.6a1.4 1.4 0 0 0 0-2.3l-7.3-5.6A.9.9 0 0 0 11 5.9v4.7L3.9 5.25A.9.9 0 0 0 2.5 6z') + F('M19.8 5h1.6a.6.6 0 0 1 .6.6v12.8a.6.6 0 0 1-.6.6h-1.6z'),
    'power': S('M12 3v8.5', 2.4) + S('M7.2 5.8a8 8 0 1 0 9.6 0', 2.4),
    'power.circle.fill': troue(ROND, MS('M12 6.5v5.5', 2.2) + MS('M8.6 8.4a5 5 0 1 0 6.8 0', 2.2)),
    'xmark.octagon.fill': troue(OCTO, MS('M8.6 8.6l6.8 6.8M15.4 8.6l-6.8 6.8', 2.4)),
    'exclamationmark.triangle.fill': troue(TRIANGLE, MS('M12 8.6v5.2', 2.4) + MC(12, 17.2, 1.35)),
    'exclamationmark.circle.fill': troue(ROND, MS('M12 6.8v6.2', 2.4) + MC(12, 16.6, 1.35)),
    'exclamationmark.triangle': S('M10.3 3.8a2 2 0 0 1 3.4 0l8 14a2 2 0 0 1-1.7 3H4a2 2 0 0 1-1.7-3z', 1.8) + S('M12 9v4.5', 2.2) + CF(12, 17, 1.2),
    'scissors': CS(6.2, 6.5, 2.7, 1.9) + CS(6.2, 17.5, 2.7, 1.9) + S('M8.4 8.1 20 17M8.4 15.9 20 7', 1.9),
    'target': CS(12, 12, 9, 1.9) + CS(12, 12, 5.3, 1.9) + CF(12, 12, 1.9),
    'timer': CS(12, 13.5, 8, 2) + S('M12 9v4.5l3 2.2') + S('M9.5 2.5h5') + S('M18.6 6.2l1.6-1.6'),
    'shield.lefthalf.filled': S('M12 2.8 4.6 5.7v5.8c0 4.6 3 8.4 7.4 9.7 4.4-1.3 7.4-5.1 7.4-9.7V5.7z', 1.9) + F('M12 2.8 4.6 5.7v5.8c0 4.6 3 8.4 7.4 9.7z'),
    'shield.fill': F('M12 2.4 4 5.5v6c0 4.9 3.3 8.9 8 10.3 4.7-1.4 8-5.4 8-10.3v-6z'),
    'calendar': S('M5.5 4.5h13a2 2 0 0 1 2 2V19a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2V6.5a2 2 0 0 1 2-2z', 1.9) + F('M5.5 4.5h13a2 2 0 0 1 2 2v3h-17v-3a2 2 0 0 1 2-2z') + S('M8 2.6v3M16 2.6v3') + CF(8, 13.5, 1.1) + CF(12, 13.5, 1.1) + CF(16, 13.5, 1.1) + CF(8, 17.2, 1.1) + CF(12, 17.2, 1.1),
    'cube.fill': F('M12 2.3 3.4 6.9 12 11.5l8.6-4.6z') + F('M2.8 8.1l8.4 4.5v9.3L2.8 17.3z', .78) + F('M21.2 8.1l-8.4 4.5v9.3l8.4-4.6z', .55),
    'arrow.up.right': S('M6.5 17.5 17.5 6.5M8.5 6.5h9v9', 2.4),
    'arrow.down.right': S('M6.5 6.5l11 11M17.5 8.5v9h-9', 2.4),
    'arrow.up': S('M12 20V4M5.5 10.5 12 4l6.5 6.5', 2.4),
    'arrow.down': S('M12 4v16M5.5 13.5 12 20l6.5-6.5', 2.4),
    'arrow.left': S('M20 12H4M10.5 5.5 4 12l6.5 6.5', 2.4),
    'arrow.right': S('M4 12h16M13.5 5.5 20 12l-6.5 6.5', 2.4),
    'arrow.clockwise': S('M19.5 12a7.5 7.5 0 1 1-2.2-5.3') + S('M19.8 3.8v4.6h-4.6'),
    'arrow.triangle.2.circlepath': S('M4.5 11a7.5 7.5 0 0 1 13.3-4.2M19.5 13a7.5 7.5 0 0 1-13.3 4.2') + F('M20 3.5v5h-5zM4 20.5v-5h5z'),
    'arrow.up.left.and.arrow.down.right': S('M4 10V4h6M4 4l6.5 6.5M20 14v6h-6M20 20l-6.5-6.5', 2.3),
    'arrow.down.right.and.arrow.up.left': S('M10.5 4.5v6h-6M10.5 10.5 4 4M13.5 19.5v-6h6M13.5 13.5 20 20', 2.3),
    'bell.fill': F('M12 2.4a6 6 0 0 0-6 6v4.3L4.2 15.9a.9.9 0 0 0 .8 1.3h14a.9.9 0 0 0 .8-1.3L18 12.7V8.4a6 6 0 0 0-6-6z') + F('M9.4 18.6h5.2a2.6 2.6 0 0 1-5.2 0z'),
    'bell.slash.fill': F('M12 2.4a6 6 0 0 0-6 6v4.3L4.2 15.9a.9.9 0 0 0 .8 1.3h14a.9.9 0 0 0 .8-1.3L18 12.7V8.4a6 6 0 0 0-6-6z', .45) + S('M3.5 3.5l17 17', 2.2),
    'person.fill': CF(12, 7.4, 4.2) + F('M4 20.3c0-4.1 3.6-7 8-7s8 2.9 8 7a1.2 1.2 0 0 1-1.2 1.2H5.2A1.2 1.2 0 0 1 4 20.3z'),
    'person.crop.circle.fill': troue(ROND, `<g fill="#000">${'<circle cx="12" cy="9.4" r="3.4"/>'}<path d="M5.8 18.4c1.3-2.3 3.5-3.6 6.2-3.6s4.9 1.3 6.2 3.6a8.2 8.2 0 0 1-12.4 0z"/></g>`),
    'bubble.left.and.bubble.right.fill': F('M2.8 4.6A2.6 2.6 0 0 1 5.4 2h8.2a2.6 2.6 0 0 1 2.6 2.6v5a2.6 2.6 0 0 1-2.6 2.6H8.2l-3.6 3v-3a2.6 2.6 0 0 1-1.8-2.5z') + F('M17.6 7.4h.9A2.6 2.6 0 0 1 21.1 10v5a2.6 2.6 0 0 1-1.8 2.5v3l-3.6-3H10.8a2.6 2.6 0 0 1-2.6-2.6V14h5.4a4 4 0 0 0 4-4z', .7),
    'crown.fill': F('M2.8 7.4l4.7 4.1L12 4.4l4.5 7.1 4.7-4.1-1.6 10.4H4.4z') + F('M4.6 19.2h14.8a.9.9 0 0 1 0 1.8H4.6a.9.9 0 0 1 0-1.8z'),
    'line.3.horizontal.decrease.circle.fill': troue(ROND, MS('M6.8 8.6h10.4M8.6 12h6.8M10.4 15.4h3.2', 2)),
    'line.3.horizontal.decrease': S('M4 7h16M7 12h10M10 17h4', 2.2),
    'paperplane.fill': F('M21.6 2.4 2.9 10.1a.7.7 0 0 0 0 1.3l6.5 2.4 2.4 6.5a.7.7 0 0 0 1.3 0z'),
    'pause.circle.fill': troue(ROND, MF('M8.7 7.6h2.1v8.8H8.7zM13.2 7.6h2.1v8.8h-2.1z')),
    'play.circle.fill': troue(ROND, MF('M9.6 7.4v9.2l7.2-4.6z')),
    'checkmark.circle.fill': troue(ROND, MS('M7.4 12.3l3.2 3.2 6-6.4', 2.4)),
    'checkmark.circle': CS(12, 12, 9.2, 1.9) + S('M7.6 12.3l3 3 5.8-6.2', 2.2),
    'xmark.circle.fill': troue(ROND, MS('M8.6 8.6l6.8 6.8M15.4 8.6l-6.8 6.8', 2.3)),
    'plus.circle.fill': troue(ROND, MS('M12 7.2v9.6M7.2 12h9.6', 2.3)),
    'minus.circle.fill': troue(ROND, MS('M7.2 12h9.6', 2.3)),
    'info.circle': CS(12, 12, 9.2, 1.9) + S('M12 11v6', 2.2) + CF(12, 7.7, 1.3),
    'info.circle.fill': troue(ROND, MS('M12 11v6', 2.3) + MC(12, 7.6, 1.4)),
    'questionmark.circle.fill': troue(ROND, MS('M9.4 9.4a2.7 2.7 0 0 1 5.3.7c0 1.9-2.7 2.2-2.7 4.1', 2.2) + MC(12, 17.2, 1.3)),
    'questionmark.circle': CS(12, 12, 9.2, 1.9) + S('M9.4 9.4a2.7 2.7 0 0 1 5.3.7c0 1.9-2.7 2.2-2.7 4.1', 2) + CF(12, 17.2, 1.2),
    'dollarsign.circle.fill': troue(ROND, MS('M15 8.6c-.6-1-1.7-1.5-3-1.5-1.7 0-2.9.9-2.9 2.2 0 3.1 6.1 1.7 6.1 4.9 0 1.4-1.4 2.4-3.2 2.4-1.4 0-2.6-.6-3.2-1.6M12 5.2v13.6', 1.9)),
    'eurosign.circle.fill': troue(ROND, MS('M15.6 8.2a4.6 4.6 0 1 0 0 7.6M6.8 10.8h6.4M6.8 13.2h6.4', 1.9)),
    'bitcoinsign.circle.fill': troue(ROND, MS('M9.2 7h4.3a2.3 2.3 0 0 1 0 4.6H9.2zM9.2 11.6h4.9a2.4 2.4 0 0 1 0 4.8H9.2V7M10.6 5.4V7M13 5.4V7M10.6 16.4V18M13 16.4V18', 1.7)),
    'wifi.exclamationmark': S('M2.5 9.2a14 14 0 0 1 14.8-3.1M5.6 12.6a9.2 9.2 0 0 1 9.2-2.4M8.8 16a4.6 4.6 0 0 1 4-1.2', 2.1) + S('M20 8.5v6', 2.4) + CF(20, 18.4, 1.3),
    'gearshape.fill': `<path fill-rule="evenodd" fill="currentColor" d="${engrenage}M12 8.6a3.4 3.4 0 1 0 0 6.8 3.4 3.4 0 0 0 0-6.8z"/>`,
    'gearshape': `<path fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" d="${engrenage}"/>` + CS(12, 12, 3.2, 1.8),
    'slider.horizontal.3': S('M4 6h9M17 6h3M4 12h3M11 12h9M4 18h11M19 18h1') + CS(15, 6, 2, 1.9) + CS(9, 12, 2, 1.9) + CS(17, 18, 2, 1.9),
    'lock.fill': F('M6.4 10.4h11.2a1.6 1.6 0 0 1 1.6 1.6v7.9a1.6 1.6 0 0 1-1.6 1.6H6.4a1.6 1.6 0 0 1-1.6-1.6V12a1.6 1.6 0 0 1 1.6-1.6z') + S('M8 10.4V7.6a4 4 0 0 1 8 0v2.8', 2.2),
    'lock.open.fill': F('M6.4 10.4h11.2a1.6 1.6 0 0 1 1.6 1.6v7.9a1.6 1.6 0 0 1-1.6 1.6H6.4a1.6 1.6 0 0 1-1.6-1.6V12a1.6 1.6 0 0 1 1.6-1.6z') + S('M8 10.4V7.6a4 4 0 0 1 7.6-1.8', 2.2),
    'key.fill': CF(8, 12, 5) + F('M12 10.8h9v2.6h-1.6v2.4h-2.4v-2.4H12z'),
    'envelope.fill': F('M3 6.2A1.8 1.8 0 0 1 4.8 4.4h14.4A1.8 1.8 0 0 1 21 6.2v.4l-9 5.6-9-5.6z') + F('M3 8.7l9 5.6 9-5.6v9.1a1.8 1.8 0 0 1-1.8 1.8H4.8A1.8 1.8 0 0 1 3 17.8z'),
    'trash.fill': F('M9.2 2.8h5.6l.9 1.6h4.1v2H4.2v-2h4.1z') + F('M5.4 7.8h13.2l-1 12.4a1.6 1.6 0 0 1-1.6 1.5H8a1.6 1.6 0 0 1-1.6-1.5z'),
    'star.fill': F('M12 2.6l2.9 6 6.5.8-4.8 4.5 1.2 6.5L12 17.3l-5.8 3.1 1.2-6.5-4.8-4.5 6.5-.8z'),
    'sparkles': F('M10 3l1.6 4.6L16 9.2l-4.4 1.6L10 15.4l-1.6-4.6L4 9.2l4.4-1.6zM18 13l.9 2.4 2.4.9-2.4.9L18 19.6l-.9-2.4-2.4-.9 2.4-.9z'),
    'flame.fill': F('M12 2.4c.6 3.3 4.2 4.9 5.6 8.2 1.7 4-1 9.2-5.6 9.2s-7.3-4-6-7.9c.6-1.8 1.9-3 2.4-4.5.9 1.6 1.3 2.8 1.3 4C11.6 9 11 5.5 12 2.4z'),
    'eye.fill': F('M12 5C6.8 5 3.2 9.2 2 12c1.2 2.8 4.8 7 10 7s8.8-4.2 10-7c-1.2-2.8-4.8-7-10-7z') + `<circle cx="12" cy="12" r="3.2" fill="#140c03"/>`,
    'eye.slash.fill': F('M12 5C6.8 5 3.2 9.2 2 12c1.2 2.8 4.8 7 10 7s8.8-4.2 10-7c-1.2-2.8-4.8-7-10-7z', .5) + S('M4 4l16 16', 2.2),
    'doc.text.fill': F('M6.2 2.5h7.6l5 5v12.3a1.7 1.7 0 0 1-1.7 1.7H6.2a1.7 1.7 0 0 1-1.7-1.7V4.2a1.7 1.7 0 0 1 1.7-1.7z') + `<path d="M8 12h8M8 15h8M8 18h5" stroke="#140c03" stroke-width="1.6" stroke-linecap="round"/>`,
    'book.fill': F('M3 5.2c2.8-1.2 5.8-1 8.2.6v14.4c-2.4-1.5-5.4-1.7-8.2-.6zM21 5.2c-2.8-1.2-5.8-1-8.2.6v14.4c2.4-1.5 5.4-1.7 8.2-.6z'),
    'banknote.fill': `<path fill-rule="evenodd" fill="currentColor" d="M2.5 6.5h19v11h-19zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z"/>`,
    'hourglass': S('M6.5 3h11M6.5 21h11M7.5 3c0 5 4.5 6 4.5 9s-4.5 4-4.5 9M16.5 3c0 5-4.5 6-4.5 9s4.5 4 4.5 9', 1.9),
    'gauge.with.dots.needle.33percent': S('M3.5 16a8.5 8.5 0 1 1 17 0', 2) + S('M12 16 8 10.5', 2.3) + CF(12, 16, 1.8),
    'newspaper.fill': F('M3 5.5A1.5 1.5 0 0 1 4.5 4h12A1.5 1.5 0 0 1 18 5.5V18a2 2 0 0 0 2 2H5a2 2 0 0 1-2-2z') + `<path d="M6 8h9M6 11h9M6 14h6" stroke="#140c03" stroke-width="1.6" stroke-linecap="round"/>` + S('M18 9h2.2a.8.8 0 0 1 .8.8V18a2 2 0 0 1-2 2', 1.8),
    'flag.fill': F('M5 3.2h1.8v18H5z') + F('M7.4 4h11.4l-2.6 4.4 2.6 4.4H7.4z'),
    'magnifyingglass': CS(10.5, 10.5, 6.5, 2.2) + S('M15.4 15.4 21 21', 2.6),
    'ellipsis': CF(5.5, 12, 1.8) + CF(12, 12, 1.8) + CF(18.5, 12, 1.8),
    'ellipsis.circle': CS(12, 12, 9.2, 1.9) + CF(7.8, 12, 1.4) + CF(12, 12, 1.4) + CF(16.2, 12, 1.4),
    'desktopcomputer': S('M3.5 4.5h17a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1h-17a1 1 0 0 1-1-1v-10a1 1 0 0 1 1-1zM9 21h6M12 16.5V21', 1.9),
    'server.rack': S('M4 3.5h16v7H4zM4 13.5h16v7H4z', 1.9) + CF(7.5, 7, 1.1) + CF(7.5, 17, 1.1),
    'link': S('M10 14a4 4 0 0 0 5.7 0l3.6-3.6a4 4 0 0 0-5.7-5.7l-1.1 1.1M14 10a4 4 0 0 0-5.7 0l-3.6 3.6a4 4 0 0 0 5.7 5.7l1.1-1.1', 2.1),
    'square.and.arrow.up': S('M12 3v12M7.5 7.5 12 3l4.5 4.5M5 11v8.5a1.5 1.5 0 0 0 1.5 1.5h11a1.5 1.5 0 0 0 1.5-1.5V11', 2.1),
    'hand.raised.fill': F('M8 4.6a1.3 1.3 0 0 1 2.6 0V11h.6V3.2a1.3 1.3 0 0 1 2.6 0V11h.6V4.4a1.3 1.3 0 0 1 2.6 0V12h.5V7.6a1.3 1.3 0 0 1 2.6 0v7.4c0 4-2.9 7-6.8 7-3.3 0-5-1.5-6.6-4.6L4.9 13.2a1.3 1.3 0 0 1 2.2-1.3L8 13.5z'),
    'list.bullet': CF(5, 6.5, 1.5) + CF(5, 12, 1.5) + CF(5, 17.5, 1.5) + S('M9.5 6.5H20M9.5 12H20M9.5 17.5H20'),
    'moon.fill': F('M20.5 14.5A8.7 8.7 0 0 1 9.5 3.5a8.7 8.7 0 1 0 11 11z'),
    'sun.max.fill': CF(12, 12, 4.4) + S('M12 2.5v2.2M12 19.3v2.2M2.5 12h2.2M19.3 12h2.2M5.3 5.3l1.6 1.6M17.1 17.1l1.6 1.6M5.3 18.7l1.6-1.6M17.1 6.9l1.6-1.6', 2.1),
    'wrench.and.screwdriver.fill': F('M14.8 3.2a4.6 4.6 0 0 0-4.3 6.2L3.4 16.5a1.9 1.9 0 0 0 2.7 2.7l7.1-7.1a4.6 4.6 0 0 0 6.2-4.3l-2.6 2.6-2.8-.7-.7-2.8 2.6-2.6c-.4-.1-.7-.1-1.1-.1z'),
    'rectangle.portrait.and.arrow.right': S('M13.5 4.5v-1h-8a1 1 0 0 0-1 1v15a1 1 0 0 0 1 1h8v-1M10 12h11M17.5 8.5 21 12l-3.5 3.5', 2),
    'circle': CS(12, 12, 9, 1.9),
    'circle.fill': CF(12, 12, 9),
    'square.grid.2x2.fill': F('M3.5 5a1.5 1.5 0 0 1 1.5-1.5h4A1.5 1.5 0 0 1 10.5 5v4A1.5 1.5 0 0 1 9 10.5H5A1.5 1.5 0 0 1 3.5 9zM13.5 5A1.5 1.5 0 0 1 15 3.5h4A1.5 1.5 0 0 1 20.5 5v4a1.5 1.5 0 0 1-1.5 1.5h-4A1.5 1.5 0 0 1 13.5 9zM3.5 15A1.5 1.5 0 0 1 5 13.5h4a1.5 1.5 0 0 1 1.5 1.5v4A1.5 1.5 0 0 1 9 20.5H5A1.5 1.5 0 0 1 3.5 19zM13.5 15a1.5 1.5 0 0 1 1.5-1.5h4a1.5 1.5 0 0 1 1.5 1.5v4a1.5 1.5 0 0 1-1.5 1.5h-4a1.5 1.5 0 0 1-1.5-1.5z'),
    'percent': S('M18.5 5.5l-13 13', 2.2) + CS(7, 7, 2.4, 2) + CS(17, 17, 2.4, 2),
    'antenna.radiowaves.left.and.right': S('M12 11v10M8.5 7.5a5 5 0 0 0 0 7M15.5 7.5a5 5 0 0 1 0 7M5.5 4.5a9.3 9.3 0 0 0 0 13M18.5 4.5a9.3 9.3 0 0 1 0 13', 1.9) + CF(12, 11, 1.8),
    'waveform.path.ecg': S('M2.5 12h4l2-5 3.5 10 3-8 1.8 3h4.7', 2.1),
    'brain.head.profile': S('M9 21v-3.2H7a2 2 0 0 1-2-2v-2.3l-1.7-.6 1.8-3.3A7.6 7.6 0 0 1 12.8 3a7.6 7.6 0 0 1 4.7 13.4V21', 1.9),
    'hammer.fill': F('M13.4 3.2 9.6 7l1.6 1.6-7.6 7.6a1.6 1.6 0 0 0 2.3 2.3l7.6-7.6 1.6 1.6 3.8-3.8-1.4-1.4.8-.8-2.6-2.6-.8.8z'),
    'iphone': S('M8 2.5h8a1.8 1.8 0 0 1 1.8 1.8v15.4A1.8 1.8 0 0 1 16 21.5H8a1.8 1.8 0 0 1-1.8-1.8V4.3A1.8 1.8 0 0 1 8 2.5zM10.5 18.5h3', 1.9),
  };
  const icCache = {};
  BG.icone = function (nom, taille) {
    let def = ICONES[nom];
    if (def == null) {
      const base = String(nom || '').replace(/\.fill$/, '');
      def = ICONES[base] || ICONES[base + '.fill'] || (String(nom).indexOf('circle') >= 0 ? ICONES['circle.fill'] : ICONES['circle']);
      if (!icCache['!' + nom]) { icCache['!' + nom] = 1; console.warn('[BG] icône inconnue :', nom); }
    }
    const corps = typeof def === 'function' ? def() : def;
    const st = taille ? ` style="font-size:${typeof taille === 'number' ? taille + 'px' : taille}"` : '';
    return `<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"${st}>${corps}</svg>`;
  };
  BG.icones = Object.keys(ICONES);

  /* ===================== Composants ===================== */
  function enChaine(e) { e.toString = function () { return this.outerHTML; }; return e; }
  function mettre(cible, contenu) {
    if (contenu == null) return;
    if (Array.isArray(contenu)) contenu.forEach(c => mettre(cible, c));
    else if (contenu instanceof Node) cible.appendChild(contenu);
    else cible.insertAdjacentHTML('beforeend', String(contenu));
  }
  BG.mettre = mettre;
  const clic = (e, fn) => { if (typeof fn === 'function') e.addEventListener('click', ev => fn(ev, e)); };

  const tickers = new Set();
  setInterval(() => {
    tickers.forEach(f => { if (!f.el.isConnected) { if (++f.perdu > 5) tickers.delete(f); return; } f.perdu = 0; f.maj(); });
  }, 1000);
  BG.chaqueSeconde = function (elem, maj) { const f = { el: elem, maj, perdu: 0 }; tickers.add(f); maj(); return () => tickers.delete(f); };

  BG.ui = {
    icone: (n, t) => BG.icone(n, t),
    verre(html, rayon) {
      const e = el('div', 'verre');
      if (rayon != null) e.style.setProperty('--r', rayon + 'px');
      mettre(e, html);
      return enChaine(e);
    },
    carte(html, padding) {
      const e = el('div', 'verre carte');
      if (padding != null) e.style.setProperty('--p', padding + 'px');
      mettre(e, html);
      return enChaine(e);
    },
    etiquette(t) { return enChaine(el('div', 'etiquette', esc(t))); },
    titreSection(icone, titre, action) {
      const e = el('div', 'titre-section', `<span class="rond-ic">${BG.icone(icone)}</span><span class="titre">${esc(titre)}</span>`);
      if (action) {
        if (action instanceof Node) e.appendChild(action);
        else {
          const b = el('button', 'action', esc(action.texte || action.titre || ''));
          clic(b, action.fn || action.onclick || action.action);
          e.appendChild(b);
        }
      }
      return enChaine(e);
    },
    boutonOr(texte, o) {
      o = o || {};
      const b = el('button', 'bouton-or' + (o.danger ? ' danger' : ''), `${o.icone ? BG.icone(o.icone) : ''}<span>${esc(texte)}</span>`);
      b.type = 'button';
      clic(b, o.onclick || o.action || o.fn);
      return enChaine(b);
    },
    boutonVerre(texte, o) {
      o = o || {};
      const b = el('button', 'bouton-verre', `${o.icone ? BG.icone(o.icone) : ''}<span>${esc(texte)}</span>`);
      if (o.teinte) b.style.background = `color-mix(in srgb, ${o.teinte} 85%, transparent)`;
      clic(b, o.onclick || o.action || o.fn);
      return enChaine(b);
    },
    puce(t, choisi, onclick) {
      const b = el('button', 'puce' + (choisi ? ' choisi' : ''), esc(t));
      b.type = 'button';
      clic(b, typeof onclick === 'function' ? onclick : onclick && onclick.onclick);
      return enChaine(b);
    },
    pucePetite(t, choisi, o) {
      o = o || {};
      const b = el('button', 'puce-petite' + (choisi ? ' choisi' : ''), `${o.icone ? BG.icone(o.icone) : ''}<span>${esc(t)}</span>`);
      b.type = 'button';
      clic(b, o.onclick || o.fn);
      return enChaine(b);
    },
    pastille(couleur, pulse) {
      const e = el('span', 'pastille' + (pulse ? ' pulse' : ''));
      e.style.setProperty('--c', couleur || 'var(--vert)');
      return enChaine(e);
    },
    /* Arc (jauge) : 76 % d'un cercle, ouverture en bas. Renvoie un élément avec .maj(valeur, couleur). */
    arc(valeur, o) {
      o = o || {};
      const T = o.taille || 124, ep = o.epaisseur || 9, r = (T - ep) / 2, C = 2 * Math.PI * r, L = C * 0.76;
      const id = 'arcg' + Math.random().toString(36).slice(2, 8);
      const e = el('div', 'arc');
      e.style.width = e.style.height = T + 'px';
      e.innerHTML = `<svg viewBox="0 0 ${T} ${T}" width="${T}" height="${T}">
        <defs><linearGradient id="${id}" x1="0" x2="1" y1="0" y2="0"><stop offset="0" class="s0"/><stop offset="1" class="s1"/></linearGradient>
        <filter id="${id}f" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="3" result="b"/><feFlood class="fl" flood-opacity=".7"/><feComposite in2="b" operator="in"/><feMerge><feMergeNode/><feMergeNode in="SourceGraphic"/></feMerge></filter></defs>
        <circle cx="${T / 2}" cy="${T / 2}" r="${r}" fill="none" stroke="rgba(255,255,255,.09)" stroke-width="${ep}" stroke-linecap="round"
          stroke-dasharray="${L} ${C}" transform="rotate(133.2 ${T / 2} ${T / 2})"/>
        <circle class="remplissage" cx="${T / 2}" cy="${T / 2}" r="${r}" fill="none" stroke="url(#${id})" stroke-width="${ep}" stroke-linecap="round"
          stroke-dasharray="0 ${C}" transform="rotate(133.2 ${T / 2} ${T / 2})" filter="url(#${id}f)"/></svg><div class="centre-arc"></div>`;
      const rem = e.querySelector('.remplissage'), s0 = e.querySelector('.s0'), s1 = e.querySelector('.s1'), fl = e.querySelector('.fl');
      e.centre = e.querySelector('.centre-arc');
      mettre(e.centre, o.contenu);
      let pret = false, vu = [valeur, o.couleur];
      e.maj = function (v, couleur) {
        vu = [v, couleur];
        if (!pret) return;
        v = Math.max(0, Math.min(1, +v || 0));
        const c = couleur || '#30D159';
        s0.setAttribute('stop-color', c); s0.setAttribute('stop-opacity', '.7');
        s1.setAttribute('stop-color', c); fl.setAttribute('flood-color', c);
        rem.setAttribute('stroke-dasharray', `${Math.max(L * v, v > 0 ? 0.01 : 0)} ${C}`);
        rem.style.opacity = v > 0 ? 1 : 0;
      };
      requestAnimationFrame(() => requestAnimationFrame(() => setTimeout(() => { pret = true; e.maj(vu[0], vu[1]); }, reduit() ? 0 : 200)));
      return enChaine(e);
    },
    /* Courbe vivante : tracé animé, aire dégradée, point pulsant à la fin. Garde son état sur le canvas. */
    courbeVivante(canvas, points, o) {
      o = o || {};
      if (!canvas) { canvas = document.createElement('canvas'); canvas.style.width = '100%'; canvas.style.height = (o.hauteur || 120) + 'px'; canvas.style.display = 'block'; }
      const pts = (points || []).map(Number).filter(x => isFinite(x));
      const st = canvas._cv || (canvas._cv = { debut: 0, duree: 1400, pts: [], boucle: false });
      const change = st.pts.length !== pts.length;
      const premier = !st.pts.length;
      st.pts = pts;
      if (change) { st.debut = performance.now(); st.duree = premier ? 1400 : 1000; }
      if (reduit()) st.debut = -1e9;
      if (!st.boucle) {
        st.boucle = true;
        let perdu = 0;
        const tour = now => {
          if (!canvas.isConnected) { if (++perdu > 120) { st.boucle = false; return; } }
          else { perdu = 0; dessinerCourbe(canvas, st, now); }
          requestAnimationFrame(tour);
        };
        requestAnimationFrame(tour);
      }
      return canvas;
    },
    montant(v, o) {
      o = o || {};
      const e = el('span', 'montant' + (o.brillance ? ' brillance-texte' : ''));
      e.style.fontSize = (o.taille || 20) + 'px';
      if (o.couleur) { if (o.brillance) e.style.setProperty('--fond-texte', `linear-gradient(${o.couleur},${o.couleur})`); else e.style.color = o.couleur; }
      const texte = x => BG.fmt.argent(x, { signe: o.signe, dec: o.dec, devise: o.devise });
      e.textContent = texte(v);
      if (o.cle && isFinite(v)) {   // les chiffres « roulent » depuis la dernière valeur affichée
        const avant = montantsVus.get(o.cle);
        montantsVus.set(o.cle, v);
        if (avant != null && avant !== v && !reduit()) {
          const t0 = performance.now(), D = 700;
          e.textContent = texte(avant);
          const pas = now => {
            const k = Math.min(1, (now - t0) / D), q = 1 - Math.pow(1 - k, 3);
            e.textContent = texte(avant + (v - avant) * q);
            if (k < 1) requestAnimationFrame(pas);
          };
          requestAnimationFrame(pas);
        }
      }
      return enChaine(e);
    },
    chargement(texte) {
      return enChaine(el('div', 'chargement', `<div class="piece-au">Au</div><div class="subheadline doux">${esc(texte || 'Connexion au robot…')}</div>`));
    },
    radar() { return enChaine(el('div', 'radar', '<i></i><i></i><i></i><div class="balai"></div><div class="centre"></div><div class="cible"></div>')); },
    /* Compte à rebours vers un horodatage (secondes). compact : texte seul ; sinon la carte complète de l'iPhone. */
    compteARebours(t, o) {
      o = o || {};
      if (o.compact) {
        const e = el('span', 'rebours num');
        BG.chaqueSeconde(e, () => {
          if (!t) { e.textContent = '—'; return; }
          const r = t - Date.now() / 1000;
          e.textContent = r <= 0 ? 'en cours' : BG.fmt.duree(r);
        });
        return enChaine(e);
      }
      const e = el('div', 'rebours-carte');
      e.style.cssText = 'display:flex;align-items:center;gap:12px;padding:12px;border-radius:16px;background:rgba(255,255,255,.07)';
      e.innerHTML = `<span class="or" style="font-size:20px">${BG.icone('timer')}</span><div style="min-width:0"><div class="l1"></div><div class="l2 caption doux"></div></div>`;
      const l1 = e.querySelector('.l1'), l2 = e.querySelector('.l2');
      BG.chaqueSeconde(e, () => {
        if (!t) { l1.className = 'l1 subheadline doux'; l1.style.fontWeight = 600; l1.textContent = 'Calcul de la prochaine analyse…'; l2.textContent = ''; return; }
        const r = t - Date.now() / 1000;
        l1.className = 'l1 subheadline mono'; l1.style.fontWeight = 700;
        if (r <= 0) { l1.textContent = 'Analyse en cours…'; l2.textContent = 'Le marché vient de clôturer une bougie (ou il est fermé).'; }
        else { l1.textContent = 'Prochaine analyse dans ' + BG.fmt.duree(r); l2.textContent = 'à ' + BG.fmt.heure(t, 'HH:mm') + ' · le robot n\'entre que si le signal est confirmé'; }
      });
      return enChaine(e);
    },
  };
  const montantsVus = new Map();

  function dessinerCourbe(cv, st, now) {
    const dpr = window.devicePixelRatio || 1;
    const W = cv.clientWidth, H = cv.clientHeight;
    if (!W || !H) return;
    if (cv.width !== Math.round(W * dpr) || cv.height !== Math.round(H * dpr)) { cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr); }
    const g = cv.getContext('2d');
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    g.clearRect(0, 0, W, H);
    const p = st.pts;
    if (p.length < 2) return;
    let mn = Math.min(...p), mx = Math.max(...p);
    if (mx - mn < 1e-9) { mn -= 1; mx += 1; }
    const m = 7, padD = 14;
    const X = i => 4 + (W - 4 - padD) * i / (p.length - 1);
    const Y = v => m + (H - 2 * m) * (1 - (v - mn) / (mx - mn));
    const coul = p[p.length - 1] >= p[0] ? [48, 209, 89] : [255, 69, 59];
    const rgba = a => `rgba(${coul[0]},${coul[1]},${coul[2]},${a})`;
    const k = Math.min(1, Math.max(0, (now - st.debut) / st.duree));
    const trim = k < .5 ? 2 * k * k : 1 - Math.pow(-2 * k + 2, 2) / 2;
    // chemin lissé (quadratiques par points milieu)
    const chemin = () => {
      g.beginPath(); g.moveTo(X(0), Y(p[0]));
      for (let i = 1; i < p.length; i++) {
        const xm = (X(i - 1) + X(i)) / 2, ym = (Y(p[i - 1]) + Y(p[i])) / 2;
        g.quadraticCurveTo(X(i - 1), Y(p[i - 1]), xm, ym);
      }
      g.lineTo(X(p.length - 1), Y(p[p.length - 1]));
    };
    const xFin = X(0) + (X(p.length - 1) - X(0)) * trim;
    g.save();
    g.beginPath(); g.rect(0, 0, xFin + 1, H); g.clip();
    chemin(); g.lineTo(X(p.length - 1), H); g.lineTo(X(0), H); g.closePath();
    const gr = g.createLinearGradient(0, 0, 0, H); gr.addColorStop(0, rgba(.38)); gr.addColorStop(1, rgba(0));
    g.fillStyle = gr; g.fill();
    chemin();
    g.lineWidth = 2.6; g.lineCap = 'round'; g.lineJoin = 'round'; g.strokeStyle = rgba(1);
    g.shadowColor = rgba(.8); g.shadowBlur = 12; g.stroke();
    g.restore();
    if (trim >= 1) {
      const x = X(p.length - 1), y = Y(p[p.length - 1]);
      const ph = reduit() ? 0 : ((now % 1400) / 1400);
      const q = 1 - Math.pow(1 - ph, 2);
      g.beginPath(); g.arc(x, y, (8 + 18 * q) / 2, 0, Math.PI * 2); g.fillStyle = rgba(.5 * (1 - q)); g.fill();
      g.beginPath(); g.arc(x, y, 4, 0, Math.PI * 2); g.fillStyle = rgba(1); g.shadowColor = rgba(1); g.shadowBlur = 12; g.fill(); g.shadowBlur = 0;
    }
  }

  /* ===================== Toast ===================== */
  let toastEl = null, toastT = null;
  BG.toast = function (texte) {
    if (!texte) return;
    if (!toastEl) {
      toastEl = el('div', 'toast');
      toastEl.setAttribute('role', 'status');
      toastEl.addEventListener('click', () => cacherToast());
      document.body.appendChild(toastEl);
    }
    toastEl.innerHTML = `<span class="disque">${BG.icone('paperplane.fill')}</span><span class="txt"></span>`;
    toastEl.querySelector('.txt').textContent = texte;
    toastEl.classList.remove('visible');
    void toastEl.offsetWidth;
    toastEl.classList.add('visible');
    clearTimeout(toastT);
    toastT = setTimeout(cacherToast, 6000);
  };
  function cacherToast() { if (toastEl) toastEl.classList.remove('visible'); }

  /* ===================== Feuilles ===================== */
  const pileFeuilles = [];
  BG.feuille = function (o) {
    o = o || {};
    const fond = el('div', 'feuille-fond');
    const f = el('div', 'feuille' + (o.large ? ' large' : '') + (o.compacte ? ' compacte' : ''));
    f.setAttribute('role', 'dialog'); f.setAttribute('aria-modal', 'true');
    f.innerHTML = `<div class="poignee"></div><div class="feuille-barre"><button class="bouton-retour" type="button">${BG.icone('chevron.left')}<span>Retour</span></button><div class="titre-barre"></div><button class="bouton-x" type="button" aria-label="Fermer"><span>${BG.icone('xmark')}</span></button></div><div class="feuille-pages"></div>`;
    fond.appendChild(f);
    document.body.appendChild(fond);
    const pages = f.querySelector('.feuille-pages'), retour = f.querySelector('.bouton-retour'), titreBarre = f.querySelector('.titre-barre');
    const obj = { el: null, fond, racine: f, pages: [], ferme: false };
    obj.fermer = function () {
      if (obj.ferme) return; obj.ferme = true;
      const i = pileFeuilles.indexOf(obj); if (i >= 0) pileFeuilles.splice(i, 1);
      fond.classList.remove('visible');
      setTimeout(() => fond.remove(), 450);
      if (typeof o.surFermer === 'function') { try { o.surFermer(); } catch (e) { console.error(e); } }
    };
    obj.retour = function () {
      if (obj.pages.length < 2) return;
      const p = obj.pages.pop(), dessous = obj.pages[obj.pages.length - 1];
      p.el.classList.add('entre');
      dessous.el.classList.remove('dessous');
      setTimeout(() => p.el.remove(), 420);
      majBarre();
      if (typeof p.surRetour === 'function') p.surRetour();
    };
    function majBarre() {
      const n = obj.pages.length;
      retour.classList.toggle('visible', n > 1);
      const haut = obj.pages[n - 1];
      titreBarre.textContent = haut && haut.titre || '';
      titreBarre.classList.toggle('visible', !!(haut && haut.el.scrollTop > 40));
    }
    obj._ajouterPage = function (titre, contenu, anime) {
      const p = el('div', 'feuille-page' + (anime ? ' entre' : ''));
      if (titre) { const h = el('h2', 'titre-page brillance-texte'); h.textContent = titre; p.appendChild(h); }
      const corps = el('div', 'corps-page'); corps.style.cssText = 'display:flex;flex-direction:column;gap:14px;min-width:0';
      p.appendChild(corps);
      mettre(corps, contenu);
      pages.appendChild(p);
      const page = { el: p, corps, titre };
      p.addEventListener('scroll', () => titreBarre.classList.toggle('visible', obj.pages[obj.pages.length - 1] === page && p.scrollTop > 40), { passive: true });
      if (obj.pages.length) obj.pages[obj.pages.length - 1].el.classList.add('dessous');
      obj.pages.push(page);
      if (anime) requestAnimationFrame(() => requestAnimationFrame(() => p.classList.remove('entre')));
      majBarre();
      return page;
    };
    const premiere = obj._ajouterPage(o.titre, o.contenu, false);
    obj.el = premiere.corps;
    obj.page = premiere;
    retour.addEventListener('click', obj.retour);
    f.querySelector('.bouton-x').addEventListener('click', obj.fermer);
    fond.addEventListener('mousedown', ev => { if (ev.target === fond) obj.fermer(); });
    // Glisser la poignée vers le bas ferme (comme sur l'iPhone)
    const poignee = f.querySelector('.poignee');
    poignee.style.cursor = 'grab';
    poignee.addEventListener('pointerdown', ev => {
      const y0 = ev.clientY; poignee.setPointerCapture(ev.pointerId);
      const bouge = e2 => { const dy = Math.max(0, e2.clientY - y0); f.style.transition = 'none'; f.style.transform = `translateY(${dy}px)`; };
      const fin = e2 => {
        poignee.removeEventListener('pointermove', bouge); poignee.removeEventListener('pointerup', fin);
        f.style.transition = ''; f.style.transform = '';
        if (e2.clientY - y0 > 120) obj.fermer();
      };
      poignee.addEventListener('pointermove', bouge); poignee.addEventListener('pointerup', fin);
    });
    pileFeuilles.push(obj);
    requestAnimationFrame(() => requestAnimationFrame(() => fond.classList.add('visible')));
    return obj;
  };
  BG.page = function (feuille, o) {
    o = o || {};
    if (!feuille || !feuille._ajouterPage) return BG.feuille(o);
    const p = feuille._ajouterPage(o.titre, o.contenu, !reduit());
    if (o.surRetour) p.surRetour = o.surRetour;
    return { el: p.corps, retour: feuille.retour, fermer: feuille.fermer, feuille };
  };

  /* ===================== Confirmation ===================== */
  const pileConfirm = [];
  BG.confirmer = function (o) {
    o = o || {};
    return new Promise(resoudre => {
      const fond = el('div', 'confirm-fond');
      const boite = el('div', 'verre confirm');
      boite.setAttribute('role', 'alertdialog');
      boite.innerHTML = `<div class="titre"></div>${o.message ? '<div class="message"></div>' : ''}<div class="boutons"></div>`;
      boite.querySelector('.titre').textContent = o.titre || 'Confirmer ?';
      if (o.message) boite.querySelector('.message').textContent = o.message;
      const ok = BG.ui.boutonOr(o.bouton || 'Confirmer', { danger: !!o.danger });
      const non = el('button', 'annuler', esc(o.annuler || 'Annuler'));
      boite.querySelector('.boutons').append(ok, non);
      fond.appendChild(boite);
      document.body.appendChild(fond);
      const entree = { fin };
      pileConfirm.push(entree);
      function fin(v) {
        const i = pileConfirm.indexOf(entree); if (i >= 0) pileConfirm.splice(i, 1);
        fond.classList.remove('visible'); setTimeout(() => fond.remove(), 300); resoudre(v);
      }
      ok.addEventListener('click', () => fin(true));
      non.addEventListener('click', () => fin(false));
      fond.addEventListener('mousedown', ev => { if (ev.target === fond) fin(false); });
      requestAnimationFrame(() => requestAnimationFrame(() => { fond.classList.add('visible'); }));
    });
  };

  document.addEventListener('keydown', ev => {
    if (ev.key !== 'Escape') return;
    if (pileConfirm.length) { pileConfirm[pileConfirm.length - 1].fin(false); return; }
    if (pileFeuilles.length) { const f = pileFeuilles[pileFeuilles.length - 1]; if (f.pages.length > 1) f.retour(); else f.fermer(); return; }
    if (menuOuvert) basculerMenu(false);
  });

  /* ===================== Fête ===================== */
  let feteVisible = false;
  BG.feter = function (total, detail) {
    if (feteVisible) return;
    feteVisible = true;
    const f = el('div', 'fete');
    if (!reduit()) {
      for (let i = 0; i < 34; i++) {
        const t = 22 + Math.random() * 18;
        const p = el('div', 'piece', BG.icone('dollarsign.circle.fill'));
        p.style.cssText = `left:calc(${4 + Math.random() * 92}% - ${t / 2}px);font-size:${t}px;--d:${1.4 + Math.random()}s;--delai:${0.05 + Math.random() * 0.9}s;--tours:${360 * (1 + Math.floor(Math.random() * 4))}deg`;
        f.appendChild(p);
      }
    }
    const c = el('div', 'carte-fete', `<div class="a">Trade gagnant</div><div class="b">${esc(BG.fmt.argent(total, { signe: true }))}</div><div class="c">${esc(detail || 'Or')}</div>`);
    f.appendChild(c);
    document.body.appendChild(f);
    setTimeout(() => { f.classList.add('fin'); setTimeout(() => { f.remove(); feteVisible = false; }, 450); }, 3800);
  };
  function verifierFete(e) {
    const tr = (e && e.trades) || [];
    let max = 0;
    tr.forEach(x => { if (typeof x.t === 'number' && x.t > max) max = x.t; });
    if (!max) return;
    const cle = 'fete_dernier_t' + (e.marche && e.marche !== 'or' ? '_' + e.marche : '');
    const brut = localStorage.getItem(cle);
    if (brut == null) { localStorage.setItem(cle, String(max)); return; }
    const vu = +brut || 0;
    if (max <= vu) return;
    localStorage.setItem(cle, String(max));
    const neufs = tr.filter(x => typeof x.t === 'number' && x.t > vu);
    const total = neufs.reduce((s, x) => s + (+x.pnl || 0), 0);
    if (total > 0 && !feteVisible) {
      const nom = (neufs[0] && neufs[0].nom) || 'Or';
      const tac = [...new Set(neufs.map(x => x.tactique).filter(Boolean))].sort();
      BG.feter(total, tac.length ? nom + ' · ' + tac.join(' · ') : nom);
    }
  }

  /* ===================== Fond vivant (canvas) ===================== */
  function fondVivant() {
    const cv = el('canvas'); cv.id = 'fond';
    document.body.insertBefore(cv, document.body.firstChild);
    const g = cv.getContext('2d');
    const graines = Array.from({ length: 46 }, () => ({ x: Math.random(), v: 0.010 + Math.random() * 0.025, t: 1 + Math.random() * 2.2, ph: Math.random() * 6.28 }));
    let W = 0, H = 0, dpr = 1;
    function taille() {
      dpr = Math.min(window.devicePixelRatio || 1, 2);
      W = window.innerWidth; H = window.innerHeight;
      cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr);
    }
    function halo(x, y, rayon, flou, coul, op) {
      const R = rayon + flou;
      const gr = g.createRadialGradient(x, y, 0, x, y, R);
      gr.addColorStop(0, `rgba(${coul},${op})`);
      gr.addColorStop(rayon / R * 0.55, `rgba(${coul},${op * 0.8})`);
      gr.addColorStop(1, `rgba(${coul},0)`);
      g.fillStyle = gr; g.fillRect(x - R, y - R, 2 * R, 2 * R);
    }
    function dessiner(t, fixe) {
      g.setTransform(dpr, 0, 0, dpr, 0, 0);
      g.globalCompositeOperation = 'source-over';
      g.fillStyle = '#0F0A04'; g.fillRect(0, 0, W, H);
      const cx = W / 2, cy = H / 2;
      const rg = g.createRadialGradient(W * .5, H * 1.25, 0, W * .5, H * 1.25, 820);
      rg.addColorStop(0, 'rgba(255,204,102,.85)'); rg.addColorStop(.22, 'rgba(219,128,26,.75)');
      rg.addColorStop(.48, 'rgba(107,54,10,.70)'); rg.addColorStop(1, 'rgba(15,10,4,1)');
      g.fillStyle = rg; g.fillRect(0, 0, W, H);
      if (fixe) {
        halo(cx - 120, cy - 260, 190, 110, '219,140,26', .35);
      } else {
        halo(cx - 130 + 70 * Math.sin(t / 9), cy - 280 + 60 * Math.cos(t / 11), 200, 110, '255,168,41', .38);
        halo(cx + 150 + 50 * Math.cos(t / 13), cy + 160 + 80 * Math.sin(t / 10), 180, 100, '179,97,13', .40);
        g.globalCompositeOperation = 'lighter';
        for (const s of graines) {
          const y = 1 - (((t * s.v + s.ph) % 1.2) / 1.2);
          const x = s.x + 0.03 * Math.sin(t / 3 + s.ph);
          const ec = 0.35 + 0.65 * (0.5 + 0.5 * Math.sin(2.2 * t + 3 * s.ph));
          const px = x * W, py = y * H;
          if (s.t > 2.6) { g.beginPath(); g.arc(px, py, s.t / 2 + 3, 0, Math.PI * 2); g.fillStyle = `rgba(255,199,74,${0.10 * ec})`; g.fill(); }
          g.beginPath(); g.arc(px, py, s.t / 2, 0, Math.PI * 2); g.fillStyle = `rgba(255,217,128,${0.55 * ec})`; g.fill();
        }
        g.globalCompositeOperation = 'source-over';
      }
      const R = Math.max(700, Math.hypot(W, H) / 2);
      const vg = g.createRadialGradient(cx, cy, 240, cx, cy, R);
      vg.addColorStop(0, 'rgba(0,0,0,0)'); vg.addColorStop(Math.min(1, 700 / R), 'rgba(0,0,0,.55)'); vg.addColorStop(1, 'rgba(0,0,0,.55)');
      g.fillStyle = vg; g.fillRect(0, 0, W, H);
    }
    taille();
    window.addEventListener('resize', () => { taille(); if (reduit()) dessiner(0, true); });
    if (reduit()) { dessiner(0, true); return; }
    let dernier = 0;
    const t0 = performance.now();
    const boucle = now => {
      if (!document.hidden && now - dernier > 33) { dernier = now; dessiner((now - t0) / 1000, false); }
      requestAnimationFrame(boucle);
    };
    requestAnimationFrame(boucle);
  }

  /* ===================== Lancement ===================== */
  function lancement() {
    const l = el('div', 'lancement', `<div class="fond-or"></div><div class="bloc-au">Au</div><div class="voile"></div>
      <div class="bas"><div class="nom">BILLY <b>GOLD</b></div><div class="slogan">Ton or, piloté au millimètre.</div></div>`);
    document.body.appendChild(l);
    let fini = false;
    const fin = () => { if (fini) return; fini = true; l.classList.add('sort'); setTimeout(() => l.remove(), 600); };
    l.addEventListener('click', fin);
    setTimeout(fin, 2200);
  }

  /* ===================== Navigation, en-tête, barre ===================== */
  const sections = {};
  let courant = null, racine = null, barre = null, pilule = null, menuOuvert = false, menu = null, voile = null, central = null;
  let pret = false;

  BG.enregistrerEspace = function (id, def) {
    BG.espaces[id] = Object.assign({}, DEFAUT_ESPACES[id] || {}, def || {});
    if (pret && sections[id]) {
      sections[id].sale = true;
      majOnglets();
      if (courant === id) rendreEspace(id, true);
    }
  };

  function defEspace(id) { return BG.espaces[id] || DEFAUT_ESPACES[id] || { titre: id }; }
  function texteDe(v) { return typeof v === 'function' ? v(BG.etat) : v; }

  function construireSection(id) {
    const s = el('section', 'espace');
    s.hidden = true;
    s.dataset.espace = id;
    s.innerHTML = `<div class="ecran"><header class="entete appar" style="--rang:0">
        <div class="ligne1">
          <div class="menu-comptes"><span class="emoji">🥇</span><span style="min-width:0;display:flex;flex-direction:column"><span class="nom">Or</span><span class="sous">compte démo</span></span></div>
          <span class="espaceur"></span>
          <span class="etat-puce" style="--c:var(--doux)"><span class="pastille"></span><span class="t">Connexion…</span></span>
          <button class="avatar incline" type="button" aria-label="Profil et réglages">B</button>
        </div>
        <div><h1 class="titre-espace brillance-texte"></h1><div class="sous-titre-espace"></div></div>
        <div class="badge-reel cache">${BG.icone('exclamationmark.triangle.fill')}<span>COMPTE RÉEL · argent réel</span></div>
      </header><div class="contenu-espace"></div></div>`;
    s.querySelector('.avatar').addEventListener('click', () => {
      if (typeof BG.ouvrirReglages === 'function') BG.ouvrirReglages();
      else BG.toast('Les réglages arrivent bientôt.');
    });
    racine.querySelector('#espaces').appendChild(s);
    sections[id] = { el: s, contenu: s.querySelector('.contenu-espace'), sale: true, tDeja: null };
  }

  function majEntete(id) {
    const s = sections[id]; if (!s) return;
    const e = BG.etat, d = defEspace(id);
    const q = sel => s.el.querySelector(sel);
    const reel = estReel();
    const btc = BG.estBTC();
    q('.menu-comptes .emoji').textContent = btc ? '₿' : '🥇';
    q('.menu-comptes .nom').textContent = btc ? 'Bitcoin' : 'Or';
    const sous = q('.menu-comptes .sous');
    sous.textContent = 'compte ' + BG.motCompte();
    sous.classList.toggle('reel', reel);
    const ok = !!(e && e.connecte === true);
    const actif = !!(BG.reglages && BG.reglages.actif);
    const c = !e ? 'var(--doux)' : (!ok ? 'var(--rouge)' : (actif ? 'var(--vert)' : 'var(--orange)'));
    const t = !e ? 'Connexion…' : (!ok ? 'Injoignable' : (actif ? 'Actif' : 'En pause'));
    const puce = q('.etat-puce');
    puce.style.setProperty('--c', c);
    const past = puce.querySelector('.pastille');
    past.style.setProperty('--c', c); past.classList.toggle('pulse', ok);
    puce.querySelector('.t').textContent = t;
    const lettre = (e && e.mt5 && e.mt5.login) ? String(e.mt5.login).charAt(0) : 'B';
    q('.avatar').textContent = /[0-9]/.test(lettre) ? 'B' : lettre.toUpperCase();
    q('.titre-espace').textContent = texteDe(d.titre) || '';
    const st = texteDe(d.sousTitre);
    const sst = q('.sous-titre-espace');
    sst.textContent = st || ''; sst.hidden = !st;
    q('.badge-reel').classList.toggle('cache', !reel);
  }

  function rendreEspace(id, entree) {
    const s = sections[id]; if (!s) return;
    majEntete(id);
    const d = BG.espaces[id];
    if (entree) {
      s.el.classList.remove('deja');
      clearTimeout(s.tDeja);
      s.tDeja = setTimeout(() => s.el.classList.add('deja'), 1400);
    }
    if (d && typeof d.rendre === 'function') {
      try { d.rendre(s.contenu, { entree: !!entree }); }
      catch (err) { console.error('[BG] rendu de l\'espace', id, err); }
    } else if (!s.contenu.dataset.bientot) {
      s.contenu.dataset.bientot = '1';
      const dd = defEspace(id);
      s.contenu.innerHTML = '';
      s.contenu.appendChild(BG.ui.carte(`<div class="bientot">${BG.icone(dd.icone || 'sparkles')}<div class="headline" style="color:#fff">${esc(texteDe(dd.titre))} : bientôt</div><div class="footnote doux" style="margin-top:6px">Cet espace arrive dans une prochaine version.</div></div>`));
      s.contenu.lastChild.classList.add('appar'); s.contenu.lastChild.style.setProperty('--rang', 1);
    }
    s.sale = false;
  }
  function rendreVisible() { if (courant) rendreEspace(courant, false); }

  BG.aller = function (id, sansAnim) {
    if (!sections[id]) return;
    if (menuOuvert) basculerMenu(false);
    if (id === courant) { sections[id].el.scrollTo({ top: 0, behavior: reduit() ? 'auto' : 'smooth' }); return; }
    const avant = courant;
    const iA = ORDRE.indexOf(avant), iN = ORDRE.indexOf(id);
    courant = id;
    BG.espaceCourant = id;
    const nouv = sections[id].el;
    nouv.hidden = false;
    rendreEspace(id, true);
    if (avant && sections[avant] && !sansAnim) {
      const vieux = sections[avant].el;
      const dir = iN >= iA ? 1 : -1;
      if (reduit()) {
        nouv.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 200 });
        vieux.hidden = true;
      } else {
        nouv.animate([{ opacity: 0, transform: `translateX(${60 * dir}px) scale(.98)` }, { opacity: 1, transform: 'none' }], { duration: 520, easing: 'cubic-bezier(.25,1.05,.4,1)' });
        const a = vieux.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'scale(.96)' }], { duration: 280, easing: 'ease-out' });
        vieux.style.pointerEvents = 'none';
        a.onfinish = () => { if (courant !== avant) vieux.hidden = true; vieux.style.pointerEvents = ''; };
      }
    } else if (avant && sections[avant]) sections[avant].el.hidden = true;
    majOnglets(true);
    try { history.replaceState(null, '', '#' + id); } catch (e) { /* fichier local */ }
    emettre('espace', id, avant);
  };

  function majOnglets(rebond) {
    if (!barre) return;
    barre.querySelectorAll('.onglet').forEach(o => {
      const id = o.dataset.id, d = defEspace(id);
      o.querySelector('.zone').innerHTML = BG.icone(d.icone);
      o.querySelector('.lib').textContent = d.onglet || (DEFAUT_ESPACES[id] && DEFAUT_ESPACES[id].titre) || texteDe(d.titre);
      const choisi = id === courant;
      if (choisi && rebond && !o.classList.contains('choisi')) { o.classList.add('rebond'); setTimeout(() => o.classList.remove('rebond'), 460); }
      o.classList.toggle('choisi', choisi);
      o.setAttribute('aria-current', choisi ? 'page' : 'false');
    });
    placerPilule();
  }
  function placerPilule() {
    if (!barre || !courant) return;
    const o = barre.querySelector(`.onglet[data-id="${courant}"] .zone`);
    if (!o) return;
    const rb = barre.getBoundingClientRect(), ro = o.getBoundingClientRect();
    pilule.style.transform = `translateX(${ro.left - rb.left}px)`;
  }

  function construireBarre() {
    barre = el('nav', 'barre');
    barre.setAttribute('aria-label', 'Espaces');
    pilule = el('div', 'pilule');
    barre.appendChild(pilule);
    ORDRE.forEach((id, i) => {
      if (i === 2) {
        central = el('button', 'bouton-central', `<span class="anneau"></span>${BG.icone('plus')}`);
        central.type = 'button';
        central.setAttribute('aria-label', 'Actions rapides');
        central.addEventListener('click', () => basculerMenu());
        barre.appendChild(central);
      }
      const o = el('button', 'onglet', '<span class="zone"></span><span class="lib"></span>');
      o.type = 'button'; o.dataset.id = id;
      o.addEventListener('click', () => BG.aller(id));
      barre.appendChild(o);
    });
    racine.appendChild(barre);
    window.addEventListener('resize', placerPilule);
  }

  /* ----- Menu d'actions rapides ----- */
  function construireMenu() {
    voile = el('div', 'voile-actions');
    voile.addEventListener('click', () => basculerMenu(false));
    menu = el('div', 'menu-actions');
    menu.setAttribute('role', 'menu');
    racine.append(voile, menu);
  }
  function carteAction(rang, icone, couleur, titre, detail, fn) {
    const b = el('button', 'action-rapide', `<span class="disque">${BG.icone(icone)}</span><span style="min-width:0"><div class="t"></div><div class="d"></div></span>`);
    b.type = 'button';
    b.style.setProperty('--c', couleur); b.style.setProperty('--rang', rang);
    b.querySelector('.t').textContent = titre; b.querySelector('.d').textContent = detail;
    b.addEventListener('click', fn);
    b.setAttribute('role', 'menuitem');
    return b;
  }
  function remplirMenu() {
    const actif = !!(BG.reglages && BG.reglages.actif);
    const reel = estReel();
    menu.innerHTML = '';
    // rangs comptés depuis le bas (la carte la plus proche du bouton part la première)
    menu.appendChild(carteAction(4, actif ? 'pause.fill' : 'play.fill', actif ? '#FF9E0A' : '#30D159',
      actif ? 'Mettre le robot en pause' : 'Relancer le robot',
      actif ? 'Plus de nouvelle position (celles ouvertes restent)' : 'Il reprend ses analyses',
      async () => {
        basculerMenu(false);
        const nouveau = !actif;
        const rep = await BG.envoyerReglages({ actif: nouveau });
        if (rep && rep.ok === false && rep.message) BG.toast(rep.message);
        else BG.toast(nouveau ? 'Robot relancé : il reprend les analyses.' : 'Robot en pause : aucune nouvelle position (celles ouvertes restent).');
      }));
    menu.appendChild(carteAction(3, 'cpu.fill', '#FFC74A', 'Ouvrir le robot', 'Tactiques, conditions et lancer un trade à la main', () => { basculerMenu(false); BG.aller('robot'); }));
    const z = el('div', 'zone-danger', `${BG.icone('exclamationmark.triangle.fill')}<span>${reel ? 'ZONE DANGEREUSE · COMPTE RÉEL' : 'ZONE DANGEREUSE'}</span>`);
    menu.appendChild(z);
    menu.appendChild(carteAction(2, 'xmark.octagon.fill', 'rgb(217,41,36)', 'Tout fermer', 'Ferme toutes les positions, le robot continue', () => actionDanger(false)));
    menu.appendChild(carteAction(1, 'power', 'rgb(153,15,20)', 'Tout couper', 'Ferme tout ET met le robot en pause', () => actionDanger(true)));
  }
  async function actionDanger(couper) {
    basculerMenu(false);
    const reel = estReel();
    const n = ((BG.etat && BG.etat.positions) || []).length;
    const ok = await BG.confirmer({
      titre: (reel ? '⚠️ COMPTE RÉEL · ' : '') + (couper ? 'Tout couper ?' : 'Tout fermer ?'),
      message: `${n} position(s) ouverte(s) seront fermées au prix du marché sur ton compte ${reel ? 'RÉEL' : 'démo'}. ` + (couper ? 'Puis le robot se met en pause.' : 'Le robot continue.'),
      bouton: couper ? 'Tout fermer et couper le robot' : 'Fermer toutes les positions',
      danger: true,
    });
    if (ok) BG.commande({ action: couper ? 'tout_couper' : 'fermer_tout' });
  }
  function basculerMenu(v) {
    menuOuvert = v === undefined ? !menuOuvert : !!v;
    if (menuOuvert) remplirMenu();
    void menu.offsetWidth;
    menu.classList.toggle('ouvert', menuOuvert);
    voile.classList.toggle('ouvert', menuOuvert);
    central.classList.toggle('ouvert', menuOuvert);
    central.setAttribute('aria-expanded', menuOuvert ? 'true' : 'false');
  }
  BG.actionsRapides = basculerMenu;

  /* ===================== Après chaque chargement ===================== */
  function apresEtat() {
    const e = BG.etat;
    let pris = false;
    if (e && typeof BG.premierLancement === 'function') {
      try { pris = BG.premierLancement(e) === true; } catch (err) { console.error('[BG] premierLancement', err); }
    }
    document.body.classList.toggle('pris', pris);
    if (e) verifierFete(e);
    emettre('etat', e);
    if (!pret) return;
    ORDRE.forEach(id => { if (id !== courant && sections[id]) { sections[id].sale = true; majEntete(id); } });
    if (!pris) rendreVisible();
  }

  /* ===================== Démarrage ===================== */
  function demarrer() {
    fondVivant();
    racine = el('div'); racine.id = 'racine';
    racine.innerHTML = '<main id="espaces"></main>';
    document.body.appendChild(racine);
    ORDRE.forEach(construireSection);
    construireBarre();
    construireMenu();
    pret = true;
    const h = (location.hash || '').replace('#', '');
    BG.aller(ORDRE.indexOf(h) >= 0 ? h : 'accueil', true);
    BG.espaceCourant = courant;
    // ré-afficher un espace caché « sale » quand on y revient : géré par BG.aller (rendre à l'entrée)
    lancement();
    const boucle = async () => { await BG.charger(); setTimeout(boucle, 20000); };
    boucle();
    document.addEventListener('visibilitychange', () => { if (!document.hidden) BG.charger(); });
    setTimeout(placerPilule, 50);
    if (document.fonts && document.fonts.ready) document.fonts.ready.then(placerPilule);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', demarrer);
  else setTimeout(demarrer, 0);
})();
