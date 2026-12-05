/* BillyGold PC — espace Marché (copie de MarcheEspace + GraphiqueView.swift).
   Cartes pouls par marché, puis graphique canvas complet : bougies / ligne / 3D, EMA 20 et 50, périodes,
   unités (GET ../api/bougies?symbole=&unite=), glisser pour remonter le temps, molette = zoom (pincement),
   survol / appui long = curseur avec infobulle OHLC, positions entrée/stop/objectif, triangles des trades,
   dernier prix, feuille « Choisir les dates », plein écran, légende. */
(function () {
  'use strict';
  const BG = window.BG;
  if (!BG) return;
  const F = BG.fmt, ui = BG.ui, esc = BG.esc, ic = BG.icone;
  const OR = '#FFC74A', VERT = '#30D159', ROUGE = '#FF453B';
  const UNITES = ['M15', 'H1', 'H4', 'D1', 'W1'];
  const DUREE = { M15: 900, H1: 3600, H4: 14400, D1: 86400, W1: 604800 };
  const LIB_UNITE = { M15: '15 min', H1: '1 h', H4: '4 h', D1: '1 jour', W1: '1 sem.' };
  const LONG_UNITE = { M15: '15 minutes', H1: '1 heure', H4: '4 heures', D1: '1 jour', W1: '1 semaine' };
  const PERIODES = [['1 jour', 86400], ['1 sem.', 7 * 86400], ['1 mois', 31 * 86400], ['3 mois', 92 * 86400], ['6 mois', 183 * 86400], ['1 an', 366 * 86400], ['5 ans', 5 * 366 * 86400], ['Tout', 0]];
  const STYLES = [['bougies', 'Bougies', 'chart.bar.fill'], ['ligne', 'Ligne', 'chart.xyaxis.line'], ['3d', '3D', 'cube.fill']];
  const NOMS = { BTCUSD: 'Bitcoin', XAUUSD: 'Or', XAGUSD: 'Argent', US30: 'Dow Jones', US500: 'S&P 500', USTEC: 'Nasdaq', DE40: 'DAX', EURUSD: 'EUR/USD', USDCHF: 'USD/CHF', USDJPY: 'USD/JPY', AUDUSD: 'AUD/USD' };
  const ECHELONS = [900, 1800, 3600, 7200, 10800, 14400, 21600, 43200, 86400, 172800, 604800, 1209600, 2629800, 7889400, 15778800, 31557600, 63115200, 157788000];

  const lire = (k, d) => { try { return localStorage.getItem(k) || d; } catch (e) { return d; } };
  const ecrire = (k, v) => { try { localStorage.setItem(k, v); } catch (e) { /* rien */ } };
  const borne = (v, a, b) => Math.max(a, Math.min(b, v));
  const maintenant = () => Math.floor(Date.now() / 1000);
  function unitePour(sec) {
    if (!sec) return 'W1';
    for (const u of UNITES) if (sec / DUREE[u] <= 450) return u;
    return 'W1';
  }

  const G = {
    symbole: 'XAUUSD',
    unite: UNITES.indexOf(lire('bg_unite', 'H1')) >= 0 ? lire('bg_unite', 'H1') : 'H1',
    style: ['bougies', 'ligne', '3d'].indexOf(lire('bg_style', 'bougies')) >= 0 ? lire('bg_style', 'bougies') : 'bougies',
    periode: 7 * 86400, dates: false,
    visible: 120, fin: 0,
    d: null, dec: 7200, uniteChargee: null, symboleCharge: null, charge: false, erreur: null, seq: 0, cleCharge: null,
    cadrage: { debut: maintenant() - 7 * 86400, fin: 0 },
    curseur: null, curseurAlpha: 0, curseurFin: 0,
    plein: false,
  };
  let M = null;   // éléments persistants de l'espace

  /* ===================== Données ===================== */
  function marchesActifs(e) {
    const m = (e && e.marches) || {};
    return F.ordreMarches.filter(k => m[k] && m[k].actif).map(k => [k, m[k]]);
  }
  function nomDe(k) {
    const m = BG.etat && BG.etat.marches && BG.etat.marches[k];
    return (m && m.nom) || NOMS[k] || k;
  }
  function charger(force) {
    const cle = G.symbole + '|' + G.unite + '|' + (BG.etat && BG.etat.maj);
    if (!force && cle === G.cleCharge) return;
    G.cleCharge = cle;
    const seq = ++G.seq;
    G.charge = true; majTout();
    BG.get(`bougies?symbole=${encodeURIComponent(G.symbole)}&unite=${G.unite}&t=${maintenant()}`)
      .then(d => { if (seq === G.seq) { G.erreur = null; recevoir(d || { bougies: [] }); } })
      .catch(() => { if (seq === G.seq) G.erreur = 'Connexion impossible.'; })
      .finally(() => { if (seq === G.seq) { G.charge = false; majTout(); } });
  }
  function ema(v, n) {
    const k = 2 / (n + 1), o = new Array(v.length);
    let e = v[0];
    for (let i = 0; i < v.length; i++) { e = i === 0 ? v[0] : v[i] * k + e * (1 - k); o[i] = e; }
    return o;
  }
  function recevoir(d) {
    const ancien = G.d;
    const meme = ancien && G.uniteChargee === G.unite && G.symboleCharge === G.symbole;
    const avant = ancien ? (ancien.bougies || []).length : 0;
    d.bougies = (d.bougies || []).filter(b => b && isFinite(b.t) && isFinite(b.close)).sort((a, b) => a.t - b.t);
    G.d = d;
    G.dec = d.decalage != null ? +d.decalage : 7200;
    G.uniteChargee = G.unite; G.symboleCharge = G.symbole;
    const cl = d.bougies.map(b => +b.close);
    G.ema20 = cl.length ? ema(cl, 20) : []; G.ema50 = cl.length ? ema(cl, 50) : [];
    if (G.cadrage) { appliquerCadrage(); G.cadrage = null; }
    else if (meme && G.fin > 0) G.fin += d.bougies.length - avant;   // la même bougie reste au bord droit
    bornes();
  }
  function appliquerCadrage() {
    const b = (G.d && G.d.bougies) || [], n = b.length;
    if (!n || !G.cadrage) return;
    const tr = i => b[i].t - G.dec;
    const { debut, fin } = G.cadrage;
    let iFin = n - 1;
    if (fin) while (iFin > 0 && tr(iFin) > fin) iFin--;
    let iDeb = 0;
    if (debut) { iDeb = iFin; while (iDeb > 0 && tr(iDeb - 1) >= debut) iDeb--; }
    G.fin = n - 1 - iFin;
    G.visible = iFin - iDeb + 1;
  }
  function bornes() {
    const n = G.d ? G.d.bougies.length : 0;
    if (!n) { G.fin = 0; return; }
    G.visible = borne(Math.round(G.visible), Math.min(12, n), n);
    G.fin = borne(Math.round(G.fin), 0, n - G.visible);
  }
  function fenetre() {
    const n = G.d ? G.d.bougies.length : 0;
    const i1 = n - G.fin, i0 = Math.max(0, i1 - G.visible);
    return { n, i0, i1 };
  }

  /* ===================== Actions ===================== */
  function choisirPeriode(sec) {
    G.periode = sec; G.dates = false;
    const u = unitePour(sec);
    G.cadrage = { debut: sec ? maintenant() - sec : 0, fin: 0 };
    if (u === G.uniteChargee && G.d && G.symboleCharge === G.symbole) { appliquerCadrage(); G.cadrage = null; bornes(); majTout(); }
    else { G.unite = u; ecrire('bg_unite', u); charger(true); }
  }
  function changerUnite(u) {
    if (u === G.unite) return;
    const { n, i0, i1 } = fenetre();
    if (G.d && n) {
      const b = G.d.bougies;
      G.cadrage = { debut: b[i0].t - G.dec, fin: G.fin > 0 ? b[i1 - 1].t - G.dec + DUREE[G.uniteChargee] : 0 };
      if (G.periode === 0 && G.fin === 0) G.cadrage.debut = 0;
    }
    G.unite = u; ecrire('bg_unite', u);
    charger(true);
  }
  function changerStyle(s) { G.style = s; ecrire('bg_style', s); majTout(); }
  function changerSymbole(k) {
    if (k === G.symbole) return;
    G.symbole = k; G.d = null; G.fin = 0;
    G.cadrage = { debut: G.periode ? maintenant() - G.periode : 0, fin: 0 };
    charger(true);
  }
  function auPresent() { G.fin = 0; majTout(); }
  function gesteManuel() { if (G.periode !== null || G.dates) { G.periode = null; G.dates = false; majPuces(); } }

  /* ===================== Construction de l'espace ===================== */
  function construire(el) {
    el.innerHTML = `
      <div class="pouls-zone appar" style="--rang:1"></div>
      <div class="graphe-bloc appar" style="--rang:2">
        <div class="selecteur-marche defile-h"></div>
        <div class="verre carte carte-graphe" style="--p:16px">
          <div class="g-entete">
            <div class="g-gauche"><div class="title3 g-nom" style="font-weight:700"></div><div class="caption doux g-plage"></div><div class="caption2 tres-doux g-nb"></div></div>
            <div class="g-droite"><div class="title3 mono g-prix" style="font-weight:700"></div><span class="g-var caption"></span><div class="caption2 mono tres-doux g-hb"></div></div>
          </div>
          <div class="g-hote"><div class="g-zone" tabindex="0" aria-label="Graphique des prix"><div class="g-lueur"></div><canvas class="g-canvas"></canvas><div class="g-message"></div></div></div>
          <div class="g-note caption2"></div>
          <div class="g-rangee"><span class="g-lib caption2 tres-doux">Période</span><div class="defile-h g-periodes"></div></div>
          <div class="g-rangee"><span class="g-lib caption2 tres-doux">Une bougie =</span><div class="defile-h g-unites"></div></div>
          <div class="g-rangee g-styles-rangee"><div class="g-styles"></div><span style="flex:1"></span><button class="g-present" type="button" title="Retour au présent" aria-label="Retour au présent">${ic('forward.end.fill')}</button><button class="g-plein-btn" type="button" title="Plein écran" aria-label="Plein écran">${ic('arrow.up.left.and.arrow.down.right')}</button></div>
        </div>
        <div class="verre carte legende" style="--p:16px">
          ${ui.etiquette('Comment s\'en servir')}
          <div class="legende-lignes">
            <div class="lg">${ic('hand.raised.fill')}<span>Molette (ou pince) pour zoomer, glisse à gauche ou à droite pour remonter le temps</span></div>
            <div class="lg">${ic('magnifyingglass')}<span>Survole (ou appui long puis glisse) : la date et le prix de chaque bougie</span></div>
            <div class="lg">${ic('calendar')}<span>Période ou « Dates… » pour voir ce que tu veux, d'un jour à plusieurs années</span></div>
            <div class="lg"><i style="background:${OR}"></i><span>Moyenne 20 bougies</span></div>
            <div class="lg"><i style="background:rgba(255,255,255,.7)"></i><span>Moyenne 50 bougies</span></div>
            <div class="lg"><i style="background:${VERT}"></i><span>▲ achat du robot · ligne verte = objectif</span></div>
            <div class="lg"><i style="background:${ROUGE}"></i><span>▼ vente du robot · ligne rouge = stop</span></div>
            <div class="lg"><i style="background:#fff"></i><span>● sortie d'un trade · pointillés blancs = entrée</span></div>
          </div>
        </div>
      </div>`;
    const q = s => el.querySelector(s);
    M = {
      el, pouls: q('.pouls-zone'), selecteur: q('.selecteur-marche'), carte: q('.carte-graphe'),
      nom: q('.g-nom'), plage: q('.g-plage'), nb: q('.g-nb'), prix: q('.g-prix'), variation: q('.g-var'), hb: q('.g-hb'),
      hote: q('.g-hote'), zone: q('.g-zone'), cv: q('.g-canvas'), message: q('.g-message'), note: q('.g-note'),
      periodes: q('.g-periodes'), unites: q('.g-unites'), styles: q('.g-styles'), present: q('.g-present'), pleinBtn: q('.g-plein-btn'),
      cleePouls: null,
    };
    M.present.addEventListener('click', auPresent);
    M.pleinBtn.addEventListener('click', () => pleinEcran(true));
    gestes(M.zone);
    if (window.ResizeObserver) new ResizeObserver(() => dessiner()).observe(M.zone);
    majPuces();
  }

  /* ----- Pouls ----- */
  function majPouls(e) {
    const l = marchesActifs(e);
    const donnees = l.map(([k, m]) => {
      const verdict = (m.conditions && m.conditions.si_maintenant) || 'RIEN';
      let prix = m.prix;
      if (prix == null && e.spot != null && k === (BG.estBTC() ? 'BTCUSD' : 'XAUUSD')) prix = e.spot;
      return { k, nom: m.nom || NOMS[k] || k, prix, verdict, bloque: m.blocage != null };
    });
    const cle = JSON.stringify(donnees);
    if (cle === M.clePouls) return;
    M.clePouls = cle;
    M.pouls.innerHTML = '';
    M.pouls.hidden = !donnees.length;
    if (!donnees.length) return;
    const bande = BG.el('div', 'defile-h bande-pouls');
    donnees.forEach(x => {
      const c = x.verdict === 'ACHAT' ? VERT : x.verdict === 'VENTE' ? ROUGE : 'rgba(255,255,255,.62)';
      const carte = ui.verre(`<div class="pl-haut"><span class="subheadline" style="font-weight:800;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${esc(x.nom)}</span>${ui.pastille(x.bloque ? '#FF9E0A' : VERT, !x.bloque)}</div>
        <div class="pl-prix rond num">${esc(x.prix != null ? F.prix(+x.prix) : '—')}</div>
        <span class="pl-verdict caption" style="--c:${c}">${ic(x.verdict === 'ACHAT' ? 'arrow.up.right' : x.verdict === 'VENTE' ? 'arrow.down.right' : 'minus')}<span>${x.verdict === 'ACHAT' ? 'achèterait' : x.verdict === 'VENTE' ? 'vendrait' : 'attend'}</span></span>`, 22);
      carte.classList.add('carte-pouls');
      if (x.k !== G.symbole && donnees.length > 1) { carte.style.cursor = 'pointer'; }
      carte.addEventListener('click', () => { if (donnees.length > 1) { changerSymbole(x.k); majSelecteur(e); } });
      bande.appendChild(carte);
    });
    M.pouls.appendChild(bande);
  }
  function majSelecteur(e) {
    const l = marchesActifs(e);
    if (!l.find(([k]) => k === G.symbole) && l.length) { /* garde XAUUSD par défaut si présent */ if (!l.find(([k]) => k === 'XAUUSD')) G.symbole = l[0][0]; }
    M.selecteur.hidden = l.length <= 1;
    M.selecteur.innerHTML = '';
    if (l.length <= 1) return;
    l.forEach(([k, m]) => {
      const p = ui.puce(m.nom || NOMS[k] || k, k === G.symbole, () => { changerSymbole(k); majSelecteur(BG.etat); });
      p.style.width = '120px';
      M.selecteur.appendChild(p);
    });
  }

  /* ----- Puces ----- */
  function majPuces() {
    if (!M) return;
    M.periodes.innerHTML = '';
    PERIODES.forEach(([lib, sec]) => M.periodes.appendChild(ui.pucePetite(lib, !G.dates && G.periode === sec, { onclick: () => choisirPeriode(sec) })));
    M.periodes.appendChild(ui.pucePetite('Dates…', G.dates, { icone: 'calendar', onclick: feuilleDates }));
    M.unites.innerHTML = '';
    UNITES.forEach(u => M.unites.appendChild(ui.pucePetite(LIB_UNITE[u], G.unite === u, { onclick: () => changerUnite(u) })));
    M.styles.innerHTML = '';
    STYLES.forEach(([id, lib, icone]) => M.styles.appendChild(ui.pucePetite(lib, G.style === id, { icone, onclick: () => changerStyle(id) })));
    if (P) majBarrePlein();
  }

  /* ----- En-tête et messages ----- */
  function majTout() {
    if (!M) return;
    majPuces();
    const { n, i0, i1 } = fenetre();
    M.nom.textContent = nomDe(G.symbole);
    const b = G.d ? G.d.bougies : [];
    const assez = n >= 3;
    M.cv.style.visibility = assez ? 'visible' : 'hidden';
    M.message.innerHTML = '';
    if (!assez) {
      if (G.charge || !G.d) M.message.innerHTML = '<div class="g-spinner"></div>';
      else M.message.innerHTML = `<span class="subheadline doux">${esc(G.erreur || 'Le graphique arrive (moins d\'une minute).')}</span>`;
    }
    M.zone.classList.toggle('mode3d', G.style === '3d' && assez);
    M.present.hidden = !(G.fin > 0);
    if (assez) {
      const a = b[i0], z = b[i1 - 1];
      const fmt = (G.uniteChargee === 'D1' || G.uniteChargee === 'W1') ? 'd MMM yyyy' : "d MMM HH'h'mm";
      M.plage.textContent = F.heure(a.t - G.dec, fmt) + ' → ' + (G.fin > 0 ? F.heure(z.t - G.dec, fmt) : 'maintenant');
      M.nb.textContent = `${i1 - i0} bougies de ${LONG_UNITE[G.uniteChargee] || ''}`;
      M.prix.textContent = F.prix(+z.close);
      const v = (z.close - a.open) / a.open * 100;
      M.variation.textContent = (v >= 0 ? '+' : '−') + F.nombre(Math.abs(v), 2) + ' %';
      M.variation.style.setProperty('--c', v >= 0 ? VERT : ROUGE);
      M.variation.hidden = false;
      let hi = -Infinity, lo = Infinity;
      for (let i = i0; i < i1; i++) { hi = Math.max(hi, b[i].high); lo = Math.min(lo, b[i].low); }
      M.hb.textContent = `haut ${F.prix(hi)} · bas ${F.prix(lo)}`;
      if (i0 === 0 && G.uniteChargee !== 'W1') {
        M.note.hidden = false;
        M.note.innerHTML = `${ic('info.circle')} <span>Début de l'historique en ${esc(LIB_UNITE[G.uniteChargee])} : ${esc(F.heure(b[0].t - G.dec, 'd MMM yyyy'))}. Choisis une bougie plus grande pour voir plus loin.</span>`;
      } else M.note.hidden = true;
    } else {
      M.plage.textContent = G.charge ? 'Chargement…' : '—'; M.nb.textContent = '';
      M.prix.textContent = ''; M.variation.hidden = true; M.hb.textContent = ''; M.note.hidden = true;
    }
    if (P) majBarrePlein();
    dessiner();
  }

  /* ===================== Dessin ===================== */
  function pasJoli(x) {
    if (!(x > 0)) return 1;
    const p = Math.pow(10, Math.floor(Math.log10(x))), r = x / p;
    return (r <= 1 ? 1 : r <= 2 ? 2 : r <= 5 ? 5 : 10) * p;
  }
  function indexDe(t) {   // dernière bougie dont l'ouverture est <= t (temps serveur)
    const b = G.d.bougies;
    let lo = 0, hi = b.length - 1;
    if (t < b[0].t) return -1;
    while (lo < hi) { const m = (lo + hi + 1) >> 1; if (b[m].t <= t) lo = m; else hi = m - 1; }
    return lo;
  }
  function positionsGraphe() {
    if (G.d && Array.isArray(G.d.positions)) return G.d.positions;
    return [];
  }
  function cleTemps(t, ech) {   // t = secondes UTC réelles ; repères en heure locale du navigateur
    const d = new Date(t * 1000);
    const loc = t - d.getTimezoneOffset() * 60;
    if (ech < 86400) return Math.floor(loc / ech);
    if (ech < 604800) return Math.floor(loc / 86400 / (ech / 86400));
    if (ech < 2629800) return Math.floor((Math.floor(loc / 86400) + 3) / 7 / (ech / 604800));
    const mi = d.getFullYear() * 12 + d.getMonth();
    if (ech < 31557600) return Math.floor(mi / Math.round(ech / 2629800));
    return Math.floor(d.getFullYear() / Math.round(ech / 31557600));
  }
  function texteRepere(t, tPrec, ech) {
    const d = new Date(t * 1000), p = new Date(tPrec * 1000);
    const f = m => F.heure(t, m, 'local');
    if (ech < 86400) {
      if (d.getDate() !== p.getDate() || d.getMonth() !== p.getMonth()) return [F.majuscule(f('EEE d')), true];
      return [f(ech < 3600 ? "H'h'mm" : "H'h'"), false];
    }
    if (ech < 2629800) {
      if (d.getFullYear() !== p.getFullYear()) return [f('yyyy'), true];
      return [f('d MMM'), false];
    }
    if (ech < 31557600) {
      if (d.getFullYear() !== p.getFullYear()) return [f('yyyy'), true];
      return [f('MMM yy'), false];
    }
    return [f('yyyy'), false];
  }

  function dessiner() {
    if (!M) return;
    const cv = M.cv, zone = M.zone;
    const W = zone.clientWidth, H = zone.clientHeight;
    if (!W || !H) return;
    const dpr = window.devicePixelRatio || 1;
    if (cv.width !== Math.round(W * dpr) || cv.height !== Math.round(H * dpr)) { cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr); }
    const g = cv.getContext('2d');
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    g.clearRect(0, 0, W, H);
    const { n, i0, i1 } = fenetre();
    if (n < 3) return;
    const b = G.d.bougies, dec = G.dec, dur = DUREE[G.uniteChargee] || 3600;
    const nb = i1 - i0;
    const DROITE = 60, BAS = 20, HAUT = 6;
    const lw = W - DROITE, bas = H - BAS;
    const pas = lw / nb;
    const X = i => pas * (i - i0 + 0.5);
    const ligne = G.style === 'ligne' || nb > 360;
    const d3 = G.style === '3d';
    // échelle verticale
    let lo = Infinity, hi = -Infinity;
    for (let i = i0; i < i1; i++) {
      if (ligne) { lo = Math.min(lo, b[i].close); hi = Math.max(hi, b[i].close); }
      else { lo = Math.min(lo, b[i].low); hi = Math.max(hi, b[i].high); }
    }
    const pos = positionsGraphe();
    if (G.fin === 0) pos.forEach(p => [p.entree, p.sl, p.tp].forEach(v => { v = +v; if (v > 0) { lo = Math.min(lo, v); hi = Math.max(hi, v); } }));
    const marge = Math.max((hi - lo) * 0.06, hi * 0.0002);
    lo -= marge; hi += marge;
    const Y = v => HAUT + (bas - HAUT) * (1 - (v - lo) / (hi - lo));
    // fond
    const fg = g.createLinearGradient(0, 0, 0, bas);
    fg.addColorStop(0, 'rgba(255,255,255,.035)'); fg.addColorStop(1, 'rgba(255,255,255,0)');
    g.fillStyle = fg; g.fillRect(0, 0, lw, bas);
    // grille de prix
    const p = pasJoli((hi - lo) / 5);
    g.font = '9px ' + getComputedStyle(document.body).getPropertyValue('--mono');
    g.textBaseline = 'middle';
    for (let v = Math.ceil(lo / p) * p; v <= hi; v += p) {
      const y = Math.round(Y(v)) + 0.5;
      if (y < HAUT + 4 || y > bas - 4) continue;
      g.strokeStyle = 'rgba(255,255,255,.07)'; g.lineWidth = 1; g.setLineDash([]);
      g.beginPath(); g.moveTo(0, y); g.lineTo(lw, y); g.stroke();
      g.fillStyle = 'rgba(255,255,255,.5)'; g.textAlign = 'left';
      g.fillText(F.prix(v), lw + 6, y);
    }
    // axe du temps
    const cible = Math.ceil(64 / pas) * dur;
    const ech = ECHELONS.find(e => e >= cible) || ECHELONS[ECHELONS.length - 1];
    let dernierX = -1e9;
    g.textAlign = 'center'; g.textBaseline = 'alphabetic';
    for (let i = Math.max(i0, 1); i < i1; i++) {
      const t = b[i].t - dec, tp = b[i - 1].t - dec;
      if (cleTemps(t, ech) === cleTemps(tp, ech)) continue;
      const x = X(i) - pas / 2;
      if (x - dernierX < 44 || x < 14 || x > lw - 14) continue;
      dernierX = x;
      const [txt, fort] = texteRepere(t, tp, ech);
      const xx = Math.round(x) + 0.5;
      g.beginPath(); g.moveTo(xx, HAUT); g.lineTo(xx, bas);
      if (fort) { g.setLineDash([]); g.strokeStyle = 'rgba(255,255,255,.13)'; }
      else { g.setLineDash([2, 3]); g.strokeStyle = 'rgba(255,255,255,.055)'; }
      g.lineWidth = 1; g.stroke(); g.setLineDash([]);
      g.font = (fort ? 'bold ' : '') + '9px ' + getComputedStyle(document.body).fontFamily;
      g.fillStyle = fort ? OR : 'rgba(255,255,255,.5)';
      g.fillText(txt, xx, H - 6);
    }
    // corps du graphique (clip à la zone de tracé)
    g.save();
    g.beginPath(); g.rect(0, 0, lw, bas); g.clip();
    if (ligne) {
      const c = b[i1 - 1].close >= b[i0].close ? [255, 199, 74] : [255, 69, 59];
      const rgba = a => `rgba(${c[0]},${c[1]},${c[2]},${a})`;
      const trace = (dx, dy) => { g.beginPath(); for (let i = i0; i < i1; i++) { const x = X(i) + dx, y = Y(b[i].close) + dy; if (i === i0) g.moveTo(x, y); else g.lineTo(x, y); } };
      trace(0, 0); g.lineTo(X(i1 - 1), bas); g.lineTo(X(i0), bas); g.closePath();
      const ag = g.createLinearGradient(0, HAUT, 0, bas); ag.addColorStop(0, rgba(d3 ? 0.45 : 0.30)); ag.addColorStop(1, rgba(0));
      g.fillStyle = ag; g.fill();
      if (d3) { for (let e = 6; e >= 1; e--) { trace(0.8 * e, -0.8 * e); g.strokeStyle = rgba(0.10); g.lineWidth = 1.8; g.stroke(); } }
      g.lineJoin = 'round'; g.lineCap = 'round';
      trace(0, 0); g.strokeStyle = rgba(0.85); g.lineWidth = 3.5; g.shadowColor = rgba(0.85); g.shadowBlur = 10; g.stroke(); g.shadowBlur = 0;
      trace(0, 0); g.strokeStyle = rgba(1); g.lineWidth = 1.8; g.stroke();
    } else {
      const corps = Math.max(pas * 0.68, 1);
      const prof = d3 ? Math.min(Math.max(pas * 0.30, 1.5), 7) : 0;
      const rayon = Math.min(2, pas * 0.15);
      for (let i = i0; i < i1; i++) {
        const k = b[i], monte = k.close >= k.open;
        const cc = monte ? [48, 209, 89] : [255, 69, 59];
        const rgba = a => `rgba(${cc[0]},${cc[1]},${cc[2]},${a})`;
        const x = X(i);
        const yH = Y(Math.max(k.open, k.close)), yB = Y(Math.min(k.open, k.close));
        const h = Math.max(yB - yH, 1);
        // mèche
        g.strokeStyle = rgba(0.85); g.lineWidth = 1;
        g.beginPath(); g.moveTo(Math.round(x + prof / 2) + 0.5, Y(k.high)); g.lineTo(Math.round(x + prof / 2) + 0.5, Y(k.low)); g.stroke();
        const xg = x - corps / 2;
        if (d3) {
          // face droite
          g.fillStyle = rgba(0.45);
          g.beginPath(); g.moveTo(xg + corps, yH); g.lineTo(xg + corps + prof, yH - prof); g.lineTo(xg + corps + prof, yH + h - prof); g.lineTo(xg + corps, yH + h); g.closePath(); g.fill();
          g.fillStyle = 'rgba(0,0,0,.35)'; g.fill();
          // face du dessus
          g.fillStyle = `rgb(${Math.round(cc[0] + (255 - cc[0]) * .35)},${Math.round(cc[1] + (255 - cc[1]) * .35)},${Math.round(cc[2] + (255 - cc[2]) * .35)})`;
          g.beginPath(); g.moveTo(xg, yH); g.lineTo(xg + prof, yH - prof); g.lineTo(xg + corps + prof, yH - prof); g.lineTo(xg + corps, yH); g.closePath(); g.fill();
          const cg = g.createLinearGradient(xg, 0, xg + corps, 0); cg.addColorStop(0, rgba(1)); cg.addColorStop(1, rgba(0.72));
          g.fillStyle = cg;
        } else g.fillStyle = rgba(1);
        g.beginPath();
        if (g.roundRect && rayon > 0.3 && h > 2 * rayon) g.roundRect(xg, yH, corps, h, rayon); else g.rect(xg, yH, corps, h);
        g.fill();
      }
    }
    // moyennes mobiles
    const trEma = (serie, coul, lwid) => {
      g.beginPath();
      for (let i = i0; i < i1; i++) { const x = X(i), y = Y(serie[i]); if (i === i0) g.moveTo(x, y); else g.lineTo(x, y); }
      g.strokeStyle = coul; g.lineWidth = lwid; g.lineJoin = 'round'; g.stroke();
    };
    if (G.ema50 && G.ema50.length === n) trEma(G.ema50, `rgba(255,255,255,${ligne ? 0.35 : 0.55})`, 1.3);
    if (G.ema20 && G.ema20.length === n) trEma(G.ema20, `rgba(255,199,74,${ligne ? 0.6 : 1})`, 1.5);
    // positions ouvertes
    g.font = 'bold 9px ' + getComputedStyle(document.body).fontFamily;
    g.textAlign = 'left'; g.textBaseline = 'alphabetic';
    if (G.fin === 0) {
      pos.forEach(pp => {
        const lignes = [['entrée', +pp.entree, '255,255,255'], ['stop', +pp.sl, '255,69,59'], ['objectif', +pp.tp, '48,209,89']];
        lignes.forEach(([lib, v, c]) => {
          if (!(v > 0)) return;
          const y = Math.round(Y(v)) + 0.5;
          g.setLineDash([5, 4]); g.lineWidth = 1.2; g.strokeStyle = `rgba(${c},.85)`;
          g.beginPath(); g.moveTo(0, y); g.lineTo(lw, y); g.stroke(); g.setLineDash([]);
          g.fillStyle = `rgba(${c},.85)`; g.fillText(lib, 6, y - 7 + 4);
        });
      });
    }
    // triangles des trades
    const tri = (x, y, achat) => {
      g.beginPath();
      if (achat) { g.moveTo(x, y + 4); g.lineTo(x - 6, y + 12); g.lineTo(x + 6, y + 12); }
      else { g.moveTo(x, y - 4); g.lineTo(x - 6, y - 12); g.lineTo(x + 6, y - 12); }
      g.closePath(); g.fillStyle = achat ? VERT : ROUGE; g.fill();
      g.strokeStyle = 'rgba(0,0,0,.35)'; g.lineWidth = 1; g.stroke();
    };
    const dansFen = j => j >= i0 && j < i1;
    ((G.d && G.d.trades) || []).forEach(t => {
      const achat = String(t.sens).toUpperCase() === 'ACHAT' || t.sens === 1;
      if (t.t_entree) { const j = indexDe(+t.t_entree); if (dansFen(j) && +t.entree > 0) tri(X(j), Y(+t.entree), achat); }
      if (t.t) {
        const j = indexDe(+t.t);
        if (dansFen(j) && +t.sortie > 0) {
          g.beginPath(); g.arc(X(j), Y(+t.sortie), 4, 0, Math.PI * 2); g.fillStyle = '#fff'; g.fill();
          g.lineWidth = 2; g.strokeStyle = (+t.pnl || 0) >= 0 ? VERT : ROUGE; g.stroke();
        }
      }
    });
    pos.forEach(pp => {
      if (!pp.ouvert) return;
      const j = indexDe(+pp.ouvert);
      if (dansFen(j) && +pp.entree > 0) tri(X(j), Y(+pp.entree), pp.sens === 1 || String(pp.sens).toUpperCase() === 'ACHAT');
    });
    g.restore();
    // dernier prix
    if (G.fin === 0) {
      const v = +b[n - 1].close, y = Math.round(Y(v)) + 0.5;
      g.setLineDash([1, 3]); g.strokeStyle = 'rgba(255,199,74,.45)'; g.lineWidth = 1;
      g.beginPath(); g.moveTo(0, y); g.lineTo(lw, y); g.stroke(); g.setLineDash([]);
      g.font = '800 9px ' + getComputedStyle(document.body).getPropertyValue('--mono');
      const txt = F.prix(v), lt = Math.max(g.measureText(txt).width + 8, 58);
      const yy = borne(y - 8, 0, H - BAS - 16);
      g.fillStyle = OR;
      g.beginPath(); if (g.roundRect) g.roundRect(lw + 1, yy, Math.min(lt, DROITE - 1), 16, 5); else g.rect(lw + 1, yy, lt, 16); g.fill();
      g.fillStyle = '#000'; g.textAlign = 'center'; g.textBaseline = 'middle';
      g.fillText(txt, lw + 1 + Math.min(lt, DROITE - 1) / 2, yy + 8.5);
    }
    // curseur
    if (G.curseur != null && G.curseurAlpha > 0 && dansFen(G.curseur)) {
      const k = b[G.curseur], x = Math.round(X(G.curseur)) + 0.5, y = Math.round(Y(k.close)) + 0.5;
      g.globalAlpha = G.curseurAlpha;
      g.strokeStyle = OR; g.lineWidth = 1;
      g.beginPath(); g.moveTo(x, 0); g.lineTo(x, bas); g.stroke();
      g.setLineDash([3, 3]); g.strokeStyle = 'rgba(255,199,74,.6)';
      g.beginPath(); g.moveTo(0, y); g.lineTo(lw, y); g.stroke(); g.setLineDash([]);
      // date sous l'axe
      const t = k.t - dec;
      const u = G.uniteChargee;
      const dt = u === 'W1' ? F.heure(t, "'semaine du' d MMM yyyy", 'local') : u === 'D1' ? F.heure(t, 'EEE d MMM yyyy', 'local') : F.heure(t, "EEE d MMM · H'h'mm", 'local');
      g.font = 'bold 10px ' + getComputedStyle(document.body).fontFamily;
      const wd = g.measureText(dt).width + 12;
      const xd = borne(x - wd / 2, 0, lw - wd);
      g.fillStyle = OR; g.beginPath(); if (g.roundRect) g.roundRect(xd, bas + 2, wd, 16, 5); else g.rect(xd, bas + 2, wd, 16); g.fill();
      g.fillStyle = '#000'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(dt, xd + wd / 2, bas + 10.5);
      // infobulle
      const varP = (k.close - k.open) / k.open * 100;
      const morceaux = [[`O ${F.prix(k.open)}  H ${F.prix(k.high)}  B ${F.prix(k.low)}  C `, '#fff'], [F.prix(k.close) + '  ', '#fff'], [(varP >= 0 ? '+' : '−') + F.nombre(Math.abs(varP), 2) + ' %', varP >= 0 ? VERT : ROUGE]];
      g.font = '10px ' + getComputedStyle(document.body).getPropertyValue('--mono');
      const largeurs = morceaux.map(m => g.measureText(m[0]).width);
      const wb = largeurs.reduce((a, c) => a + c, 0) + 16;
      const xb = borne(x - wb / 2, 2, lw - wb - 2);
      g.fillStyle = 'rgba(0,0,0,.85)'; g.strokeStyle = 'rgba(255,199,74,.6)'; g.lineWidth = 1;
      g.beginPath(); if (g.roundRect) g.roundRect(xb + .5, 4.5, wb, 22, 8); else g.rect(xb, 4, wb, 22); g.fill(); g.stroke();
      g.textAlign = 'left'; g.textBaseline = 'middle';
      let xt = xb + 8;
      morceaux.forEach((m, i) => { g.fillStyle = m[1]; g.fillText(m[0], xt, 16); xt += largeurs[i]; });
      g.globalAlpha = 1;
    }
  }

  /* ===================== Gestes ===================== */
  function gestes(zone) {
    const pts = new Map();
    let geste = null, tAppui = null;
    const versIndex = clientX => {
      const r = M.cv.getBoundingClientRect();
      const W = M.zone.clientWidth;
      const x = (clientX - r.left) * (W / r.width);
      const { i0, i1 } = fenetre();
      const pas = (W - 60) / (i1 - i0);
      return borne(i0 + Math.floor(x / pas), i0, i1 - 1);
    };
    const montrerCurseur = clientX => {
      if (!G.d || G.d.bougies.length < 3) return;
      G.curseur = versIndex(clientX); G.curseurAlpha = 1; cancelAnimationFrame(G.curseurFin);
      dessiner();
    };
    const cacherCurseur = () => {
      if (G.curseur == null) return;
      const t0 = performance.now();
      const pas = now => {
        G.curseurAlpha = Math.max(0, 1 - (now - t0) / 200);
        dessiner();
        if (G.curseurAlpha > 0) G.curseurFin = requestAnimationFrame(pas); else G.curseur = null;
      };
      G.curseurFin = requestAnimationFrame(pas);
    };
    zone.addEventListener('pointerdown', ev => {
      if (ev.button !== 0) return;
      pts.set(ev.pointerId, { x: ev.clientX, y: ev.clientY });
      if (pts.size === 2) {
        clearTimeout(tAppui);
        const [a, b] = [...pts.values()];
        geste = { mode: 'pince', d0: Math.hypot(a.x - b.x, a.y - b.y) || 1, vis0: G.visible };
        return;
      }
      geste = { mode: null, x0: ev.clientX, y0: ev.clientY, fin0: G.fin, id: ev.pointerId, souris: ev.pointerType === 'mouse' };
      if (!geste.souris) {
        tAppui = setTimeout(() => { if (geste && geste.mode === null) { geste.mode = 'curseur'; try { zone.setPointerCapture(ev.pointerId); } catch (e) { /* rien */ } montrerCurseur(ev.clientX); } }, 300);
      }
    });
    zone.addEventListener('pointermove', ev => {
      if (pts.has(ev.pointerId)) pts.set(ev.pointerId, { x: ev.clientX, y: ev.clientY });
      if (geste && geste.mode === 'pince' && pts.size >= 2) {
        const [a, b] = [...pts.values()];
        const d = Math.hypot(a.x - b.x, a.y - b.y) || 1;
        G.visible = Math.round(geste.vis0 / (d / geste.d0));
        gesteManuel(); bornes(); majTout();
        return;
      }
      if (!geste || geste.id !== ev.pointerId) {
        if (ev.pointerType === 'mouse' && !ev.buttons) montrerCurseur(ev.clientX);
        return;
      }
      const dx = ev.clientX - geste.x0, dy = ev.clientY - geste.y0;
      if (geste.mode === null) {
        if (Math.abs(dx) > 6 && Math.abs(dx) > 1.2 * Math.abs(dy)) {
          geste.mode = 'glisse'; clearTimeout(tAppui);
          try { zone.setPointerCapture(ev.pointerId); } catch (e) { /* rien */ }
          if (G.curseur != null) cacherCurseur();
          zone.classList.add('glisse');
        } else if (Math.abs(dy) > 6) { geste.mode = 'defile'; clearTimeout(tAppui); }
      }
      if (geste.mode === 'glisse') {
        const W = zone.clientWidth;
        const pas = Math.max((W - 60) / G.visible, 0.2);
        const r = M.cv.getBoundingClientRect();
        G.fin = geste.fin0 + Math.round(dx * (W / r.width) / pas);
        gesteManuel(); bornes(); majTout();
      } else if (geste.mode === 'curseur') montrerCurseur(ev.clientX);
      else if (geste.souris && geste.mode !== 'defile') montrerCurseur(ev.clientX);
    });
    const fin = ev => {
      pts.delete(ev.pointerId);
      clearTimeout(tAppui);
      zone.classList.remove('glisse');
      if (geste && (geste.mode === 'curseur' || (geste.mode === 'pince' && pts.size === 0))) { if (!geste.souris) cacherCurseur(); }
      if (geste && (geste.id === ev.pointerId || pts.size === 0)) geste = null;
      if (ev.type === 'pointercancel') cacherCurseur();
    };
    zone.addEventListener('pointerup', fin);
    zone.addEventListener('pointercancel', fin);
    zone.addEventListener('pointerleave', ev => { if (ev.pointerType === 'mouse' && !geste) cacherCurseur(); });
    zone.addEventListener('wheel', ev => {
      if (!G.d || G.d.bougies.length < 3) return;
      ev.preventDefault();
      if (Math.abs(ev.deltaX) > Math.abs(ev.deltaY)) {
        const W = zone.clientWidth, pas = Math.max((W - 60) / G.visible, 0.2);
        G.fin -= Math.round(ev.deltaX / pas) || Math.sign(-ev.deltaX);
      } else {
        const dy = ev.deltaMode === 1 ? ev.deltaY * 30 : ev.deltaY;
        const avant = G.visible;
        G.visible = Math.round(G.visible * Math.exp(dy * 0.0015));
        if (G.visible === avant) G.visible += Math.sign(dy);
      }
      gesteManuel(); bornes(); majTout();
      if (G.curseur != null) montrerCurseur(ev.clientX);
    }, { passive: false });
    zone.addEventListener('keydown', ev => {
      const k = ev.key;
      if (k === 'ArrowLeft') G.fin += Math.max(1, Math.round(G.visible / 10));
      else if (k === 'ArrowRight') G.fin -= Math.max(1, Math.round(G.visible / 10));
      else if (k === '+' || k === '=') G.visible = Math.round(G.visible / 1.25);
      else if (k === '-') G.visible = Math.round(G.visible * 1.25);
      else if (k === 'End') G.fin = 0;
      else return;
      ev.preventDefault(); gesteManuel(); bornes(); majTout();
    });
  }

  /* ===================== Feuille « Choisir les dates » ===================== */
  function versInput(sec) {
    const d = new Date(sec * 1000);
    const z = n => String(n).padStart(2, '0');
    return `${d.getFullYear()}-${z(d.getMonth() + 1)}-${z(d.getDate())}T${z(d.getHours())}:${z(d.getMinutes())}`;
  }
  function depuisInput(v) { const t = new Date(v).getTime(); return isFinite(t) ? Math.floor(t / 1000) : null; }
  function feuilleDates() {
    const now = maintenant();
    const corps = BG.el('div', 'feuille-dates');
    corps.innerHTML = `
      <div class="verre carte" style="--p:16px;display:flex;flex-direction:column;gap:12px">
        <label class="fd-ligne"><span class="headline">Du</span><input type="datetime-local" class="fd-du"></label>
        <div class="separateur"></div>
        <label class="fd-ligne"><span class="headline">Au</span><input type="datetime-local" class="fd-au"></label>
      </div>
      <div class="caption doux" style="padding:0 6px">La taille des bougies s'adapte toute seule à la durée choisie. Tu peux la changer après, la période reste la même.</div>
      ${ui.etiquette('Raccourcis')}
      <div class="verre carte fd-raccourcis" style="--p:6px"></div>
      <div class="fd-boutons"></div>`;
    const du = corps.querySelector('.fd-du'), au = corps.querySelector('.fd-au');
    du.value = versInput(now - 30 * 86400); au.value = versInput(now);
    du.max = au.max = versInput(now);
    const borner = () => {
      const n = maintenant();
      let a = depuisInput(du.value), z = depuisInput(au.value);
      if (z != null && z > n) { z = n; au.value = versInput(n); }
      if (a != null && a > n) { a = n; du.value = versInput(n); }
      if (a != null && z != null && z < a) au.value = du.value;
      au.min = du.value;
    };
    du.addEventListener('change', borner); au.addEventListener('change', borner);
    const minuit = () => { const d = new Date(); d.setHours(0, 0, 0, 0); return Math.floor(d.getTime() / 1000); };
    const rac = [
      ['Hier', () => [minuit() - 86400, minuit()]],
      ['Les 3 derniers jours', () => [maintenant() - 3 * 86400, maintenant()]],
      ['Les 2 dernières semaines', () => [maintenant() - 14 * 86400, maintenant()]],
      ['Depuis le 1er janvier', () => { const d = new Date(new Date().getFullYear(), 0, 1); return [Math.floor(d.getTime() / 1000), maintenant()]; }],
    ];
    const zr = corps.querySelector('.fd-raccourcis');
    rac.forEach(([lib, f], i) => {
      const b = BG.el('button', 'fd-raccourci', `<span>${esc(lib)}</span>${ic('chevron.right')}`);
      b.type = 'button';
      b.addEventListener('click', () => { const [a, z] = f(); du.value = versInput(a); au.value = versInput(z); borner(); });
      zr.appendChild(b);
      if (i < rac.length - 1) zr.appendChild(BG.el('div', 'separateur'));
    });
    let feuille = null;
    const annuler = BG.el('button', 'bouton-verre', 'Annuler');
    annuler.addEventListener('click', () => feuille.fermer());
    const afficher = ui.boutonOr('Afficher', {
      onclick: () => {
        const a = depuisInput(du.value), z0 = depuisInput(au.value);
        if (a == null || z0 == null) { BG.toast('Choisis deux dates.'); return; }
        let z = Math.min(z0, maintenant());
        const debut = Math.min(a, z);
        const u = unitePour(Math.max(z - debut, 3600));
        if (maintenant() - z < 60) z = 0;
        G.periode = null; G.dates = true;
        G.cadrage = { debut, fin: z };
        feuille.fermer();
        if (u === G.uniteChargee && G.d && G.symboleCharge === G.symbole) { appliquerCadrage(); G.cadrage = null; bornes(); majTout(); }
        else { G.unite = u; ecrire('bg_unite', u); charger(true); }
      },
    });
    corps.querySelector('.fd-boutons').append(annuler, afficher);
    feuille = BG.feuille({ titre: 'Choisir les dates', contenu: corps });
  }

  /* ===================== Plein écran ===================== */
  let P = null;
  function pleinEcran(v) {
    if (v && !P) {
      P = BG.el('div', 'g-plein');
      P.innerHTML = `<div class="gp-barre"><div class="gp-nom"><span class="headline gp-titre"></span><span class="headline mono or gp-prix"></span></div>
        <div class="gp-puces defile-h"></div><span style="flex:1"></span>
        <button class="g-present gp-present" type="button" aria-label="Retour au présent">${ic('forward.end.fill')}</button>
        <button class="gp-fermer" type="button" aria-label="Fermer le plein écran">${ic('xmark')}</button></div>
        <div class="gp-hote"></div>
        <div class="caption2 tres-doux gp-aide">Molette ou pince pour zoomer · glisse pour remonter le temps · survol ou appui long pour la date et le prix</div>`;
      document.body.appendChild(P);
      P.querySelector('.gp-hote').appendChild(M.zone);
      P.querySelector('.gp-fermer').addEventListener('click', () => pleinEcran(false));
      P.querySelector('.gp-present').addEventListener('click', auPresent);
      P._echap = ev => { if (ev.key === 'Escape') pleinEcran(false); };
      document.addEventListener('keydown', P._echap);
      requestAnimationFrame(() => P && P.classList.add('visible'));
      majBarrePlein();
      requestAnimationFrame(dessiner);
      M.zone.focus({ preventScroll: true });
    } else if (!v && P) {
      M.hote.appendChild(M.zone);
      document.removeEventListener('keydown', P._echap);
      const p = P; P = null;
      p.classList.remove('visible');
      setTimeout(() => p.remove(), 300);
      requestAnimationFrame(dessiner);
    }
  }
  function majBarrePlein() {
    if (!P) return;
    const { n } = fenetre();
    P.querySelector('.gp-titre').textContent = nomDe(G.symbole);
    P.querySelector('.gp-prix').textContent = n ? F.prix(+G.d.bougies[n - 1 - G.fin].close) : '';
    P.querySelector('.gp-present').hidden = !(G.fin > 0);
    const z = P.querySelector('.gp-puces');
    z.innerHTML = '';
    UNITES.forEach(u => z.appendChild(ui.pucePetite(LIB_UNITE[u], G.unite === u, { onclick: () => changerUnite(u) })));
    const st = STYLES.find(s => s[0] === G.style) || STYLES[0];
    z.appendChild(ui.pucePetite(st[1], true, { icone: st[2], onclick: () => { const i = STYLES.findIndex(s => s[0] === G.style); changerStyle(STYLES[(i + 1) % STYLES.length][0]); } }));
  }

  /* ===================== Enregistrement ===================== */
  BG.enregistrerEspace('marche', {
    titre: 'Marché',
    sousTitre: 'Les prix en direct et le graphique.',
    icone: 'chart.xyaxis.line',
    rendre(el) {
      if (!M || M.el !== el) construire(el);
      const e = BG.etat;
      if (e) { majSelecteur(e); majPouls(e); }
      charger(false);
      majTout();
    },
  });
  BG.graphique = { etat: G, dessiner, choisirPeriode, changerUnite, changerStyle, pleinEcran };
})();
