/* BillyGold PC — feuille Réglages (copie de ProfilView.swift + ReglagesView.swift de l'app iPhone),
   ses 8 pages, l'aide « J'ai un problème », la page « Ce PC et son robot », et le premier lancement
   (connexion du compte MetaTrader 5, reprise de web/dashboard.html).
   Code contre le contrat window.BG (CONTRAT.md). Aucune librairie. */
(function () {
  'use strict';
  const BG = window.BG = window.BG || {};

  // ------------------------------------------------------------------
  //  Outils
  // ------------------------------------------------------------------
  const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  function el(tag, cls, html) {
    const e = document.createElement(tag);
    if (cls) e.className = cls;
    if (html != null) e.innerHTML = html;
    return e;
  }
  const MOINS = '−', NBSP = ' ';
  function nombre(v, dec) {
    return Number(v || 0).toLocaleString('fr-FR', { minimumFractionDigits: dec, maximumFractionDigits: dec });
  }
  // Format.pct de l'app : « 1,0 % », « +52 % », « −3 % »
  function pct(v, dec = 1, signe = false) {
    const n = Number(v || 0), t = nombre(Math.abs(n), dec) + NBSP + '%';
    return n < 0 ? MOINS + t : (signe && n > 0 ? '+' + t : t);
  }
  function euros(v, dec = 2) { return nombre(v, dec) + NBSP + '€'; }
  const echeanceCourte = e => ({ M30: '30 min', H1: '1 h', H4: '4 h', D1: '1 jour' }[e] || e || '');
  function heure(t) {
    if (!t) return '—';
    const d = new Date(t * 1000);
    return d.toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit', second: '2-digit' });
  }

  // Icônes (SF Symbols redessinés en SVG, remplissage currentColor)
  const T = 'fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round"';
  const BOUCLIER = 'M12 2.3l8 3.2v6.3c0 5-3.4 8.9-8 10.4-4.6-1.5-8-5.4-8-10.4V5.5z';
  const ICONES = {
    'cpu.fill': `<rect x="5.5" y="5.5" width="13" height="13" rx="2.6"/><path d="M9 2.6v2.4M12 2.6v2.4M15 2.6v2.4M9 19v2.4M12 19v2.4M15 19v2.4M2.6 9h2.4M2.6 12h2.4M2.6 15h2.4M19 9h2.4M19 12h2.4M19 15h2.4" ${T} stroke-width="1.8"/><rect x="9.2" y="9.2" width="5.6" height="5.6" rx="1.2" fill="rgba(0,0,0,.28)"/>`,
    'shield.lefthalf.filled': `<path d="${BOUCLIER}" ${T} stroke-width="2"/><path d="M12 3.6v17.4c-3.9-1.5-6.8-5-6.8-9.3V6.3z"/>`,
    'line.3.horizontal.decrease.circle.fill': `<path fill-rule="evenodd" d="M12 2a10 10 0 1 0 0 20 10 10 0 1 0 0-20zM6.5 7.9h11v2.1h-11zM8.5 11h7v2.1h-7zM10.5 14.1h3v2.1h-3z"/>`,
    'bell.badge.fill': `<path d="M11 3.2a6 6 0 0 0-5.6 6v4L3.6 16.6h15.2l-1.6-3.2V12A6.5 6.5 0 0 1 13.4 4 6 6 0 0 0 11 3.2zM8.4 18a2.7 2.7 0 0 0 5.2 0z"/><circle cx="18.2" cy="6.2" r="3.6"/>`,
    'exclamationmark.octagon.fill': `<path fill-rule="evenodd" d="M8 2h8l6 6v8l-6 6H8l-6-6V8zM10.9 6.4h2.2v8.2h-2.2zM10.9 16.3h2.2v2.3h-2.2z"/>`,
    'xmark.octagon.fill': `<path d="M8 2h8l6 6v8l-6 6H8l-6-6V8z" ${T} stroke-width="2"/><path d="M9 9l6 6M15 9l-6 6" ${T} stroke-width="2.2"/>`,
    'person.crop.circle.fill': `<path fill-rule="evenodd" d="M12 2a10 10 0 1 0 0 20 10 10 0 1 0 0-20zM12 6.3a3.6 3.6 0 1 1 0 7.2 3.6 3.6 0 1 1 0-7.2zM5.6 18.1c1.4-2.3 3.7-3.4 6.4-3.4s5 1.1 6.4 3.4A8.7 8.7 0 0 1 12 20.7a8.7 8.7 0 0 1-6.4-2.6z"/>`,
    'bubble.left.and.bubble.right.fill': `<path d="M3 3.5h11a2 2 0 0 1 2 2V12a2 2 0 0 1-2 2H8.2L4.6 17v-3H3a2 2 0 0 1-2-2V5.5a2 2 0 0 1 2-2z"/><path d="M18 7.6h3a2 2 0 0 1 2 2V16a2 2 0 0 1-2 2h-1.4v3L16 18h-4a2 2 0 0 1-2-2v-.4h4.2a3.8 3.8 0 0 0 3.8-3.8z" opacity=".8"/>`,
    'crown.fill': `<path d="M2.8 7.2l4.7 4.2L12 4l4.5 7.4 4.7-4.2-2 11H4.8z"/><rect x="4.8" y="19.4" width="14.4" height="2.2" rx="1"/>`,
    'chevron.right': `<path d="M9 5l7 7-7 7" ${T} stroke-width="3.2"/>`,
    'power': `<path d="M12 2.8v8.4" ${T} stroke-width="2.4"/><path d="M6.6 6.2a7.6 7.6 0 1 0 10.8 0" ${T} stroke-width="2.4"/>`,
    'checkmark.circle.fill': `<circle cx="12" cy="12" r="10"/><path d="M7.4 12.3l3.1 3.1 6.1-6.4" fill="none" stroke="#11130f" stroke-opacity=".75" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>`,
    'checkmark': `<path d="M5 12.5l4.5 4.5L19 7.5" ${T} stroke-width="3"/>`,
    'arrow.triangle.2.circlepath': `<path d="M4.5 11a7.5 7.5 0 0 1 13.2-4.3M19.5 13a7.5 7.5 0 0 1-13.2 4.3" ${T} stroke-width="2.2"/><path d="M18.4 2.8v4.4H14M5.6 21.2v-4.4H10" ${T} stroke-width="2.2"/>`,
    'exclamationmark.shield.fill': `<path fill-rule="evenodd" d="${BOUCLIER}M10.9 6.6h2.2v7.4h-2.2zM10.9 15.6h2.2v2.2h-2.2z"/>`,
    'lock.shield.fill': `<path fill-rule="evenodd" d="${BOUCLIER}M8.6 11h6.8v5.6H8.6zM10 11V9.6a2 2 0 0 1 4 0V11h-1.3V9.6a.7.7 0 0 0-1.4 0V11z"/>`,
    'exclamationmark.triangle.fill': `<path fill-rule="evenodd" d="M12 2.4L1.2 21h21.6zM10.9 9h2.2v6h-2.2zM10.9 16.4h2.2v2.2h-2.2z"/>`,
    'hourglass': `<path d="M6.5 2.5h11M6.5 21.5h11M7.5 2.5c0 4.5 4.5 6 4.5 9.5s-4.5 5-4.5 9.5M16.5 2.5c0 4.5-4.5 6-4.5 9.5s4.5 5 4.5 9.5" ${T} stroke-width="2"/>`,
    'plus.circle.fill': `<path fill-rule="evenodd" d="M12 2a10 10 0 1 0 0 20 10 10 0 1 0 0-20zM10.9 6.8h2.2v4.1h4.1v2.2h-4.1v4.1h-2.2v-4.1H6.8v-2.2h4.1z"/>`,
    'arrow.up': `<path d="M12 19.5V5M5.5 11.2L12 4.7l6.5 6.5" ${T} stroke-width="2.8"/>`,
    'arrow.up.right': `<path d="M7 17L17 7M8.5 7H17v8.5" ${T} stroke-width="2.4"/>`,
    'arrow.clockwise': `<path d="M19.8 12A7.8 7.8 0 1 1 17.5 6.5" ${T} stroke-width="2.4"/><path d="M19.6 3.4v4.8h-4.8" ${T} stroke-width="2.4"/>`,
    'folder.fill': `<path d="M2 6.2a2 2 0 0 1 2-2h5.2l2.2 2.2H20a2 2 0 0 1 2 2V18a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2z"/>`,
    'desktopcomputer': `<path fill-rule="evenodd" d="M3 3.5h18a1.5 1.5 0 0 1 1.5 1.5v11a1.5 1.5 0 0 1-1.5 1.5H3A1.5 1.5 0 0 1 1.5 16V5A1.5 1.5 0 0 1 3 3.5zM3.8 5.8v8.4h16.4V5.8z"/><path d="M9 18.5h6l.6 2.5H8.4z"/>`,
    'lifepreserver.fill': `<path fill-rule="evenodd" d="M12 2a10 10 0 1 0 0 20 10 10 0 1 0 0-20zM12 7.4a4.6 4.6 0 1 0 0 9.2 4.6 4.6 0 1 0 0-9.2z"/>`,
    'book.fill': `<path d="M3 4.5C5.8 3.8 8.8 4 11 5.6V20c-2.2-1.4-5.2-1.6-8-1zM21 4.5c-2.8-.7-5.8-.5-8 1.1V20c2.2-1.4 5.2-1.6 8-1z"/>`,
    'eye': `<path d="M1.8 12S5.5 5 12 5s10.2 7 10.2 7-3.7 7-10.2 7S1.8 12 1.8 12z" ${T} stroke-width="2"/><circle cx="12" cy="12" r="3.2"/>`,
    'xmark': `<path d="M6 6l12 12M18 6L6 18" ${T} stroke-width="2.6"/>`,
    'minus': `<path d="M5 12h14" ${T} stroke-width="2.4"/>`,
    'plus': `<path d="M12 5v14M5 12h14" ${T} stroke-width="2.4"/>`,
    'clock': `<circle cx="12" cy="12" r="9.2" ${T} stroke-width="2"/><path d="M12 7v5.3l3.4 2" ${T} stroke-width="2"/>`,
    'doc.text': `<path d="M6 2.5h8.5L19 7v14.5H6z M14 2.5V7.5h5M9 12h7M9 15.5h7M9 19h4" ${T} stroke-width="1.9"/>`,
    'wifi.exclamationmark': `<path d="M2.5 9a14 14 0 0 1 19 0M5.8 12.5a9.2 9.2 0 0 1 12.4 0" ${T} stroke-width="2.2"/><path d="M12 14.2v3.2" ${T} stroke-width="2.4"/><circle cx="12" cy="20.3" r="1.3"/>`,
  };
  function ic(nom, taille = 18) {
    const corps = ICONES[nom];
    if (!corps && BG.icone) { try { return BG.icone(nom); } catch (e) { /* rien */ } }
    return `<svg width="${taille}" height="${taille}" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">${corps || ''}</svg>`;
  }

  // Réseau : passe par le socle quand il est là, sinon fetch direct.
  async function poster(route, corps) {
    if (BG.post) return BG.post(route, corps);
    const r = await fetch(route, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corps || {}) });
    return r.json();
  }
  const toast = t => { if (BG.toast) BG.toast(t); };
  async function confirmer(o) {
    if (BG.confirmer) return BG.confirmer(o);
    return window.confirm((o.titre || '') + (o.message ? '\n\n' + o.message : ''));
  }

  // ------------------------------------------------------------------
  //  Réglages : valeurs (mêmes défauts que Reglages / serveur.py)
  // ------------------------------------------------------------------
  const DEFAUTS = { echeance: 'H4', actif: true, risque_pct: 1.0, perte_max_jour_pct: 3.0, pause_annonces: true, annonces_minutes: 30,
    horaires: { actif: false, debut: 8, fin: 22 }, marches: { XAUUSD: true }, alertes: true, resumes: true, mode: 'equipe', securiser: true };
  function R() {
    const r = BG.reglages || (BG.etat && BG.etat.reglages) || {};
    return Object.assign({}, DEFAUTS, r, { horaires: Object.assign({}, DEFAUTS.horaires, r.horaires || {}), marches: Object.assign({}, r.marches || DEFAUTS.marches) });
  }
  const E = () => BG.etat || {};
  const MT5 = () => E().mt5 || null;
  const ORDRE_MARCHES = ['BTCUSD', 'XAUUSD', 'XAGUSD', 'US30', 'US500', 'USTEC', 'DE40', 'EURUSD', 'USDCHF', 'USDJPY', 'AUDUSD'];
  const NOMS_MARCHES = { BTCUSD: 'Bitcoin', XAUUSD: 'Or', XAGUSD: 'Argent', US30: 'Dow Jones', US500: 'S&P 500', USTEC: 'Nasdaq', DE40: 'DAX',
    EURUSD: 'Euro / Dollar', USDCHF: 'Dollar / Franc suisse', USDJPY: 'Dollar / Yen', AUDUSD: 'Dollar australien' };

  // Envoi + bandeau « Enregistrement… » / « ✓ Enregistré » (20 s), comme Moteur.enregistrer
  const envoi = { encours: false, confirmation: 0 };
  async function envoyer(partiel) {
    if (!BG.reglages) BG.reglages = R();
    Object.assign(BG.reglages, partiel);          // mise à jour optimiste, tout de suite
    envoi.encours = true; repeindre();
    try {
      const rep = BG.envoyerReglages ? await BG.envoyerReglages(partiel) : await poster('../api/reglages', BG.reglages);
      if (rep && rep.ok === false) { toast(rep.message || 'Pas enregistré.'); }
      else envoi.confirmation = Date.now();
    } catch (e) {
      toast('Pas enregistré : le robot ne répond pas.');
    }
    envoi.encours = false; repeindre();
    setTimeout(repeindre, 20200);
  }

  // Zones « vivantes » : repeintes à chaque nouvel état, sauf pendant une saisie.
  const vivantes = new Set();
  function vivante(conteneur, peindre) {
    const v = { el: conteneur, peindre };
    vivantes.add(v);
    peindre(conteneur);
    return conteneur;
  }
  function repeindre() {
    vivantes.forEach(v => {
      if (!v.el.isConnected) return;   // page cachée (pile de navigation) : on la repeindra à son retour
      const a = document.activeElement;
      if (a && v.el.contains(a) && (a.tagName === 'INPUT' || a.tagName === 'TEXTAREA')) return;
      v.peindre(v.el);
    });
  }

  // ------------------------------------------------------------------
  //  Composants (Theme.swift)
  // ------------------------------------------------------------------
  function carte(cls = '') { return el('div', 'rg-verre rg-carte ' + cls); }
  const titre = (t, s) => `<div class="rg-titre"><b>${esc(t)}</b>${s ? `<span>${esc(s)}</span>` : ''}</div>`;
  function interrupteur(contenuHtml, valeur, changer, opts = {}) {
    const l = el('div', 'rg-toggle');
    l.innerHTML = `<div class="rg-toggle-label">${contenuHtml}</div>`;
    const s = el('button', 'rg-switch' + (opts.or ? ' or' : ''));
    s.type = 'button'; s.setAttribute('role', 'switch'); s.setAttribute('aria-checked', valeur ? 'true' : 'false');
    if (opts.aria) s.setAttribute('aria-label', opts.aria);
    const basculer = () => { const v = s.getAttribute('aria-checked') !== 'true'; s.setAttribute('aria-checked', v ? 'true' : 'false'); changer(v); };
    s.addEventListener('click', ev => { ev.stopPropagation(); basculer(); });
    l.addEventListener('click', basculer);
    l.appendChild(s);
    return l;
  }
  function puces(options) {
    const d = el('div', 'rg-puces');
    options.forEach(o => {
      const b = el('button', 'rg-puce' + (o.choisi ? ' choisi' : ''), esc(o.t));
      b.type = 'button'; b.setAttribute('aria-pressed', o.choisi ? 'true' : 'false');
      b.addEventListener('click', o.fn);
      d.appendChild(b);
    });
    return d;
  }
  function boutonVerre(texte, icone, teinte, fn) {
    const b = el('button', 'rg-btn-verre ' + (teinte || ''), (icone ? ic(icone, 17) : '') + `<span>${esc(texte)}</span>`);
    b.type = 'button'; if (fn) b.addEventListener('click', fn);
    return b;
  }
  function boutonOr(texte, icone, fn, danger) {
    const b = el('button', 'rg-btn-or' + (danger ? ' danger' : ''), (icone ? ic(icone, 18) : '') + `<span>${esc(texte)}</span>`);
    b.type = 'button'; if (fn) b.addEventListener('click', fn);
    return b;
  }
  function stepper(texte, val, min, max, changer) {
    const d = el('div', 'rg-stepper', `<span>${esc(texte)}</span>`);
    const g = el('div', 'rg-stepper-btns');
    const m = el('button', '', ic('minus', 16)), p = el('button', '', ic('plus', 16));
    m.type = p.type = 'button'; m.setAttribute('aria-label', 'Moins'); p.setAttribute('aria-label', 'Plus');
    if (val <= min) m.disabled = true;
    if (val >= max) p.disabled = true;
    m.addEventListener('click', () => changer(Math.max(min, val - 1)));
    p.addEventListener('click', () => changer(Math.min(max, val + 1)));
    g.append(m, p); d.appendChild(g);
    return d;
  }
  const label = (texte, icone, couleur) => `<div class="rg-label ${couleur || ''}">${ic(icone, 16)}<span>${esc(texte)}</span></div>`;
  const PIED = "Tous les chiffres viennent de tests sur l'historique du courtier (période récente non vue pendant le réglage). Le passé ne garantit pas l'avenir. Compte démo : aucun argent réel.";

  // ------------------------------------------------------------------
  //  Menu Réglages (ProfilView)
  // ------------------------------------------------------------------
  const C = (a, b) => `linear-gradient(135deg, ${a}, ${b})`;
  function rubriques() {
    const r = R(), m = MT5();
    const filtres = [r.pause_annonces ? 'pause annonces' : null, r.horaires.actif ? `${r.horaires.debut} h → ${r.horaires.fin} h` : null].filter(Boolean).join(' · ') || 'Aucun filtre';
    const compte = m && m.configure && m.login ? `Compte MT5 n° ${m.login} · changer` : 'Aucun compte MT5 · brancher';
    return [
      { id: 'Robot', titre: 'Robot', icone: 'cpu.fill', fond: C('#FFDB73', '#DB8C1A'), ombre: '#DB8C1A', etat: r.actif ? `Actif · ${r.mode === 'equipe' ? 'équipe' : 'simple'}` : 'En pause' },
      { id: 'Risque', titre: 'Risque', icone: 'shield.lefthalf.filled', fond: C('#739EFF', '#335CF2'), ombre: '#335CF2', etat: `${pct(r.risque_pct, 1)} par trade · max ${pct(r.perte_max_jour_pct, 0)}/jour` },
      { id: 'Filtres', titre: 'Filtres', icone: 'line.3.horizontal.decrease.circle.fill', fond: C('#BF80FF', '#8040F2'), ombre: '#8040F2', etat: filtres },
      { id: 'Notifications', titre: 'Alertes', icone: 'bell.badge.fill', fond: C('#FF8C66', '#F24D40'), ombre: '#F24D40', etat: r.alertes ? 'Activées' : 'Coupées' },
      { id: 'Urgence', titre: 'Urgence', icone: 'exclamationmark.octagon.fill', fond: C('#FF6666', '#CC1A26'), ombre: '#CC1A26', etat: 'Tout fermer · tout couper' },
      { id: 'Mon compte', titre: 'Mon compte', icone: 'person.crop.circle.fill', fond: C('#8CD973', '#33A64D'), ombre: '#33A64D', etat: compte },
      { id: 'Messages', titre: 'Messages', icone: 'bubble.left.and.bubble.right.fill', fond: C('#66CCFF', '#2680F2'), ombre: '#2680F2', etat: 'Aide et problèmes',
        alerte: !!(m && m.erreur) },
      { id: 'Admin', titre: 'Admin', icone: 'crown.fill', fond: C('#FFCC4D', '#E6731A'), ombre: '#E6731A', etat: 'Ce PC et son robot' },
    ];
  }

  function carteProfil() {
    const e = E(), m = MT5() || {}, btc = e.marche === 'btc', reel = !!m.reel;
    const ident = m.login ? `Compte n° ${m.login}` : 'BillyGold PC';
    const d = el('div', 'rg-verre rg-profil');
    d.innerHTML = `
      <div class="rg-avatar" aria-hidden="true">${ic('desktopcomputer', 40)}</div>
      <div class="rg-ident">${esc(ident)}</div>
      <div class="rg-sousident">
        <span class="${reel ? 'reel' : ''}">${btc ? '₿' : '🥇'} ${btc ? 'Bitcoin' : 'Or'} · compte ${reel ? 'RÉEL' : 'démo'}</span>
        <span class="rg-badge">Sur ce PC</span>
      </div>`;
    return d;
  }

  function peindreMenu(f) {
    return function (zone) {
      const premiere = !zone.dataset.peint;
      zone.dataset.peint = '1';
      zone.innerHTML = '';
      zone.classList.toggle('rg-anim', premiere);
      zone.appendChild(carteProfil());
      const et = el('div', 'rg-etiquette', 'Réglages'); et.style.cssText = 'padding:8px 0 0 4px';
      zone.appendChild(et);
      rubriques().forEach(r => {
        const b = el('button', 'rg-ligne rg-verre');
        b.type = 'button';
        b.innerHTML = `
          <div class="rg-icone" style="background:${r.fond};box-shadow:0 4px 14px ${r.ombre}8c">${ic(r.icone, 21)}</div>
          <div class="rg-textes"><b>${esc(r.titre)}</b><span class="${r.alerte ? 'or' : ''}">${esc(r.etat)}</span></div>
          <span class="rg-chevron">${ic('chevron.right', 14)}</span>`;
        b.addEventListener('click', () => ouvrirRubrique(f, r.id));
        zone.appendChild(b);
      });
      zone.appendChild(el('div', 'rg-pied', "BillyGold 2. Le passé ne garantit pas l'avenir ; le trading comporte des risques de perte."));
    };
  }

  let feuilleOuverte = null;
  BG.ouvrirReglages = function (rubrique) {
    brancherEvenements();
    vivantes.forEach(v => { if (!v.el.isConnected) vivantes.delete(v); });   // restes d'une feuille fermée
    const zone = el('div', 'rg-racine rg-menu');
    let f;
    if (BG.feuille) f = BG.feuille({ titre: '', contenu: zone });
    else { document.body.appendChild(zone); f = { el: zone, fermer() { zone.remove(); } }; }
    feuilleOuverte = f;
    vivante(zone, peindreMenu(f));
    if (rubrique) ouvrirRubrique(f, rubrique);
    return f;
  };

  const PAGES = {
    'Robot': { titre: 'Robot', faire: pageRobot },
    'Risque': { titre: 'Risque', faire: pageRisque },
    'Filtres': { titre: 'Filtres', faire: pageFiltres },
    'Notifications': { titre: 'Notifications', faire: pageAlertes },
    'Alertes': { titre: 'Notifications', faire: pageAlertes },
    'Urgence': { titre: 'Urgence', faire: pageUrgence },
    'Mon compte': { titre: 'Mon compte', faire: pageCompte },
    'Messages': { titre: 'J’ai un problème', faire: pageAide },
    'Aide': { titre: 'J’ai un problème', faire: pageAide },
    'Admin': { titre: 'Admin', faire: pageAdmin },
  };
  function ouvrirRubrique(f, id) {
    const p = PAGES[id]; if (!p) return;
    const contenu = el('div', 'rg-racine rg-page rg-anim');
    p.faire(contenu, f);
    if (BG.page) BG.page(f, { titre: p.titre, contenu });
    else (f.el || document.body).appendChild(contenu);
  }

  // Bandeau « Enregistré » commun aux pages de réglages
  function statut() {
    return vivante(el('div', 'rg-statut'), z => {
      if (envoi.confirmation && Date.now() - envoi.confirmation < 20000) {
        z.innerHTML = `<div class="rg-verre rg-carte p14">${label('Enregistré · le robot applique dans quelques secondes', 'checkmark.circle.fill', 'vert')}</div>`;
      } else if (envoi.encours) {
        z.innerHTML = `<div class="rg-verre rg-carte p14">${label('Enregistrement…', 'arrow.triangle.2.circlepath', 'doux')}</div>`;
      } else z.innerHTML = '';
    });
  }
  const pied = () => el('div', 'rg-pied', esc(PIED));

  // ------------------------------------------------------------------
  //  Page « Robot »
  // ------------------------------------------------------------------
  function pageRobot(z) {
    z.appendChild(statut());
    z.appendChild(vivante(el('div', 'rg-racine'), zone => {
      zone.innerHTML = '';
      const r = R(), e = E();
      const c1 = carte();
      c1.appendChild(interrupteur(titre('Robot actif', 'En pause, il ne prend plus de nouvelle position. Les positions ouvertes gardent leur stop et leur objectif.'),
        r.actif, v => envoyer({ actif: v }), { aria: 'Robot actif' }));
      zone.appendChild(c1);
      if (e.marche === 'btc') {
        const c = carte('p14'); c.innerHTML = `<div class="rg-caption" style="font-size:13px">Équipe Bitcoin : Bollinger (4 h), ADX (4 h) et Élan (1 jour), choisies par le labo. Le BTC se trade 24 h/24, 7 j/7. Compte démo BlackBull séparé de l'or.</div>`;
        zone.appendChild(c);
        return;
      }
      const equipe = r.mode === 'equipe';
      const c2 = carte();
      c2.insertAdjacentHTML('beforeend', titre('Façon de trader', "Équipe : 3 tactiques travaillent en même temps sur l'or et se partagent le risque. Simple : une seule tactique (l'ancienne)."));
      c2.appendChild(puces([{ t: 'Équipe', choisi: equipe, fn: () => envoyer({ mode: 'equipe' }) }, { t: 'Simple', choisi: !equipe, fn: () => envoyer({ mode: 'simple' }) }]));
      if (equipe) c2.appendChild(el('div', 'rg-caption2', "L'équipe existe en 1 h et en 4 h. En 30 min, le robot repasse en simple."));
      zone.appendChild(c2);

      const c3 = carte();
      c3.insertAdjacentHTML('beforeend', titre('Taille des bougies', 'Le robot analyse le marché à chaque fin de bougie. Chaque marché utilise ses réglages testés pour cette taille.'));
      c3.appendChild(puces([['M30', '30 min'], ['H1', '1 h'], ['H4', '4 h']].map(([k, t]) => ({ t, choisi: r.echeance === k, fn: () => envoyer({ echeance: k }) }))));
      const s = ((e.marches || {}).XAUUSD || {}).verification;
      if (s) c3.appendChild(el('div', 'rg-caption', esc(`Or en ${echeanceCourte(r.echeance)} : ${pct(s.rend, 0, true)} · perte max ${pct(s.dd, 1)} · ${s.n} trades`)));
      c3.appendChild(el('div', 'rg-caption2 or', equipe ? 'Équipe en 4 h : la plus régulière en test.' : '4 h est le plus solide en test.'));
      zone.appendChild(c3);

      const c4 = carte();
      c4.insertAdjacentHTML('beforeend', titre('Marchés', 'Une position maximum par marché, 3 au total. Seuls les marchés qui ont passé les tests sont proposés.'));
      const ms = e.marches || {};
      ORDRE_MARCHES.filter(k => ms[k]).forEach(k => {
        const info = ms[k], v = info.verification;
        const html = `<div class="rg-nom">${esc(info.nom || NOMS_MARCHES[k] || k)}${k === 'XAUUSD' ? '<span class="rg-conseille">CONSEILLÉ</span>' : ''}</div>` +
          (v ? `<div class="rg-caption" style="margin-top:3px">${esc(`${echeanceCourte(info.echeance)} · ${pct(v.rend, 0, true)} · perte max ${pct(v.dd, 1)}`)}</div>` : '');
        const ligne = interrupteur(html, !!r.marches[k], val => envoyer({ marches: Object.assign({}, R().marches, { [k]: val }) }), { aria: info.nom || k });
        ligne.classList.add('rg-marche');
        c4.appendChild(ligne);
      });
      zone.appendChild(c4);
    }));
    z.appendChild(pied());
  }

  // ------------------------------------------------------------------
  //  Page « Risque » (+ plafonds du compte réel)
  // ------------------------------------------------------------------
  // Défauts du robot PC (robot_pc.py PLAFONDS_DEFAUT)
  const PLAFONDS_PC = { perte_max_trade: 20, perte_max_jour: 50, lot_max: 0.1, part_max_pct: 5 };
  function plafondsReel() {
    const bloc = el('div', 'rg-plafonds');
    const st = { change: false, champs: {} };
    const nb = t => { const v = parseFloat(String(t).replace(',', '.').trim()); return isFinite(v) && /^\s*[0-9]+([.,][0-9]*)?\s*$/.test(String(t)) ? v : null; };
    const capital = () => Number(E().equity || 0);
    function limites() {
      const m = MT5() || {};
      return Object.assign({}, PLAFONDS_PC, (R().plafonds || {}), m.limites || {});
    }
    const fmt = v => (v === Math.round(v) ? String(Math.round(v)) : nombre(v, 2).replace(/\s/g, ''));
    bloc.innerHTML = `
      <div class="rg-titre-reel">${ic('exclamationmark.shield.fill', 16)}<span>COMPTE RÉEL — argent réel</span></div>
      <div class="rg-caption">Tes pertes maximum. Le robot calcule la perte au stop AVANT chaque trade : si elle dépasse une de ces limites, il réduit la taille ou ne fait pas le trade.</div>
      <div class="rg-caption" data-capital style="font-weight:700;color:#fff"></div>`;
    const defs = [
      ['trade', 'Perte max par trade', '€', 'perte_max_trade'],
      ['part', 'Part max du compte par trade', '%', 'part_max_pct'],
      ['jour', 'Perte max par jour', '€', 'perte_max_jour'],
      ['lot', 'Taille max d’une position', 'lot', 'lot_max'],
    ];
    defs.forEach(([k, t, u]) => {
      const d = el('div', 'rg-champ-pl');
      d.innerHTML = `<div class="l"><span>${esc(t)}</span><input inputmode="decimal" aria-label="${esc(t)}" placeholder="0"><span class="u">${u}</span></div><small></small>`;
      st.champs[k] = { input: d.querySelector('input'), aide: d.querySelector('small') };
      d.querySelector('input').addEventListener('input', () => { st.change = true; maj(); });
      bloc.appendChild(d);
    });
    const garde = el('div'); bloc.appendChild(garde);
    const bouton = boutonVerre('Enregistrer mes pertes max', 'checkmark.circle.fill', 'rouge', async () => {
      const v = k => nb(st.champs[k].input.value);
      bouton.disabled = true;
      await envoyer({ plafonds: { perte_max_trade: v('trade') ?? 20, perte_max_jour: v('jour') ?? 50, lot_max: v('lot') ?? 0.1, part_max_pct: v('part') ?? 5 } });
      st.change = false; maj();
    });
    bloc.appendChild(bouton);
    function charger() {
      const l = limites();
      st.champs.trade.input.value = fmt(Number(l.perte_max_trade));
      st.champs.jour.input.value = fmt(Number(l.perte_max_jour));
      st.champs.lot.input.value = nombre(Number(l.lot_max), 2).replace(/\s/g, '');
      st.champs.part.input.value = fmt(Number(l.part_max_pct));
    }
    function maj() {
      const cap = capital(), v = k => nb(st.champs[k].input.value);
      bloc.querySelector('[data-capital]').textContent = cap > 0 ? `Ton compte : ${euros(cap)}` : '';
      bloc.querySelector('[data-capital]').style.display = cap > 0 ? '' : 'none';
      const p = x => (x != null && cap > 0 ? `= ${nombre(x / cap * 100, 1)} % de ton compte` : '');
      st.champs.trade.aide.textContent = p(v('trade'));
      st.champs.jour.aide.textContent = p(v('jour'));
      st.champs.part.aide.textContent = cap > 0 ? `= ${euros(cap * (v('part') ?? 10) / 100)} avec ton compte` : '';
      st.champs.lot.aide.textContent = '';
      Object.values(st.champs).forEach(c => { c.aide.style.display = c.aide.textContent ? '' : 'none'; });
      const t = v('trade');
      garde.innerHTML = t != null ? label(`Un trade ne pourra jamais te faire perdre plus de ${euros(cap > 0 ? Math.min(t, cap * (v('part') ?? 10) / 100) : t)}`, 'lock.shield.fill', 'vert') : '';
      bouton.style.display = st.change ? '' : 'none';
      bouton.disabled = ['trade', 'jour', 'lot', 'part'].some(k => v(k) == null);
    }
    charger(); maj();
    // Nouvel état : on ne réécrit les champs que si la personne n'a rien changé.
    vivantes.add({ el: bloc, peindre() { if (!st.change) charger(); maj(); } });
    return bloc;
  }

  function pageRisque(z) {
    z.appendChild(statut());
    const m = MT5();
    if (m && m.reel) z.appendChild(plafondsReel());
    z.appendChild(vivante(el('div', 'rg-racine'), zone => {
      zone.innerHTML = '';
      const r = R();
      const c = carte('e14');
      c.insertAdjacentHTML('beforeend', titre('Risque par trade', 'Part du compte perdue si le stop-loss est touché.'));
      c.appendChild(puces([0.5, 1.0, 2.0].map(v => ({ t: pct(v, v === 0.5 ? 1 : 0), choisi: Number(r.risque_pct) === v, fn: () => envoyer({ risque_pct: v }) }))));
      c.appendChild(interrupteur(titre('Sécuriser les gains', "Quand un trade a bien avancé (1,5 × la volatilité), le robot encaisse la moitié et remonte le stop au prix d'entrée : ce trade ne peut plus finir en perte. En test : un peu moins de gains, mais des baisses bien plus petites."),
        r.securiser, v => envoyer({ securiser: v }), { aria: 'Sécuriser les gains' }));
      c.insertAdjacentHTML('beforeend', titre('Perte max par jour', "Au-delà, plus aucune nouvelle position jusqu'au lendemain."));
      c.appendChild(puces([2.0, 3.0, 5.0].map(v => ({ t: pct(v, 0), choisi: Number(r.perte_max_jour_pct) === v, fn: () => envoyer({ perte_max_jour_pct: v }) }))));
      zone.appendChild(c);
    }));
    z.appendChild(pied());
  }

  // ------------------------------------------------------------------
  //  Page « Filtres »
  // ------------------------------------------------------------------
  function pageFiltres(z) {
    z.appendChild(statut());
    z.appendChild(vivante(el('div', 'rg-racine'), zone => {
      zone.innerHTML = '';
      const r = R(), h = r.horaires;
      const c1 = carte();
      c1.appendChild(interrupteur(titre('Pause pendant les annonces', 'Pas de nouvelle position autour des grosses annonces (Fed, emploi US, BCE…) sur la devise du marché.'),
        r.pause_annonces, v => envoyer({ pause_annonces: v }), { aria: 'Pause pendant les annonces' }));
      if (r.pause_annonces) c1.appendChild(puces([15, 30, 60].map(v => ({ t: `±${v} min`, choisi: Number(r.annonces_minutes) === v, fn: () => envoyer({ annonces_minutes: v }) }))));
      zone.appendChild(c1);
      const c2 = carte();
      c2.appendChild(interrupteur(titre('Horaires de trading', "Le robot n'ouvre de position que dans ce créneau (heure de Paris)."),
        h.actif, v => envoyer({ horaires: Object.assign({}, R().horaires, { actif: v }) }), { aria: 'Horaires de trading' }));
      if (h.actif) {
        c2.appendChild(stepper(`De ${h.debut} h`, Number(h.debut), 0, 23, v => envoyer({ horaires: Object.assign({}, R().horaires, { debut: v }) })));
        c2.appendChild(stepper(`À ${h.fin} h`, Number(h.fin), 1, 24, v => envoyer({ horaires: Object.assign({}, R().horaires, { fin: v }) })));
      }
      zone.appendChild(c2);
    }));
    z.appendChild(pied());
  }

  // ------------------------------------------------------------------
  //  Page « Notifications » (menu « Alertes »)
  //  « Trades en direct » (Live Activity de l'iPhone) devient une
  //  notification Windows sur ce PC, réglée dans ce navigateur.
  // ------------------------------------------------------------------
  const CLE_LIVE = 'bg_notif_pc';
  const liveActif = () => { try { return localStorage.getItem(CLE_LIVE) === '1'; } catch (e) { return false; } };
  async function changerLive(v) {
    if (v) {
      if (!('Notification' in window)) { toast('Ce navigateur ne sait pas afficher de notifications.'); v = false; }
      else if (Notification.permission !== 'granted') {
        const p = await Notification.requestPermission().catch(() => 'denied');
        if (p !== 'granted') { toast('Notifications refusées : autorise-les pour ce site dans le navigateur.'); v = false; }
      }
    }
    try { localStorage.setItem(CLE_LIVE, v ? '1' : '0'); } catch (e) { /* rien */ }
    repeindre();
  }
  function pageAlertes(z) {
    z.appendChild(statut());
    z.appendChild(vivante(el('div', 'rg-racine'), zone => {
      zone.innerHTML = '';
      const r = R();
      const c = carte('e14');
      c.appendChild(interrupteur(titre('Alertes de trades', 'Une notification (ntfy + Telegram) à chaque trade ouvert ou fermé, avec le montant.'), r.alertes, v => envoyer({ alertes: v }), { aria: 'Alertes de trades' }));
      c.appendChild(interrupteur(titre('Résumés', 'Le bilan du jour à 22 h (lundi au vendredi) et le bilan de la semaine le dimanche à 19 h.'), r.resumes, v => envoyer({ resumes: v }), { aria: 'Résumés' }));
      c.appendChild(interrupteur(titre('Trades en direct', 'Une notification sur ce PC à chaque trade ouvert ou fermé, avec le montant, tant que BillyGold est ouvert dans le navigateur.'), liveActif(), changerLive, { aria: 'Trades en direct' }));
      zone.appendChild(c);
    }));
    z.appendChild(pied());
  }

  // Notifications locales (Notifs.swift) : nouvelles positions / trades fermés
  const vus = { pos: null, trades: null };
  function surveillerTrades(e) {
    if (!e) return;
    const pos = e.positions || [], tr = e.trades || [];
    const clePos = p => String(p.ticket), cleTr = t => String(t.ticket || [t.t, t.sens, t.entree, t.sortie, t.pnl].join('|'));
    if (vus.pos === null) { vus.pos = new Set(pos.map(clePos)); vus.trades = new Set(tr.map(cleTr)); return; }
    const actif = liveActif() && 'Notification' in window && Notification.permission === 'granted';
    const dev = e.devise === 'USD' ? '$' : '€';
    pos.forEach(p => {
      if (vus.pos.has(clePos(p))) return;
      vus.pos.add(clePos(p));
      if (actif) new Notification(`${p.sens === 1 || p.sens === 'ACHAT' ? '🟢 ACHAT' : '🔴 VENTE'} ${p.nom || 'Or'} · ${nombre(p.taille, 2)} lot`,
        { body: `Entrée ${p.entree} · stop ${p.sl || '—'} · objectif ${p.tp || '—'}`, tag: 'bg-pos-' + clePos(p) });
    });
    tr.forEach(t => {
      if (vus.trades.has(cleTr(t))) return;
      vus.trades.add(cleTr(t));
      const v = Number(t.pnl || 0);
      if (actif) new Notification(`${v >= 0 ? '✅' : '❌'} ${v >= 0 ? '+' : MOINS}${nombre(Math.abs(v), 2)} ${dev} · ${t.nom || 'Or'}`,
        { body: `${t.sens || ''} ${t.entree || ''} → ${t.sortie || ''} · ${t.raison || ''}`, tag: 'bg-tr-' + cleTr(t) });
    });
  }

  // ------------------------------------------------------------------
  //  Page « Urgence »
  // ------------------------------------------------------------------
  function pageUrgence(z) {
    z.appendChild(statut());
    const c = carte();
    const rangee = el('div', 'rg-rangee');
    rangee.appendChild(boutonVerre('Tout fermer', 'xmark.octagon.fill', '', async () => {
      if (await confirmer({ titre: 'Fermer toutes les positions du robot ?', message: '', bouton: 'Tout fermer', danger: true })) commander('fermer_tout');
    }));
    rangee.appendChild(boutonVerre('Tout couper', 'power', 'rouge', async () => {
      if (await confirmer({ titre: 'Tout fermer ET mettre le robot en pause ?', message: '', bouton: 'Tout couper', danger: true })) commander('tout_couper');
    }));
    c.appendChild(rangee);
    c.appendChild(el('div', 'rg-caption2', '« Tout fermer » ferme toutes les positions. « Tout couper » ferme tout et met le robot en pause.'));
    z.appendChild(c);
    z.appendChild(pied());
  }
  async function commander(action) {
    try {
      if (BG.commande) await BG.commande({ action });
      else { const j = await poster('../api/commande', { action }); toast(j.message || 'Commande envoyée.'); }
    } catch (e) { toast("Le robot n'a pas répondu."); }
  }

  // ------------------------------------------------------------------
  //  Page « Mon compte » (PC) : le compte MetaTrader 5 de ce PC
  // ------------------------------------------------------------------
  function statutMt5(m) {
    if (!m || !m.configure) return label('Aucun compte MetaTrader 5 branché sur ce PC.', 'exclamationmark.triangle.fill', 'orange');
    if (m.refus_reel) return label('Ce compte MT5 n’est pas un compte démo : le robot refuse.', 'exclamationmark.triangle.fill', 'rouge');
    if (m.connexion_ko) return label((m.erreur && m.erreur.titre) || 'Connexion MT5 impossible : numéro, mot de passe ou serveur faux.', 'exclamationmark.triangle.fill', 'rouge');
    if (m.connecte) return label(`Compte ${m.reel ? 'RÉEL' : 'démo'} ${m.login || ''} branché (${m.serveur || ''})`, 'checkmark.circle.fill', 'vert');
    return label(`Le robot se connecte au compte ${m.login || ''}…`, 'hourglass', 'doux');
  }
  function pageCompte(z, f) {
    z.appendChild(vivante(el('div', 'rg-racine'), zone => {
      zone.innerHTML = '';
      const m = MT5() || {};
      const c = carte('e10');
      c.insertAdjacentHTML('beforeend', `<div style="font-size:15px"><span style="color:var(--rg-doux)">Ce PC : </span><b>compte MetaTrader 5</b></div>`);
      c.insertAdjacentHTML('beforeend', statutMt5(m));
      if (m.configure) {
        c.insertAdjacentHTML('beforeend', `
          <div class="rg-separateur"></div>
          <div class="rg-lv"><span>Numéro</span><b>${esc(m.login || '—')}</b></div>
          <div class="rg-lv"><span>Serveur</span><b>${esc(m.serveur || '—')}</b></div>
          <div class="rg-lv"><span>Connecté</span><b class="${m.connecte ? 'vert' : 'rouge'}">${m.connecte ? 'Oui' : 'Non'}</b></div>
          <div class="rg-lv"><span>Type</span><b class="${m.reel ? 'rouge' : ''}">${m.reel ? 'RÉEL — argent réel' : 'Démo — argent fictif'}</b></div>
          <div class="rg-lv"><span>Algo Trading</span><b class="${m.algo === false ? 'rouge' : m.algo ? 'vert' : ''}">${m.algo === false ? 'Coupé dans MetaTrader' : m.algo ? 'Autorisé' : '—'}</b></div>`);
      }
      c.appendChild(el('div', 'rg-separateur'));
      c.appendChild(boutonVerre(m.configure ? 'Changer de compte' : 'Brancher un compte MT5', m.configure ? 'arrow.triangle.2.circlepath' : 'plus.circle.fill', 'orfonce', () => {
        if (f && f.fermer) f.fermer();
        changerDeCompte();
      }));
      c.appendChild(el('div', 'rg-caption', m.reel_autorise
        ? 'Compte réel autorisé sur ce PC : tes pertes max se règlent dans Risque. Le mot de passe reste sur ce PC et n’est envoyé qu’à MetaTrader.'
        : 'Un seul compte par PC. Le robot refuse tout compte réel sauf si tu l’autorises dans le formulaire. Le mot de passe reste sur ce PC et n’est envoyé qu’à MetaTrader.'));
      c.lastChild.style.color = 'var(--rg-tres-doux)';
      if (m.configure) {
        c.appendChild(boutonVerre('Oublier ce compte', 'xmark', '', async () => {
          const ok = await confirmer({ titre: 'Oublier ce compte MetaTrader 5 ?',
            message: 'Le robot s’arrête et le mot de passe est effacé de ce PC. Les positions restent ouvertes chez MT5.', bouton: 'Oublier', danger: true });
          if (!ok) return;
          try {
            const j = await poster('../api/oublier-compte', {});
            toast((j && j.message) || 'Compte retiré.');
            if (j && j.ok !== false) { if (f && f.fermer) f.fermer(); }
          } catch (e) { toast("Le robot n'a pas répondu."); }
          if (BG.charger) BG.charger();
        }));
      }
      zone.appendChild(c);
    }));
  }

  // ------------------------------------------------------------------
  //  Page « Messages » (PC) : « J'ai un problème » adapté
  // ------------------------------------------------------------------
  const DEPOT = 'https://github.com/billy770013/billygold/issues';
  function pageAide(z) {
    z.insertAdjacentHTML('beforeend', `<div class="rg-aide-sous">Explique ce qui ne va pas. Ici, pas de serveur central : tes réglages et ton compte restent sur ce PC. Commence par le dépannage ci-dessous ; si ça ne suffit pas, ouvre une demande d’aide publique sur GitHub.</div>`);
    // Dernières erreurs du robot
    z.appendChild(vivante(el('div', 'rg-racine'), zone => {
      const m = MT5() || {}, e = E();
      zone.innerHTML = '';
      const c = carte('e10');
      c.insertAdjacentHTML('beforeend', `<div class="rg-etiquette">Ce que dit le robot</div>`);
      if (m.erreur) {
        c.insertAdjacentHTML('beforeend', `<div class="rg-erreur"><b>${esc(m.erreur.titre)}</b><span>${esc(m.erreur.conseil)}</span></div>`);
      } else if (m.configure && m.connecte) {
        c.insertAdjacentHTML('beforeend', label('Aucune erreur en ce moment : le robot est connecté à MetaTrader 5.', 'checkmark.circle.fill', 'vert'));
      } else if (m.pc && !m.configure) {
        c.insertAdjacentHTML('beforeend', label('Aucun compte MetaTrader 5 branché : le robot attend.', 'hourglass', 'doux'));
      } else {
        c.insertAdjacentHTML('beforeend', label('Aucune erreur connue pour le moment.', 'checkmark.circle.fill', 'vert'));
      }
      if (m.algo === false) c.insertAdjacentHTML('beforeend', `<div class="rg-erreur"><b>« Algo Trading » est coupé</b><span>Dans MetaTrader 5, clique sur le bouton « Algo Trading » en haut de la fenêtre : il doit devenir vert.</span></div>`);
      const j = (e.journal || []).filter(x => /erreur|impossible|refus|échec|plant/i.test(typeof x === 'string' ? x : (x.texte || x.message || ''))).slice(0, 5);
      j.forEach(x => {
        const t = typeof x === 'string' ? x : (x.texte || x.message || '');
        const h = typeof x === 'object' && x.t ? heure(x.t) + ' · ' : '';
        c.insertAdjacentHTML('beforeend', `<div class="rg-caption">${esc(h + t)}</div>`);
      });
      c.insertAdjacentHTML('beforeend', `<div class="rg-caption2">Le détail complet est dans le fichier <b>version-pc/donnees/robot.log</b>.</div>`);
      zone.appendChild(c);
    }));
    // Dépannage
    const d = carte('e10');
    d.insertAdjacentHTML('beforeend', `<div class="rg-etiq-or">Dépannage</div>`);
    const guide = el('div', 'rg-depannage');
    const ent = (t, corps) => `<details><summary>${esc(t)}<span class="rg-chevron">${ic('chevron.right', 12)}</span></summary>${corps}</details>`;
    guide.innerHTML =
      ent('Mon robot ne se connecte pas à MT5', `<ol><li>MetaTrader 5 est-il installé sur ce PC ? Ouvre-le une fois.</li><li>Numéro = le <b>Login</b>. Mot de passe = le mot de passe <b>PRINCIPAL</b> (pas « investisseur »).</li><li>Serveur exactement comme écrit, par exemple <b>MetaQuotes-Demo</b>. Attention aux 0 et aux O, et aux majuscules.</li><li>Un compte démo MetaQuotes expire après 30 jours sans connexion : crée-en un nouveau.</li><li>Corrige-les dans <b>Mon compte → Changer de compte</b>.</li></ol>`) +
      ent('MetaTrader dit « Algo Trading » désactivé', `<p>Clique sur le bouton <b>« Algo Trading »</b> en haut de MetaTrader 5 : il doit devenir vert. Sinon : <b>Outils → Options → Expert Advisors</b> → coche « Autoriser le trading algorithmique ».</p>`) +
      ent('Le robot ne prend aucun trade', `<p>C’est souvent normal : il attend un signal à chaque fin de bougie, fait une pause pendant les annonces et respecte la perte max du jour. Vérifie dans <b>Robot</b> qu’il est actif et qu’un marché est coché, et dans <b>Filtres</b> les horaires.</p>`) +
      ent('La fenêtre noire s’est fermée', `<p>Le robot s’arrête avec la fenêtre, c’est voulu. Relance <b>LANCER.bat</b> : tout redémarre, tes réglages sont gardés.</p>`) +
      ent('Il manque un morceau à Python', `<p>Relance <b>LANCER.bat</b> : il installe le paquet MetaTrader5. Il faut Python 64 bits et une connexion Internet.</p>`);
    d.appendChild(guide);
    z.appendChild(d);
    // Demande d'aide (GitHub)
    z.appendChild(el('div', 'rg-etiq-or', 'Exemples'));
    const ex = el('div', 'rg-exemples');
    const zoneEcrire = el('div', 'rg-verre rg-ecrire');
    zoneEcrire.innerHTML = `<textarea rows="2" placeholder="Décris ton problème…" aria-label="Décris ton problème"></textarea>`;
    const ta = zoneEcrire.querySelector('textarea');
    const go = el('button', 'rg-envoyer', ic('arrow.up', 17)); go.type = 'button'; go.disabled = true;
    go.setAttribute('aria-label', 'Ouvrir la demande d’aide sur GitHub');
    zoneEcrire.appendChild(go);
    ['Mon robot ne se connecte pas à MT5', 'MetaTrader dit « Algo Trading » désactivé', 'Le robot ne prend aucun trade'].forEach(t => {
      const b = el('button', 'rg-exemple', esc(t)); b.type = 'button';
      b.addEventListener('click', () => { ta.value = t; ta.dispatchEvent(new Event('input')); ta.focus(); });
      ex.appendChild(b);
    });
    z.appendChild(ex);
    ta.addEventListener('input', () => { go.disabled = ta.value.trim().length < 3; ta.style.height = 'auto'; ta.style.height = Math.min(140, ta.scrollHeight) + 'px'; });
    go.addEventListener('click', () => {
      const m = MT5() || {}, r = R(), texte = ta.value.trim();
      const corps = `${texte}\n\n---\nÉtat (ajouté automatiquement, sans mot de passe ni numéro de compte) :\n` +
        `- version : BillyGold PC (app web)\n- MT5 configuré : ${m.configure ? 'oui' : 'non'} · connecté : ${m.connecte ? 'oui' : 'non'} · Algo Trading : ${m.algo === false ? 'coupé' : m.algo ? 'oui' : '?'}\n` +
        `- compte : ${m.reel ? 'réel' : 'démo'} · serveur : ${m.serveur || '?'}\n- erreur : ${m.erreur ? m.erreur.cause + ' — ' + m.erreur.titre : 'aucune'}\n` +
        `- robot : ${r.actif ? 'actif' : 'en pause'} · ${r.mode} · ${r.echeance}\n- navigateur : ${navigator.userAgent}\n`;
      const url = `${DEPOT}/new?title=${encodeURIComponent(texte.split('\n')[0].slice(0, 90))}&body=${encodeURIComponent(corps)}`;
      window.open(url, '_blank', 'noopener');
    });
    z.appendChild(zoneEcrire);
    z.insertAdjacentHTML('beforeend', `<div class="rg-rappel">${ic('lock.shield.fill', 16)}<span>Une demande sur GitHub est PUBLIQUE : n’y mets jamais ton mot de passe, ni ton numéro de compte. Si tu colles robot.log, relis-le avant.</span></div>`);
    const lien = el('a', 'rg-lien', `Voir les demandes déjà ouvertes ${ic('arrow.up.right', 13).replace('<svg', '<svg style="display:inline;vertical-align:-2px"')}`);
    lien.href = DEPOT; lien.target = '_blank'; lien.rel = 'noopener';
    z.appendChild(lien);
  }

  // ------------------------------------------------------------------
  //  Page « Admin » (PC) : ce PC et son robot
  // ------------------------------------------------------------------
  function pageAdmin(z) {
    z.insertAdjacentHTML('beforeend', `<div class="rg-admin-tete"><div class="rg-icone">${ic('crown.fill', 21)}</div><div><b>Ce PC et son robot</b><span>Tout ce qui tourne sur cette machine</span></div></div>`);
    z.appendChild(vivante(el('div', 'rg-racine'), zone => {
      const e = E(), m = MT5() || {}, r = R();
      const frais = e.maj && Date.now() / 1000 - e.maj < 300;
      const tuile = (t, v, s, cls) => `<div class="rg-verre rg-tuile"><span>${esc(t)}</span><b class="${cls || ''}">${esc(v)}</b><small>${esc(s)}</small></div>`;
      const pos = (e.positions || []).length;
      zone.innerHTML = `<div class="rg-tuiles">
        ${tuile('Robot', m.connecte ? 'Connecté' : m.configure ? 'Pas connecté' : 'En attente', m.connecte ? 'à MetaTrader 5' : m.configure ? 'voir Messages' : 'aucun compte branché', m.connecte ? 'vert' : 'rouge')}
        ${tuile('Algo Trading', m.algo === false ? 'Coupé' : m.algo ? 'Autorisé' : '—', m.algo === false ? 'bouton à remettre au vert' : 'dans MetaTrader 5', m.algo === false ? 'rouge' : m.algo ? 'vert' : '')}
        ${tuile('Mise à jour', e.maj ? heure(e.maj) : '—', frais ? 'données fraîches' : 'pas de nouvelles du robot', frais ? '' : 'orange')}
        ${tuile('Trading', r.actif ? 'En marche' : 'En pause', `${r.mode === 'equipe' ? 'équipe' : 'simple'} · ${echeanceCourte(r.echeance)}`, r.actif ? 'vert' : 'orange')}
        ${tuile('Positions', String(pos), 'ouvertes en ce moment')}
        ${tuile('Compte', m.reel ? 'RÉEL' : 'Démo', m.reel ? 'argent réel' : 'argent fictif', m.reel ? 'rouge' : '')}
      </div>`;
      const g = el('div', 'rg-groupe', `${ic('desktopcomputer', 14)}<span>Ce PC</span>`);
      zone.appendChild(g);
      const c = carte('e10');
      c.innerHTML = `
        <div class="rg-lv"><span>Version</span><b>${esc(e.version || 'BillyGold PC (app web)')}</b></div>
        <div class="rg-lv"><span>Adresse</span><b><code>${esc(location.host || 'ce PC')}</code></b></div>
        <div class="rg-lv"><span>Dossier des données</span><b><code>version-pc/donnees</code></b></div>
        <div class="rg-lv"><span>Journal du robot</span><b><code>donnees/robot.log</code></b></div>
        <div class="rg-lv"><span>Compte MT5</span><b>${esc(m.configure ? `n° ${m.login} · ${m.serveur}` : 'aucun')}</b></div>
        <div class="rg-lv"><span>Dernière mise à jour</span><b>${esc(e.maj ? new Date(e.maj * 1000).toLocaleString('fr-FR') : '—')}</b></div>
        <div class="rg-caption2">Le robot s’arrête quand la fenêtre noire de BillyGold se ferme : c’est voulu. Pour le relancer, relance LANCER.bat.</div>`;
      zone.appendChild(c);
    }));
    z.appendChild(boutonVerre('Recharger', 'arrow.clockwise', 'orfonce', async () => {
      if (BG.charger) { await BG.charger(); toast('État rechargé.'); }
    }));
  }

  // ------------------------------------------------------------------
  //  Bannière de l'Accueil : « Algo Trading » coupé (pour l'agent A)
  // ------------------------------------------------------------------
  BG.bandeauMt5 = function (etat) {
    const m = etat && etat.mt5;
    if (!m || m.algo !== false) return '';
    return `<div class="rg-bandeau" role="alert"><div class="rg-bandeau-ic">${ic('exclamationmark.triangle.fill', 20)}</div>
      <div><b>MetaTrader n'autorise pas le robot à trader</b>
      <span>Dans MetaTrader 5, clique sur le bouton <b style="display:inline;font-size:inherit">« Algo Trading »</b> en haut de la fenêtre : il doit devenir vert.
      Sinon : Outils → Options → Expert Advisors → coche « Autoriser le trading algorithmique ».</span></div></div>`;
  };

  // ------------------------------------------------------------------
  //  Premier lancement (PC) : brancher le compte MetaTrader 5
  //  (logique reprise de dashboard.html : accueilPC / formulaireMt5…)
  // ------------------------------------------------------------------
  const pl = { cle: '', minuteur: null, demande: false, debut: 0, ecran: null };

  const GUIDE = `
    <div class="rg-verre rg-carte">
      <h3><span class="rg-num">1</span>Crée ton compte d'entraînement</h3>
      <p class="rg-p">Un compte <b>démo</b>, c'est un compte d'entraînement avec de l'argent fictif. Gratuit, sans carte bancaire. Tu as déjà un compte ? Passe à l'étape 2.</p>
      <a class="rg-btn-or" href="https://www.metatrader5.com/fr/download" target="_blank" rel="noopener">${ic('arrow.up.right', 18)}<span>Télécharger MetaTrader 5</span></a>
      <ol class="rg-etapes-guide">
        <li><span>Installe <b>MetaTrader 5</b> (Suivant, Suivant, Terminer), puis ouvre-le.</span></li>
        <li><span>Une fenêtre <b>« Ouvrir un compte »</b> apparaît. Sinon : menu <b>Fichier → Ouvrir un compte</b>.</span></li>
        <li><span>Choisis <b>MetaQuotes Ltd.</b>, puis <b>Suivant</b>.</span></li>
        <li><span>Choisis <b>« Ouvrir un compte démo »</b>. Mets ton nom, un e-mail, un dépôt de <b>10 000</b>, coche la case, puis <b>Suivant</b>.</span></li>
        <li><span>Une fenêtre affiche 3 lignes : <b>Login</b> (des chiffres), <b>Mot de passe</b>, <b>Serveur</b>. Recopie-les dans le Bloc-notes ou prends une photo : <b>le mot de passe ne s'affiche qu'une seule fois</b>.</span></li>
        <li><span>En haut de MetaTrader, clique sur le bouton <b>Algo Trading</b> : il doit devenir <b>vert</b>. C'est ce qui permet au robot d'acheter et de vendre.</span></li>
      </ol>
    </div>`;

  function ecranFormulaire(m, err, annulable) {
    const login = (m && m.login) || '', serveur = (m && m.serveur) || 'MetaQuotes-Demo';
    const alerte = err ? `<div class="rg-alerte" role="alert"><b>${esc(err.titre)}</b>${err.cause === 'identifiants'
      ? '<ol><li>Le numéro est-il le bon ?</li><li>Mot de passe <strong>principal</strong>, pas « investisseur ».</li><li>Clique sur « Afficher » pour vérifier les 0 et les O, les majuscules.</li><li>Un compte démo expire après 30 jours sans connexion : crée-en un nouveau si besoin.</li></ol>'
      : esc(err.conseil)}</div>` : '';
    return `
      <h1>${err ? 'On corrige ça' : annulable ? 'Changer de compte' : 'Bienvenue 👋'}</h1>
      <p class="rg-sous">${err ? 'Une petite erreur, ça arrive à tout le monde. Vérifie les cases ci-dessous.'
        : 'Deux étapes et le robot démarre. Tu n\'as aucun fichier à ouvrir, aucune commande à taper.'}</p>
      <div class="rg-grille ${err ? 'seule' : ''}">
        ${err ? '' : GUIDE}
        <div class="rg-verre rg-carte">
          <h3><span class="rg-num ${err ? 'rouge' : ''}">${err ? '!' : '2'}</span>Recopie tes 3 informations ici</h3>
          ${alerte}
          <form id="rgFormMt5" autocomplete="off" novalidate style="display:flex;flex-direction:column;gap:14px">
            <div class="rg-champ"><label for="rgLogin">Numéro de compte</label>
              <input id="rgLogin" inputmode="numeric" pattern="[0-9]*" placeholder="par exemple 51234567" value="${esc(login)}" required>
              <small>C'est la ligne <b>Login</b> dans MetaTrader. Tu as déjà un compte ? Le numéro est en haut de la fenêtre MetaTrader.</small></div>
            <div class="rg-champ"><label for="rgMdp">Mot de passe principal</label>
              <div class="rg-mdp"><input id="rgMdp" type="password" placeholder="celui affiché à la création du compte" required>
                <button type="button" class="rg-btn-verre" id="rgVoir" aria-label="Afficher le mot de passe">${ic('eye', 16)}<span>Afficher</span></button></div>
              <small>Pas le mot de passe « investisseur » : avec lui, le robot peut regarder mais pas acheter ni vendre.<br>Il reste sur ce PC et n'est envoyé qu'à MetaTrader.</small></div>
            <div class="rg-champ"><label for="rgServeur">Serveur</label>
              <input id="rgServeur" value="${esc(serveur)}" required>
              <small>Laisse <b>MetaQuotes-Demo</b> si tu as suivi l'étape 1. Sinon, recopie la ligne <b>Serveur</b> de MetaTrader.</small></div>
            <div class="rg-msg" id="rgMsg" role="alert"></div>
            <button class="rg-btn-or" type="submit" id="rgEnvoyer"><span>Connecter mon compte</span></button>
            <input type="checkbox" id="rgReel" hidden>
            <button type="button" class="rg-lien" id="rgLienReel">J'ai un compte avec de l'argent réel</button>
            <div id="rgZoneReel" style="display:none;flex-direction:column;gap:10px">
              <div class="rg-alerte"><b>Argent réel : lis ceci</b>
                Le robot peut perdre de l'argent, et la plupart des gens qui font du trading automatique en perdent.
                Il s'arrêtera de lui-même s'il perd <b style="display:inline;font-size:inherit;color:#fff">20 € sur un trade</b> ou <b style="display:inline;font-size:inherit;color:#fff">50 € dans la journée</b>, et ne risquera jamais plus de 5 % du compte sur un trade.
                Tu pourras changer ces limites ensuite (Réglages → Risque). Ne mets qu'une somme que tu peux perdre en entier.</div>
              <label class="rg-coche"><input type="checkbox" id="rgReelOk"><span>J'ai compris, et j'accepte de pouvoir perdre l'argent de ce compte.</span></label>
            </div>
          </form>
        </div>
      </div>
      ${annulable ? '<button type="button" class="rg-btn-verre rg-retour" id="rgAnnuler" style="align-self:center">Annuler, garder mon compte</button>' : ''}`;
  }

  function ecranConnexion(m) {
    const attente = pl.debut ? Math.round((Date.now() - pl.debut) / 1000) : 0;
    return `
      <div class="rg-grille seule" style="max-width:720px">
        <div class="rg-verre rg-carte">
          <h1 style="font-size:30px">Le robot se connecte…</h1>
          <p class="rg-p">Ça prend de quelques secondes à deux minutes. MetaTrader 5 peut s'ouvrir tout seul : c'est normal, laisse-le ouvert. <b>Si une fenêtre MetaTrader te pose une question</b> (licence, mise à jour), accepte-la.</p>
          <ul class="rg-suivi">
            <li class="fait"><span class="i">${ic('checkmark', 15)}</span><div><b>Compte enregistré</b><small>n° ${esc(m.login)} · ${esc(m.serveur)}</small></div></li>
            <li class="encours"><span class="i"></span><div><b>Connexion à MetaTrader 5</b><small>${attente > 150
              ? 'C\'est long. Vérifie que MetaTrader 5 est bien installé sur ce PC, et que tu es connecté à Internet.'
              : 'On attend la réponse de MetaTrader…'}</small></div></li>
          </ul>
          <p class="rg-p" style="color:var(--rg-tres-doux);font-size:13px">Si rien ne bouge au bout de 2 minutes, clique sur « Corriger mes informations ».</p>
          <button type="button" class="rg-btn-verre" id="rgCorriger">${ic('arrow.triangle.2.circlepath', 17)}<span>Corriger mes informations</span></button>
        </div>
      </div>`;
  }

  function ecranPaquet(err) {
    return `<div class="rg-grille seule" style="max-width:720px"><div class="rg-verre rg-carte"><h1 style="font-size:30px">Presque prêt</h1>
      <div class="rg-alerte" role="alert"><b>${esc(err.titre)}</b>${esc(err.conseil)}</div></div></div>`;
  }

  function montrerEcran(html) {
    if (!pl.ecran) {
      pl.ecran = el('div', 'rg-accueil');
      pl.ecran.setAttribute('role', 'dialog'); pl.ecran.setAttribute('aria-modal', 'true'); pl.ecran.setAttribute('aria-label', 'Connexion du compte MetaTrader 5');
      document.body.appendChild(pl.ecran);
      document.documentElement.style.overflow = 'hidden';
    }
    pl.ecran.innerHTML = `<div class="rg-accueil-fond"></div><div class="rg-accueil-vignette"></div>
      <div class="rg-accueil-contenu rg-anim">
        <div class="rg-marque"><div class="rg-logo">B</div><b>BillyGold</b><span>VERSION PC</span></div>
        ${html}
      </div>`;
  }
  function fermerAccueil() {
    if (pl.minuteur) { clearInterval(pl.minuteur); pl.minuteur = null; }
    if (pl.ecran) { pl.ecran.remove(); pl.ecran = null; document.documentElement.style.overflow = ''; }
    pl.cle = '';
  }

  function dit(texte, ok) {
    const m = document.getElementById('rgMsg'); if (!m) return;
    m.textContent = texte; m.className = 'rg-msg ' + (ok ? 'ok' : 'ko');
  }
  function brancherFormulaire() {
    const $ = id => document.getElementById(id);
    const f = $('rgFormMt5'); if (!f) return;
    $('rgLienReel').addEventListener('click', () => {
      const ouvert = !$('rgReel').checked; $('rgReel').checked = ouvert;
      $('rgZoneReel').style.display = ouvert ? 'flex' : 'none';
      $('rgLienReel').textContent = ouvert ? 'Non, c\'est un compte démo' : 'J\'ai un compte avec de l\'argent réel';
    });
    $('rgVoir').addEventListener('click', () => {
      const v = $('rgMdp').type === 'password'; $('rgMdp').type = v ? 'text' : 'password';
      $('rgVoir').querySelector('span').textContent = v ? 'Cacher' : 'Afficher';
    });
    ['rgLogin', 'rgMdp'].forEach(id => $(id).addEventListener('input', () => $(id).classList.remove('faux')));
    setTimeout(() => { ($('rgLogin').value ? $('rgMdp') : $('rgLogin')).focus(); }, 60);
    const annuler = $('rgAnnuler');
    if (annuler) annuler.addEventListener('click', () => { pl.demande = false; fermerAccueil(); if (BG.charger) BG.charger(); });
    const remettre = () => { $('rgEnvoyer').disabled = false; $('rgEnvoyer').querySelector('span').textContent = 'Connecter mon compte'; };
    f.addEventListener('submit', async ev => {
      ev.preventDefault();
      const login = $('rgLogin').value.trim(), mdp = $('rgMdp').value, serveur = $('rgServeur').value.trim();
      if (!/^\d{4,12}$/.test(login)) { $('rgLogin').classList.add('faux'); return dit('Le numéro de compte, c\'est seulement des chiffres (entre 4 et 12).', false); }
      if (mdp.length < 4) { $('rgMdp').classList.add('faux'); return dit('Entre le mot de passe principal de ton compte.', false); }
      const reel = $('rgReel').checked;
      if (reel && !$('rgReelOk').checked) return dit('Coche la case pour confirmer que tu acceptes le risque.', false);
      $('rgEnvoyer').disabled = true; $('rgEnvoyer').querySelector('span').textContent = 'Enregistrement…';
      try {
        const j = await poster('../api/compte-mt5', { login, password: mdp, server: serveur || 'MetaQuotes-Demo', reel_autorise: reel });
        if (!j || !j.ok) { dit((j && j.message) || 'Refusé.', false); remettre(); return; }
        pl.demande = false; pl.cle = ''; pl.debut = Date.now();
        if (BG.charger) BG.charger();
      } catch (e) {
        dit('Le robot ne répond pas. La fenêtre noire de BillyGold est-elle toujours ouverte ?', false);
        remettre();
      }
    });
  }

  function changerDeCompte() {
    pl.demande = true; pl.cle = '';
    BG.premierLancement(BG.etat || { mt5: { pc: true } });
  }
  BG.changerCompteMt5 = changerDeCompte;

  // Renvoie true si l'accueil MT5 prend tout l'écran (compte pas branché),
  // false si l'app peut s'afficher.
  BG.premierLancement = function (etat) {
    brancherEvenements();
    const m = etat && etat.mt5;
    if (!m || !m.pc) { fermerAccueil(); return false; }
    const err = m.erreur;
    let cle, html;
    const annulable = pl.demande && m.configure && m.connecte;
    if (err && err.cause === 'paquet') { cle = 'paquet'; html = () => ecranPaquet(err); }
    else if (pl.demande || !m.configure) { cle = 'form' + (annulable ? ':annulable' : ''); html = () => ecranFormulaire(m, null, annulable); }
    else if (!m.connecte && err) { cle = 'err:' + err.cause; html = () => ecranFormulaire(m, err, false); }
    else if (!m.connecte) {
      if (!pl.debut) pl.debut = Date.now();
      cle = 'connexion:' + (Date.now() - pl.debut > 150000 ? 'long' : 'court');
      html = () => ecranConnexion(m);
    } else cle = 'ok';

    if (cle === 'ok') { pl.debut = 0; fermerAccueil(); return false; }
    // On ne reconstruit pas l'écran si rien n'a changé : sinon on effacerait ce que la personne tape.
    if (cle !== pl.cle || !pl.ecran) {
      if (feuilleOuverte && feuilleOuverte.fermer) { try { feuilleOuverte.fermer(); } catch (e) { /* rien */ } feuilleOuverte = null; }
      montrerEcran(html()); pl.cle = cle;
      brancherFormulaire();
      const b = document.getElementById('rgCorriger');
      if (b) b.addEventListener('click', () => { pl.demande = true; pl.cle = ''; BG.premierLancement(BG.etat || etat); });
    }
    if (!pl.minuteur && BG.charger) pl.minuteur = setInterval(() => BG.charger(), 3000);
    return true;
  };

  // ------------------------------------------------------------------
  //  Événements
  // ------------------------------------------------------------------
  let branche = false;
  function brancherEvenements() {
    if (branche || !BG.on) return;
    branche = true;
    BG.on('etat', e => {
      const etat = e || BG.etat;
      surveillerTrades(etat);
      repeindre();
    });
  }
  brancherEvenements();
  if (!branche) document.addEventListener('DOMContentLoaded', brancherEvenements);
})();
