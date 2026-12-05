/* BillyGold PC — espace Accueil (copie d'AccueilView.swift).
   Salut, héros « valeur du compte » + courbe vivante, carte Journée, blocages, positions (rail, Encaisser ½, Fermer),
   annonces à venir, derniers trades, mention légale. Le DOM est construit une fois puis mis à jour. */
(function () {
  'use strict';
  const BG = window.BG;
  if (!BG) return;
  const F = BG.fmt, ui = BG.ui, esc = BG.esc, ic = BG.icone;
  const VERT = '#30D159', ROUGE = '#FF453B', ORANGE = '#FF9E0A';
  const ouvertes = new Set();          // tickets des positions dépliées
  let A = null;                        // éléments persistants

  function salut() {
    const h = new Date().getHours();
    return h < 6 ? 'Bonne nuit' : h < 18 ? 'Bonjour' : 'Bonsoir';
  }
  function sousTitre(e) {
    if (!e) return 'Connexion au robot…';
    if (e.connecte !== true) return 'Le robot est injoignable, il se relance tout seul.';
    const n = (e.positions || []).length;
    if (n === 0) return (BG.reglages && BG.reglages.actif) ? 'Le robot surveille le marché pour toi.' : 'Le robot est en pause.';
    return n === 1 ? '1 position en cours.' : n + ' positions en cours.';
  }
  const num = v => (v == null || v === '' ? null : +v);

  /* ---------- construction ---------- */
  function construire(el) {
    el.innerHTML = `
      <div class="acc-arrivee"></div>
      <div class="acc-attente"></div>
      <div class="acc-corps">
        <div class="grille2 etire">
          <div class="verre heros appar" style="--r:30px;--rang:1">
            <div class="ligne-haut"><span class="etiquette">Valeur du compte</span><span class="spot"></span></div>
            <div class="h-montant"></div>
            <div class="h-var footnote"></div>
            <canvas class="h-courbe"></canvas>
          </div>
          <div class="verre journee appar" style="--r:28px;--rang:2">
            <div class="j-arc"></div>
            <div class="tuiles">
              <div class="tuile"><span class="rond-ic">${ic('timer')}</span><span class="lib">Analyse</span><span class="val t-analyse"></span></div>
              <div class="tuile"><span class="rond-ic">${ic('target')}</span><span class="lib">Réussite</span><span class="val t-reussite"></span></div>
              <div class="tuile"><span class="rond-ic">${ic('shield.lefthalf.filled')}</span><span class="lib">Limite/jour</span><span class="val t-limite"></span></div>
            </div>
          </div>
        </div>
        <div class="blocages appar" style="--rang:3"></div>
        <div class="grille2">
          <div class="colonne appar" style="--rang:4">
            <div class="t-positions"></div>
            <div class="liste-positions colonne"></div>
          </div>
          <div class="colonne appar" style="--rang:5">
            <div class="annonces-bloc colonne" style="gap:12px"></div>
            <div class="trades-bloc colonne" style="gap:12px"></div>
          </div>
        </div>
        <p class="mention caption2 tres-doux appar" style="--rang:6">Le passé ne garantit pas l'avenir. Le trading comporte des risques de perte.</p>
      </div>`;
    const q = s => el.querySelector(s);
    A = {
      el, arrivee: q('.acc-arrivee'), attente: q('.acc-attente'), corps: q('.acc-corps'),
      spot: q('.spot'), montant: q('.h-montant'), variation: q('.h-var'), courbe: q('.h-courbe'),
      jArc: q('.j-arc'), tAnalyse: q('.t-analyse'), tReussite: q('.t-reussite'), tLimite: q('.t-limite'),
      blocages: q('.blocages'), tPositions: q('.t-positions'), positions: q('.liste-positions'),
      annonces: q('.annonces-bloc'), trades: q('.trades-bloc'), cartes: new Map(), arc: null, analyseT: undefined,
    };
    A.arc = ui.arc(0, { taille: 124, epaisseur: 9, contenu: '<div class="caption2 doux" style="font-weight:700">Aujourd\'hui</div><div class="j-gain montant" style="font-size:19px"></div><div class="j-cours caption2" style="font-weight:700"></div>' });
    A.jArc.appendChild(A.arc);
  }

  /* ---------- mise à jour ---------- */
  function maj() {
    const e = BG.etat;
    // Carte d'arrivée (compte MT5 pas encore branché) : fournie par reglages.js si elle existe.
    A.arrivee.innerHTML = '';
    if (e && typeof BG.carteArrivee === 'function') {
      try { const c = BG.carteArrivee(e); if (c) BG.mettre(A.arrivee, c); } catch (err) { console.error(err); }
    }
    if (!e) {
      A.corps.hidden = true;
      A.attente.innerHTML = '';
      if (BG.erreur) {
        A.attente.appendChild(ui.carte(`<div style="display:flex;gap:12px;align-items:center"><span class="orange" style="font-size:22px">${ic('wifi.exclamationmark')}</span><span class="subheadline">${esc(BG.erreur)}</span></div>`));
      } else A.attente.appendChild(ui.chargement('Connexion au robot…'));
      return;
    }
    A.attente.innerHTML = '';
    A.corps.hidden = false;
    majHeros(e); majJournee(e); majBlocages(e); majPositions(e); majAnnonces(e); majTrades(e);
  }

  function majHeros(e) {
    const btc = BG.estBTC();
    A.spot.innerHTML = e.spot != null
      ? `<span class="medaillon">${btc ? '₿' : 'Au'}</span><span class="caption or" style="font-weight:700">${esc(F.prix(e.spot))} $</span>` : '';
    const equity = num(e.equity) || 0, depart = num(e.depart) || 0;
    A.montant.innerHTML = '';
    A.montant.appendChild(ui.montant(equity, { dec: 2, taille: 42, brillance: true, cle: 'acc-equity' }));
    const total = equity - depart;
    const c = F.couleurPnl(total);
    A.variation.style.color = c;
    A.variation.innerHTML = `${ic(total >= 0 ? 'arrow.up.right' : 'arrow.down.right')} <span>${esc(F.argent(total, { signe: true, dec: 2 }))}</span>` +
      (depart > 0 ? ` <span>· ${esc(F.pct(total / depart * 100, { dec: 2, signe: true }))}</span>` : '') + ' <span class="doux">depuis le début</span>';
    const pts = (e.courbe || []).map(x => Array.isArray(x) ? x[x.length - 1] : x);
    A.courbe.hidden = pts.length <= 2;
    if (pts.length > 2) ui.courbeVivante(A.courbe, pts);
  }

  function majJournee(e) {
    const r = BG.reglages || {};
    const st = e.statut || {}, stats = e.stats || {};
    const equity = num(e.equity) || 0;
    const fermes = num(stats.aujourdhui) || 0;
    const debut = num(st.equity_debut_jour) != null ? num(st.equity_debut_jour) : equity;
    const limite = Math.max(debut * (num(r.perte_max_jour_pct) || 3) / 100, 1);
    const perte = Math.max(debut - equity, 0);
    A.arc.maj(Math.min(perte / limite, 1), perte === 0 ? VERT : ROUGE);
    const gain = A.arc.querySelector('.j-gain');
    gain.textContent = F.argent(fermes, { signe: true, dec: 0 });
    gain.style.color = '#fff';
    const enCours = (e.positions || []).reduce((s, p) => s + (num(p.profit) || 0), 0);
    const jc = A.arc.querySelector('.j-cours');
    if ((e.positions || []).length) {
      jc.textContent = 'en cours ' + F.argent(enCours, { signe: true, dec: 0 });
      jc.style.color = enCours >= 0 ? 'rgba(48,209,89,.85)' : 'rgba(255,69,59,.85)';
    } else jc.textContent = '';
    if (A.analyseT !== (e.prochaine_analyse || null)) {
      A.analyseT = e.prochaine_analyse || null;
      A.tAnalyse.innerHTML = '';
      A.tAnalyse.appendChild(ui.compteARebours(A.analyseT, { compact: true }));
    }
    A.tAnalyse.className = 'val t-analyse caption or'; A.tAnalyse.style.fontWeight = 600;
    A.tReussite.textContent = stats.nb ? F.pct(num(stats.taux) || 0, { dec: 0 }) : '—';
    A.tReussite.className = 'val t-reussite caption or'; A.tReussite.style.fontWeight = 700;
    A.tLimite.textContent = 'reste ' + F.argent(limite - perte, { dec: 0 });
    A.tLimite.className = 'val t-limite caption'; A.tLimite.style.fontWeight = 700;
    A.tLimite.style.color = perte > 0 ? ORANGE : 'var(--doux)';
  }

  function majBlocages(e) {
    const r = BG.reglages || {}, st = e.statut || {};
    const m = [];
    if (r.actif === false) m.push('Robot en pause : aucune nouvelle position.');
    if (st.bloque_jour === true) m.push('Perte max du jour atteinte : reprise demain.');
    if (st.hors_horaires === true) m.push('En dehors de tes horaires de trading.');
    const ann = new Set();
    Object.values(e.marches || {}).forEach(x => { if (x && typeof x.blocage === 'string' && x.blocage.toLowerCase().startsWith('annonce')) ann.add(x.blocage); });
    [...ann].sort().forEach(b => m.push('Pause : ' + b));
    A.blocages.hidden = !m.length;
    A.blocages.innerHTML = m.map(t => `<div class="ligne-blocage"><span class="orange pulse-ic">${ic('pause.circle.fill')}</span><span class="footnote" style="font-weight:600">${esc(t)}</span></div>`).join('');
  }

  /* ---------- Positions ---------- */
  function majPositions(e) {
    const ps = e.positions || [];
    A.tPositions.innerHTML = '';
    A.tPositions.appendChild(ui.titreSection('bolt.fill', ps.length ? 'Positions · ' + ps.length : 'Positions'));
    const vide = A.positions.querySelector('.pos-vide');
    if (!ps.length) {
      A.cartes.forEach((c, k) => retirerCarte(c, k));
      if (!vide) {
        const c = ui.carte('');
        c.classList.add('pos-vide');
        c.innerHTML = `<div style="display:flex;align-items:center;gap:16px"></div>`;
        c.firstChild.appendChild(ui.radar());
        c.firstChild.insertAdjacentHTML('beforeend', '<div><div class="headline">Aucune position</div><div class="footnote doux pv-txt" style="margin-top:3px"></div></div>');
        A.positions.appendChild(c);
      }
      A.positions.querySelector('.pv-txt').textContent = (BG.reglages && BG.reglages.actif === false) ? 'Le robot est en pause.' : 'Le robot scanne le marché et attend un signal confirmé.';
      return;
    }
    if (vide) vide.remove();
    const vus = new Set();
    ps.forEach((p, i) => {
      const k = String(p.ticket != null ? p.ticket : 'i' + i);
      vus.add(k);
      let c = A.cartes.get(k);
      if (!c) {
        c = creerCarte(k);
        A.cartes.set(k, c);
        A.positions.appendChild(c.el);
        if (!BG.reduit()) c.el.animate([{ opacity: 0, transform: 'scale(.9)' }, { opacity: 1, transform: 'none' }], { duration: 450, easing: 'cubic-bezier(.3,1.25,.5,1)' });
      }
      remplirCarte(c, p);
    });
    A.cartes.forEach((c, k) => { if (!vus.has(k)) retirerCarte(c, k); });
  }
  function retirerCarte(c, k) {
    A.cartes.delete(k);
    if (BG.reduit()) { c.el.remove(); return; }
    const a = c.el.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translateX(-60px)' }], { duration: 350, easing: 'ease-in' });
    a.onfinish = () => c.el.remove();
  }
  function creerCarte(k) {
    const el = BG.el('div', 'verre carte-position');
    el.style.setProperty('--r', '26px');
    el.innerHTML = `
      <button class="cp-tete" type="button" aria-expanded="false">
        <span class="cp-ic"></span>
        <span class="cp-txt"><span class="cp-titre headline"></span><span class="cp-sous caption doux"></span></span>
        <span class="cp-droite"><span class="cp-pnl"></span><span class="cp-chev">${ic('chevron.down')}</span></span>
      </button>
      <div class="rail"><div class="rail-piste"></div><div class="rail-entree"></div><div class="rail-curseur"></div></div>
      <div class="rail-legendes caption2 mono"><span class="l-stop"></span><span class="l-entree"></span><span class="l-obj"></span></div>
      <div class="cp-details"></div>
      <div class="cp-boutons"></div>`;
    const c = { el, k, premier: true };
    el.querySelector('.cp-tete').addEventListener('click', () => {
      if (ouvertes.has(k)) ouvertes.delete(k); else ouvertes.add(k);
      majDeplie(c, true);
    });
    const b1 = ui.boutonOr('Encaisser ½', { icone: 'scissors', onclick: () => encaisser(c.p) });
    const b2 = ui.boutonOr('Fermer', { icone: 'xmark', danger: true, onclick: () => fermer(c.p) });
    el.querySelector('.cp-boutons').append(b1, b2);
    return c;
  }
  function remplirCarte(c, p) {
    c.p = p;
    const el = c.el;
    const achat = p.sens === 1 || p.sens === '1' || p.sens === 'ACHAT';
    const profit = num(p.profit) || 0;
    const coul = F.couleurPnl(profit);
    el.style.setProperty('--lisere', profit > 0.004 ? VERT : profit < -0.004 ? ROUGE : 'rgba(255,255,255,.4)');
    const ico = el.querySelector('.cp-ic');
    ico.style.setProperty('--c', achat ? VERT : ROUGE);
    ico.innerHTML = ic(achat ? 'arrow.up.right' : 'arrow.down.right');
    el.querySelector('.cp-titre').textContent = (achat ? 'ACHAT' : 'VENTE') + ' · ' + (p.nom || 'Or');
    const sous = [];
    if (p.taille != null) sous.push(F.nombre(+p.taille, 2) + ' lot');
    if (p.tactique) sous.push(p.tactique);
    if (p.manuel === true) sous.push('à la main');
    el.querySelector('.cp-sous').textContent = sous.join(' · ');
    const pnl = el.querySelector('.cp-pnl');
    pnl.innerHTML = '';
    pnl.appendChild(ui.montant(profit, { dec: 2, signe: true, taille: 20, couleur: coul, cle: 'pos-' + c.k }));
    // Rail
    const entree = num(p.entree) || 0, prix = num(p.prix) != null ? num(p.prix) : entree;
    const sl = num(p.sl) || 0, tp = num(p.tp) || 0;
    const vals = [prix, entree]; if (sl > 0) vals.push(sl); if (tp > 0) vals.push(tp);
    const bas = Math.min(...vals), haut = Math.max(...vals), span = Math.max(haut - bas, 1e-9);
    const pos = v => { const r = (v - bas) / span; return achat ? r : 1 - r; };
    let xc = 0.5, xe = 0.5;
    if (sl > 0 && tp > 0) { xc = pos(prix); xe = pos(entree); }
    const cur = el.querySelector('.rail-curseur');
    const gagne = achat ? prix >= entree : prix <= entree;
    cur.style.setProperty('--c', gagne ? VERT : ROUGE);
    el.querySelector('.rail-entree').style.left = (xe * 100) + '%';
    if (c.premier) {
      c.premier = false;
      cur.style.left = '50%';
      cur.style.transition = 'none';
      requestAnimationFrame(() => requestAnimationFrame(() => {
        cur.style.transition = 'left 1s cubic-bezier(.3,1.2,.5,1) .25s, box-shadow .4s';
        cur.style.left = (xc * 100) + '%';
      }));
    } else {
      cur.style.transition = 'left .7s cubic-bezier(.3,1.15,.5,1), box-shadow .4s';
      cur.style.left = (xc * 100) + '%';
    }
    el.querySelector('.l-stop').textContent = 'Stop ' + (sl > 0 ? F.prix(sl) : '—');
    el.querySelector('.l-entree').textContent = 'Entrée ' + F.prix(entree);
    el.querySelector('.l-obj').textContent = 'Objectif ' + (tp > 0 ? F.prix(tp) : '—');
    // Détails
    const bulle = (lib, v, coulV) => `<div class="bulle"><div class="caption2 doux" style="font-weight:600">${lib}</div><div class="footnote mono" style="font-weight:700;color:${coulV}">${esc(v)}</div></div>`;
    el.querySelector('.cp-details').innerHTML =
      bulle('Si stop', p.au_stop != null ? F.argent(+p.au_stop, { signe: true, dec: 0 }) : '—', ROUGE) +
      bulle('Si objectif', p.a_objectif != null ? F.argent(+p.a_objectif, { signe: true, dec: 0 }) : '—', VERT) +
      bulle('Ouverte', p.ouvert ? F.heure(p.ouvert, 'dd/MM HH:mm') : '—', '#fff');
    majDeplie(c, false);
  }
  function majDeplie(c, anime) {
    const ouvert = ouvertes.has(c.k);
    c.el.classList.toggle('deplie', ouvert);
    c.el.querySelector('.cp-tete').setAttribute('aria-expanded', ouvert ? 'true' : 'false');
    const d = c.el.querySelector('.cp-details');
    if (ouvert && anime && !BG.reduit()) d.animate([{ opacity: 0, transform: 'translateY(-10px)' }, { opacity: 1, transform: 'none' }], { duration: 380, easing: 'cubic-bezier(.3,1.1,.5,1)' });
  }
  async function encaisser(p) {
    if (!p) return;
    const ok = await BG.confirmer({
      titre: 'Encaisser la moitié ?',
      message: 'La moitié du lot est fermée au prix du marché. Si le trade est en gain, le stop remonte au prix d\'entrée : le reste ne peut plus finir en perte.',
      bouton: 'Encaisser la moitié',
    });
    if (ok) BG.commande({ action: 'moitie', ticket: p.ticket });
  }
  async function fermer(p) {
    if (!p) return;
    const ok = await BG.confirmer({
      titre: 'Fermer cette position maintenant ?',
      message: `Elle sera fermée au prix du marché sur ton compte ${BG.estReel() ? 'RÉEL' : 'démo'}.`,
      bouton: 'Fermer la position', danger: true,
    });
    if (ok) BG.commande({ action: 'fermer', ticket: p.ticket });
  }

  /* ---------- Annonces ---------- */
  function majAnnonces(e) {
    const maintenant = Date.now() / 1000;
    const l = (e.annonces || []).filter(a => a && a.t > maintenant - 3600).slice(0, 8);
    const cle = JSON.stringify(l) + '|' + (BG.reglages && BG.reglages.pause_annonces) + (BG.reglages && BG.reglages.annonces_minutes);
    if (A.cleAnnonces === cle) return;
    A.cleAnnonces = cle;
    A.annonces.innerHTML = '';
    A.annonces.hidden = !l.length;
    if (!l.length) return;
    A.annonces.appendChild(ui.titreSection('megaphone.fill', 'Annonces à venir'));
    const bande = BG.el('div', 'defile-h bande-annonces');
    l.forEach(a => {
      const c = ui.verre(`<div class="an-haut"><span class="title2">${F.drapeau(a.pays)}</span><span class="subheadline or" style="font-weight:800">${esc(F.heure(a.t, 'HH:mm'))}</span></div>
        <div class="an-titre footnote">${esc(a.titre || '')}</div>
        <div class="caption2 doux" style="font-weight:600">${esc(F.majuscule(F.heure(a.t, 'EEEE d MMM')))}</div>`, 22);
      c.classList.add('carte-annonce');
      bande.appendChild(c);
    });
    A.annonces.appendChild(bande);
    if (BG.reglages && BG.reglages.pause_annonces) {
      A.annonces.insertAdjacentHTML('beforeend', `<div class="caption doux">Le robot fait une pause de ±${esc(BG.reglages.annonces_minutes != null ? BG.reglages.annonces_minutes : 30)} min autour de ces annonces.</div>`);
    }
    const effet = () => {
      const r = bande.getBoundingClientRect();
      const cx = r.left + r.width / 2;
      bande.querySelectorAll('.carte-annonce').forEach(c => {
        const b = c.getBoundingClientRect();
        // phase : 0 au centre (ou entièrement visible), ±1 en sortie de bande
        let ph = 0;
        if (b.left < r.left) ph = Math.max(-1, (b.left - r.left) / b.width);
        else if (b.right > r.right) ph = Math.min(1, (b.right - r.right) / b.width);
        const k = Math.abs(ph);
        c.style.transform = BG.reduit() ? '' : `perspective(600px) rotateY(${ph * -14}deg) scale(${1 - 0.12 * k})`;
        c.style.opacity = String(1 - 0.4 * k);
        void cx;
      });
    };
    bande.addEventListener('scroll', effet, { passive: true });
    requestAnimationFrame(effet);
    window.addEventListener('resize', effet);
  }

  /* ---------- Derniers trades ---------- */
  function ligneTrade(t) {
    const pnl = num(t.pnl) || 0;
    const c = pnl >= 0 ? VERT : ROUGE;
    const l2 = [];
    if (t.lot != null) l2.push(F.nombre(+t.lot, 2) + ' lot');
    if (t.tactique) l2.push(t.tactique + (t.manuel ? ' · à la main' : ''));
    else if (t.manuel) l2.push('à la main');
    if (t.raison) l2.push(t.raison);
    const e = num(t.entree), s = num(t.sortie);
    const l3 = `${e != null ? F.prix(e) : '—'} → ${s != null ? F.prix(s) : '—'}` + (t.t ? ' · ' + F.heure(t.t, 'dd/MM HH:mm') : '');
    return `<div class="ligne-trade">
      <span class="lt-ic" style="--c:${c}">${ic(pnl >= 0 ? 'checkmark' : 'xmark')}</span>
      <span class="lt-txt"><span class="subheadline" style="font-weight:700">${esc((t.sens || '') + ' · ' + (t.nom || 'Or'))}</span>
        ${l2.length ? `<span class="caption doux">${esc(l2.join(' · '))}</span>` : ''}
        <span class="caption2 mono tres-doux">${esc(l3)}</span></span>
      <span class="subheadline mono" style="font-weight:800;color:${F.couleurPnl(pnl)}">${esc(F.argent(pnl, { signe: true, dec: 2 }))}</span>
    </div>`;
  }
  BG.ligneTrade = ligneTrade;   // réutilisable (Bilan)
  function majTrades(e) {
    const l = (e.trades || []).slice().sort((a, b) => (b.t || 0) - (a.t || 0)).slice(0, 4);
    const cle = JSON.stringify(l);
    if (A.cleTrades === cle) return;
    A.cleTrades = cle;
    A.trades.innerHTML = '';
    A.trades.appendChild(ui.titreSection('clock.arrow.circlepath', 'Derniers trades', { texte: 'Tout voir', fn: () => BG.aller('bilan') }));
    const c = ui.carte('', 14);
    c.innerHTML = l.length ? l.map(ligneTrade).join('<div class="separateur"></div>')
      : '<div class="footnote doux" style="padding:8px 0">Aucun trade fermé pour l\'instant.</div>';
    A.trades.appendChild(c);
  }

  BG.enregistrerEspace('accueil', {
    titre: salut,
    sousTitre: sousTitre,
    icone: 'house.fill',
    rendre(el) {
      if (!A || A.el !== el) construire(el);
      maj();
    },
  });
})();
