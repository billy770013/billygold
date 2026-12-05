/* BillyGold PC — espace « Bilan » (copie de Espaces.swift:BilanView + CalendrierView.swift).
   Héros (réussite + total), puis Calendrier · Trades · Stats. Codé contre CONTRAT.md (window.BG).
   Classes préfixées .bl- (bilan.css). Heures en Europe/Paris, semaine qui commence le lundi. */
(function () {
  'use strict';
  if (!window.BG) { console.error('bilan.js : window.BG absent (socle.js doit être chargé avant)'); return; }
  const BG = window.BG;
  const PARIS = 'Europe/Paris';
  const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const num = v => (v == null || v === '' || isNaN(Number(v))) ? null : Number(v);
  const liste = a => Array.isArray(a) ? a : [];

  // ---------- icônes ----------
  const P = {
    'chevron.left': '<path d="M15 5l-7 7 7 7" fill="none" stroke="currentColor" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/>',
    'chevron.right': '<path d="M9 5l7 7-7 7" fill="none" stroke="currentColor" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/>',
    'checkmark': '<path d="M4.5 12.5l5 5L19.5 7" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>',
    'xmark': '<path d="M6 6l12 12M18 6L6 18" stroke="currentColor" stroke-width="3" stroke-linecap="round"/>',
    'scalemass.fill': '<path d="M7.2 7h9.6a2 2 0 0 1 1.95 1.55l2.2 10A2 2 0 0 1 19 21H5a2 2 0 0 1-1.95-2.45l2.2-10A2 2 0 0 1 7.2 7z"/><circle cx="12" cy="5" r="3" fill="none" stroke="currentColor" stroke-width="2"/>',
    'arrow.up.circle.fill': '<circle cx="12" cy="12" r="10.5"/><path d="M12 17V7.5M7.8 11.5L12 7.3l4.2 4.2" fill="none" stroke="#120b03" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>',
    'arrow.down.circle.fill': '<circle cx="12" cy="12" r="10.5"/><path d="M12 7v9.5M7.8 12.5l4.2 4.2 4.2-4.2" fill="none" stroke="#120b03" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>',
    'star.fill': '<path d="M12 1.8l3.1 6.4 7 1-5.1 4.9 1.2 7L12 17.8l-6.2 3.3 1.2-7L1.9 9.2l7-1z"/>',
    'exclamationmark.triangle.fill': '<path d="M10.3 3.2a2 2 0 0 1 3.4 0l8.6 15A2 2 0 0 1 20.6 21H3.4a2 2 0 0 1-1.7-2.8z"/><path d="M12 8.8v5" stroke="#120b03" stroke-width="2.3" stroke-linecap="round"/><circle cx="12" cy="17.2" r="1.3" fill="#120b03"/>',
    'sun.max.fill': '<circle cx="12" cy="12" r="4.8"/><path d="M12 1.5v3M12 19.5v3M1.5 12h3M19.5 12h3M4.6 4.6l2.1 2.1M17.3 17.3l2.1 2.1M4.6 19.4l2.1-2.1M17.3 6.7l2.1-2.1" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>',
    'cloud.rain.fill': '<path d="M7 15a4.5 4.5 0 0 1-.6-9 6 6 0 0 1 11.3 1.6A3.8 3.8 0 0 1 17.5 15z"/><path d="M8 18l-1 3M12.5 18l-1 3M17 18l-1 3" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>',
    'square.grid.2x2.fill': '<rect x="3" y="3" width="8" height="8" rx="2"/><rect x="13" y="3" width="8" height="8" rx="2"/><rect x="3" y="13" width="8" height="8" rx="2"/><rect x="13" y="13" width="8" height="8" rx="2"/>'
  };
  const DU_CONTRAT = new Set(['checkmark', 'xmark', 'exclamationmark.triangle.fill']);
  function ic(nom, classe) {
    let s = '';
    if (DU_CONTRAT.has(nom) && typeof BG.icone === 'function') { try { s = BG.icone(nom) || ''; } catch (e) { s = ''; } }
    if (!s && P[nom]) s = '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">' + P[nom] + '</svg>';
    return '<span class="bl-ic' + (classe ? ' ' + classe : '') + '">' + s + '</span>';
  }

  // ---------- mise en forme ----------
  const F = BG.fmt || {};
  const E = () => BG.etat || {};
  function symboleDevise() { const d = E().devise; return d === 'USD' ? '$' : (!d || d === 'EUR' ? '€' : d); }
  function argent(v, signe, dec) {
    v = num(v); if (v == null) return '—';
    if (F.argent) { try { return F.argent(v, { signe: signe, dec: dec }); } catch (e) { /* repli */ } }
    const pre = v < 0 ? '−' : (signe ? '+' : '');
    return pre + Math.abs(v).toLocaleString('fr-FR', { minimumFractionDigits: dec, maximumFractionDigits: dec }) + ' ' + symboleDevise();
  }
  function prix(v) {
    v = num(v); if (v == null) return '—';
    if (F.prix) { try { return F.prix(v); } catch (e) { /* repli */ } }
    const d = v < 10 ? 5 : (v < 300 ? 3 : 2);
    return v.toLocaleString('fr-FR', { minimumFractionDigits: d, maximumFractionDigits: d });
  }
  function pct0(v) { v = num(v); return v == null ? '—' : (v < 0 ? '−' : '') + Math.round(Math.abs(v)).toLocaleString('fr-FR') + ' %'; }
  const couleurPnl = v => v > 0.004 ? 'vert' : (v < -0.004 ? 'rouge' : 'doux');
  const vr = v => v >= 0 ? 'vert' : 'rouge';

  // Dates : tout en heure de Paris. Un jour = « AAAA-MM-JJ ».
  const fCle = new Intl.DateTimeFormat('sv-SE', { timeZone: PARIS, year: 'numeric', month: '2-digit', day: '2-digit' });
  const fHeure = new Intl.DateTimeFormat('fr-FR', { timeZone: PARIS, hour: '2-digit', minute: '2-digit' });
  const fCourt = new Intl.DateTimeFormat('fr-FR', { timeZone: PARIS, day: '2-digit', month: '2-digit' });
  const cleJour = t => fCle.format(new Date(t * 1000));
  const hhmm = t => fHeure.format(new Date(t * 1000));
  const jjmmHH = t => fCourt.format(new Date(t * 1000)) + ' ' + hhmm(t);           // Format.heure par défaut « dd/MM HH:mm »
  const dateUTC = cle => { const [y, m, d] = cle.split('-').map(Number); return new Date(Date.UTC(y, m - 1, d, 12)); };
  const fmtUTC = o => new Intl.DateTimeFormat('fr-FR', Object.assign({ timeZone: 'UTC' }, o));
  const fJourLong = fmtUTC({ weekday: 'long', day: 'numeric', month: 'long' });
  const fJourMoisCourt = fmtUTC({ day: 'numeric', month: 'short' });
  const fMoisAn = fmtUTC({ month: 'long', year: 'numeric' });
  const maj1 = s => s ? s.charAt(0).toUpperCase() + s.slice(1) : s;
  const motsMaj = s => s.replace(/(^|[\s'-])(\p{L})/gu, (m, a, b) => a + b.toUpperCase());
  function court(v) {                     // CalendrierView.court : « +619 », « −326 », « +4,3 », « +12 k »
    const s = v >= 0 ? '+' : '−', a = Math.abs(v);
    if (a >= 10000) return s + Math.round(a / 1000) + ' k';
    if (a >= 10) return s + Math.round(a);
    return s + a.toFixed(1).replace('.', ',');
  }
  const moisDe = cle => cle.slice(0, 7);  // « AAAA-MM »
  const moisPlus = (mois, n) => { let [y, m] = mois.split('-').map(Number); m += n; while (m > 12) { m -= 12; y++; } while (m < 1) { m += 12; y--; } return y + '-' + String(m).padStart(2, '0'); };

  // Trades fermés valides (le serveur peut envoyer des prix en texte).
  function trades() {
    return liste(E().trades).filter(t => t && num(t.t) != null).map(t => Object.assign({}, t, { t: Number(t.t), pnl: num(t.pnl) || 0 }));
  }

  // Statistiques : celles du serveur ; sinon recalculées comme serveur.py:statistiques.
  function stats() {
    const s = E().stats;
    if (s) return s;
    const ts = trades();
    if (!ts.length) return null;
    const gains = ts.filter(t => t.pnl > 0).map(t => t.pnl), pertes = ts.filter(t => t.pnl <= 0).map(t => t.pnl);
    const somme = a => a.reduce((x, y) => x + y, 0), r2 = v => Math.round(v * 100) / 100;
    const jours = {};
    ts.forEach(t => { const c = cleJour(t.t); const j = c.slice(8, 10) + '/' + c.slice(5, 7) + '/' + c.slice(0, 4); jours[j] = (jours[j] || 0) + t.pnl; });
    const par = {};
    ts.forEach(t => { const k = t.nom || t.symbole || '?'; const m = par[k] || (par[k] = { nb: 0, pnl: 0, gagnants: 0 }); m.nb++; m.pnl = r2(m.pnl + t.pnl); m.gagnants += t.pnl > 0 ? 1 : 0; });
    const je = Object.entries(jours);
    const mj = je.reduce((a, b) => b[1] > a[1] ? b : a), pj = je.reduce((a, b) => b[1] < a[1] ? b : a);
    const auj = cleJour(Date.now() / 1000);
    const d = dateUTC(auj), lundi = new Date(d.getTime() - ((d.getUTCDay() + 6) % 7) * 86400000).toISOString().slice(0, 10);
    return {
      nb: ts.length, gagnants: gains.length, taux: Math.round(gains.length / ts.length * 1000) / 10, total: r2(somme(ts.map(t => t.pnl))),
      gain_moyen: gains.length ? r2(somme(gains) / gains.length) : 0, perte_moyenne: pertes.length ? r2(somme(pertes) / pertes.length) : 0,
      facteur_profit: pertes.length && somme(pertes) ? r2(somme(gains) / -somme(pertes)) : null,
      meilleur_trade: Math.max(...ts.map(t => t.pnl)), pire_trade: Math.min(...ts.map(t => t.pnl)),
      meilleur_jour: { jour: mj[0], pnl: r2(mj[1]) }, pire_jour: { jour: pj[0], pnl: r2(pj[1]) }, par_marche: par,
      aujourdhui: r2(somme(ts.filter(t => cleJour(t.t) === auj).map(t => t.pnl))),
      semaine: r2(somme(ts.filter(t => cleJour(t.t) >= lundi).map(t => t.pnl)))
    };
  }

  // ---------- état local ----------
  const S = { vue: 'calendrier', filtre: 'Tous', mois: moisDe(cleJour(Date.now() / 1000)), choisi: null, entree: true, premiere: true, valeurs: {} };
  let racine = null;
  const app = rang => S.entree ? ` bl-app" style="--rang:${Math.min(rang, 10)}` : '';

  function arc(valeur, couleur, ep, taille, cle) {
    const r = (taille - ep) / 2, c = taille / 2, v = Math.max(0, Math.min(1, valeur || 0));
    const avant = S.valeurs[cle] != null ? S.valeurs[cle] : 0;
    return `<svg class="bl-arc" viewBox="0 0 ${taille} ${taille}" width="${taille}" height="${taille}" aria-hidden="true">
      <defs><linearGradient id="blg-${cle}" x1="0" x2="1"><stop offset="0" stop-color="${couleur}" stop-opacity=".7"/><stop offset="1" stop-color="${couleur}"/></linearGradient></defs>
      <circle cx="${c}" cy="${c}" r="${r}" pathLength="100" fill="none" stroke="rgba(255,255,255,.09)" stroke-width="${ep}" stroke-linecap="round" stroke-dasharray="76 100" transform="rotate(133.2 ${c} ${c})"/>
      <circle class="bl-anim" data-k="${cle}" data-v="${v}" data-arc="1" cx="${c}" cy="${c}" r="${r}" pathLength="100" fill="none" stroke="url(#blg-${cle})" stroke-width="${ep}" stroke-linecap="round" stroke-dasharray="${(avant * 76).toFixed(2)} 100" transform="rotate(133.2 ${c} ${c})" style="opacity:${avant > 0 ? 1 : 0};filter:drop-shadow(0 0 4px ${couleur}b3)"/>
    </svg>`;
  }
  function barre(part, couleur, cle) {
    const v = Math.max(0, Math.min(1, part || 0)), avant = S.valeurs[cle] != null ? S.valeurs[cle] : 0;
    return `<div class="bl-barre"><i class="bl-anim" data-k="${esc(cle)}" data-v="${v}" style="width:${avant * 100}%;--c:${couleur}"></i></div>`;
  }
  // Recalcul de style forcé puis pose immédiate : la transition CSS part sans dépendre des images (rAF).
  function animer(el) {
    void el.offsetWidth;
    el.querySelectorAll('.bl-anim').forEach(a => {
      const v = +a.dataset.v; S.valeurs[a.dataset.k] = v;
      if (a.dataset.arc) { a.style.opacity = v > 0 ? 1 : 0; a.setAttribute('stroke-dasharray', (v * 76).toFixed(2) + ' 100'); } else a.style.width = (v * 100) + '%';
    });
  }

  // ---------- squelette ----------
  function construire(el) {
    el.innerHTML = `
      <div class="bl">
        <section class="bl-heros bl-verre bl-r30"></section>
        <div class="bl-seg" role="tablist">
          <span class="bl-seg-pilule"></span>
          <button type="button" role="tab" data-vue="calendrier">Calendrier</button>
          <button type="button" role="tab" data-vue="trades">Trades</button>
          <button type="button" role="tab" data-vue="stats">Stats</button>
        </div>
        <div class="bl-contenu"></div>
      </div>`;
    el.addEventListener('click', clic);
    el.__bl = true;
  }

  function maj() {
    if (!racine || !racine.__bl) return;
    const e = BG.etat;
    const bl = racine.querySelector('.bl');
    bl.classList.toggle('bl-vide', !e);
    if (!e) {
      racine.querySelector('.bl-contenu').innerHTML = '<div class="bl-chargement"><span>Au</span></div>';
      return;
    }
    const heros = racine.querySelector('.bl-heros');
    if (S.premiere) { S.premiere = false; heros.classList.add('bl-app'); heros.style.setProperty('--rang', 1); racine.querySelector('.bl-seg').classList.add('bl-app'); racine.querySelector('.bl-seg').style.setProperty('--rang', 2); }
    heros.innerHTML = herosHTML();
    const seg = racine.querySelector('.bl-seg');
    seg.dataset.choix = S.vue;
    seg.querySelectorAll('button').forEach(b => { const c = b.dataset.vue === S.vue; b.classList.toggle('choisi', c); b.setAttribute('aria-selected', c); });
    const contenu = racine.querySelector('.bl-contenu');
    contenu.innerHTML = `<div class="bl-vue bl-vue-${S.vue}${S.entree ? ' bl-change' : ''}">` +
      (S.vue === 'trades' ? vueTrades() : (S.vue === 'stats' ? vueStats() : vueCalendrier())) + '</div>';
    animer(racine);
    S.entree = false;
  }

  function herosHTML() {
    const s = stats() || {};
    const total = num(s.total) || 0;
    const mini = (t, v) => `<div class="bl-mini"><small>${t}</small><b class="bl-c-${couleurPnl(num(v) || 0)}">${num(v) == null ? '—' : argent(v, true, 0)}</b></div>`;
    return `
      <div class="bl-heros-arc">${arc((num(s.taux) || 0) / 100, '#FFC74A', 10, 104, 'heros')}
        <div class="bl-heros-centre"><b>${s.taux != null ? pct0(s.taux) : '—'}</b><small>réussite</small></div></div>
      <div class="bl-heros-txt">
        <div class="bl-etiquette">Total des trades</div>
        <div class="bl-montant bl-c-${couleurPnl(total)}">${argent(total, true, 2)}</div>
        <div class="bl-heros-nb">${s.gagnants || 0} gagnants sur ${s.nb || 0}</div>
        <div class="bl-minis">${mini("Aujourd'hui", s.aujourdhui)}${mini('Semaine', s.semaine)}</div>
      </div>`;
  }

  // ---------- Calendrier ----------
  function vueCalendrier() {
    const ts = trades();
    const parJour = {};
    ts.forEach(t => { (parJour[cleJour(t.t)] = parJour[cleJour(t.t)] || []).push(t); });
    const total = l => l.reduce((a, t) => a + t.pnl, 0);
    const aujourdhui = cleJour(Date.now() / 1000), moisCourant = moisDe(aujourdhui);
    const premier = ts.length ? moisDe(cleJour(Math.min(...ts.map(t => t.t)))) : moisCourant;
    if (S.mois > moisCourant) S.mois = moisCourant;
    const mois = S.mois;
    const duMois = Object.keys(parJour).filter(k => moisDe(k) === mois);
    const totalMois = duMois.reduce((a, k) => a + total(parJour[k]), 0);
    const [y, m] = mois.split('-').map(Number);
    const nb = new Date(Date.UTC(y, m, 0)).getUTCDate();
    const vides = (new Date(Date.UTC(y, m - 1, 1)).getUTCDay() + 6) % 7;     // lundi = 0
    const gauche = mois > premier, droite = mois < moisCourant;

    let cases = '';
    for (let i = 0; i < vides; i++) cases += '<span class="bl-case vide"></span>';
    for (let d = 1; d <= nb; d++) {
      const cle = mois + '-' + String(d).padStart(2, '0');
      const l = parJour[cle], pnl = l ? total(l) : null;
      const auj = cle === aujourdhui, futur = cle > aujourdhui, choisi = S.choisi === cle;
      const cls = ['bl-case', l ? (pnl >= 0 ? 'gagne' : 'perd') : (futur ? 'futur' : 'rien'), auj ? 'auj' : '', choisi ? 'choisi' : ''].join(' ');
      cases += `<button type="button" class="${cls}" ${l ? `data-jour="${cle}" aria-pressed="${choisi}"` : 'disabled'} aria-label="${d}${l ? ' : ' + esc(argent(pnl, true, 2)) : ''}">
        <span class="bl-case-n">${d}</span><span class="bl-case-v bl-c-${l ? vr(pnl) : 'doux'}">${l ? court(pnl) : '&nbsp;'}</span></button>`;
    }
    const carte = `<section class="bl-verre bl-carte bl-mois${app(3)}">
      <div class="bl-mois-tete">
        <button type="button" class="bl-fleche" data-mois="-1" ${gauche ? '' : 'disabled'} aria-label="Mois précédent">${ic('chevron.left')}</button>
        <div class="bl-mois-titre"><b>${esc(maj1(fMoisAn.format(dateUTC(mois + '-15'))))}</b>
          ${duMois.length ? `<span class="bl-mois-total bl-c-${vr(totalMois)}">${argent(totalMois, true, 2)}</span>` : '<span class="bl-mois-rien">aucun trade fermé</span>'}</div>
        <button type="button" class="bl-fleche" data-mois="1" ${droite ? '' : 'disabled'} aria-label="Mois suivant">${ic('chevron.right')}</button>
      </div>
      <div class="bl-jours-sem">${['L', 'M', 'M', 'J', 'V', 'S', 'D'].map(l => `<span>${l}</span>`).join('')}</div>
      <div class="bl-grille-mois">${cases}</div>
      <div class="bl-legende"><span><i class="vert"></i>jour gagnant</span><span><i class="rouge"></i>jour perdant</span><em>clique sur un jour</em></div>
    </section>`;

    let detail = '';
    if (S.choisi && parJour[S.choisi]) {
      const l = parJour[S.choisi].slice().sort((a, b) => a.t - b.t), tot = total(l), g = l.filter(t => t.pnl > 0).length;
      detail = `<section class="bl-verre bl-carte bl-detail" data-cle="${S.choisi}">
        <div class="bl-detail-tete"><b>${esc(maj1(fJourLong.format(dateUTC(S.choisi))))}</b><span class="bl-c-${vr(tot)}">${argent(tot, true, 2)}</span></div>
        <div class="bl-detail-nb">${l.length} trade${l.length > 1 ? 's' : ''} · ${g} gagnant${g > 1 ? 's' : ''}</div>
        ${l.map(t => `<div class="bl-detail-ligne">
          <time>${hhmm(t.t)}</time><b class="bl-c-${t.sens === 'ACHAT' ? 'vert' : 'rouge'}">${esc(t.sens)}</b>
          <span class="bl-dl-nom">${esc(t.tactique || t.nom || '')}</span><span class="bl-dl-raison">${esc(t.raison || '')}</span>
          <strong class="bl-c-${vr(t.pnl)}">${argent(t.pnl, true, 2)}</strong></div>`).join('')}
      </section>`;
    }

    let bilan = '';
    if (duMois.length) {
      const tot = duMois.map(k => ({ jour: k, pnl: total(parJour[k]) }));
      const g = tot.filter(x => x.pnl > 0).length;
      const meilleur = tot.reduce((a, b) => b.pnl > a.pnl ? b : a), pire = tot.reduce((a, b) => b.pnl < a.pnl ? b : a);
      const moyenne = tot.reduce((a, x) => a + x.pnl, 0) / tot.length;
      const jc = k => fJourMoisCourt.format(dateUTC(k));
      const tuile = (t, v, c) => `<div class="bl-tuile"><small>${esc(t)}</small><b class="bl-c-${c}">${esc(v)}</b></div>`;
      bilan = `<section class="bl-verre bl-carte bl-bilan-mois${app(4)}">
        <div class="bl-etiquette">Bilan du mois</div>
        <div class="bl-tuiles">
          ${tuile('Jours gagnants', String(g), 'vert')}
          ${tuile('Jours perdants', String(tot.length - g), tot.length - g > 0 ? 'rouge' : 'doux')}
          ${tuile('Meilleur jour · ' + jc(meilleur.jour), argent(meilleur.pnl, true, 2), vr(meilleur.pnl))}
          ${tot.length > 1 ? tuile('Pire jour · ' + jc(pire.jour), argent(pire.pnl, true, 2), vr(pire.pnl)) : ''}
          ${tuile('Moyenne par jour', argent(moyenne, true, 2), vr(moyenne))}
          ${tuile('Jours avec trades', String(tot.length), 'blanc')}
        </div></section>`;
    }
    return `<div class="bl-cal">${carte}<div class="bl-cal-droite">${detail}${bilan}</div></div>`;
  }

  // ---------- Trades ----------
  function ligneTrade(t) {
    const c = couleurPnl(t.pnl);
    const l2 = [num(t.lot) != null ? Number(t.lot).toFixed(2) + ' lot' : null, t.tactique ? t.tactique + (t.manuel === true ? ' · à la main' : '') : null, t.raison].filter(Boolean).join(' · ');
    return `<div class="bl-trade">
      <span class="bl-trade-ic bl-fond-${c}">${ic(t.pnl >= 0 ? 'checkmark' : 'xmark')}</span>
      <div class="bl-trade-txt"><b>${esc(t.sens)} · ${esc(t.nom || 'Or')}</b><span>${esc(l2)}</span><small>${prix(t.entree)} → ${prix(t.sortie)} · ${jjmmHH(t.t)}</small></div>
      <strong class="bl-c-${c}">${argent(t.pnl, true, 2)}</strong>
    </div>`;
  }
  function vueTrades() {
    const tous = trades().sort((a, b) => b.t - a.t);
    const noms = Array.from(new Set(tous.map(t => t.nom).filter(Boolean))).sort();
    if (S.filtre !== 'Tous' && !noms.includes(S.filtre)) S.filtre = 'Tous';
    const vue = S.filtre === 'Tous' ? tous : tous.filter(t => t.nom === S.filtre);
    let h = '';
    if (noms.length > 1) {
      h += `<div class="bl-filtres${app(3)}">` + ['Tous'].concat(noms).map(n => `<button type="button" class="bl-filtre${n === S.filtre ? ' choisi' : ''}" data-filtre="${esc(n)}">${esc(n)}</button>`).join('') + '</div>';
    }
    if (!vue.length) return h + `<div class="bl-verre bl-carte bl-vide-txt${app(3)}">Pas encore de trade fermé. Ils apparaîtront ici dès que le robot en aura terminé un.</div>`;
    const jours = {};
    vue.forEach(t => { (jours[cleJour(t.t)] = jours[cleJour(t.t)] || []).push(t); });
    const cles = Object.keys(jours).sort().reverse().slice(0, 60);
    h += '<div class="bl-jours">' + cles.map((k, i) => {
      const ts = jours[k], somme = ts.reduce((a, t) => a + t.pnl, 0);
      return `<section class="bl-verre bl-carte bl-jour${app(Math.min(i, 6) + 3)}">
        <div class="bl-jour-tete"><b>${esc(motsMaj(fJourLong.format(dateUTC(k))))}</b><span class="bl-c-${couleurPnl(somme)}">${argent(somme, true, 2)}</span></div>
        ${ts.map(ligneTrade).join('')}
      </section>`;
    }).join('') + '</div>';
    return h;
  }

  // ---------- Stats ----------
  function vueStats() {
    const s = stats();
    if (!s || !(s.nb > 0)) return `<div class="bl-verre bl-carte bl-vide-txt${app(3)}">Pas encore de trade : les statistiques arrivent avec le premier trade fermé.</div>`;
    const e2 = (v, d) => v == null ? '—' : argent(v, true, d == null ? 2 : d);
    const cases = [
      ['Facteur de profit', s.facteur_profit != null ? Number(s.facteur_profit).toFixed(2) : 'aucune perte', 'or', 'scalemass.fill'],
      ['Gain moyen', e2(s.gain_moyen), 'vert', 'arrow.up.circle.fill'],
      ['Perte moyenne', s.perte_moyenne == null ? 'aucune perte' : e2(s.perte_moyenne), 'rouge', 'arrow.down.circle.fill'],
      ['Meilleur trade', e2(s.meilleur_trade), 'vert', 'star.fill'],
      ['Pire trade', e2(s.pire_trade), 'rouge', 'exclamationmark.triangle.fill']
    ];
    if (s.meilleur_jour) cases.push(['Meilleur jour', e2(s.meilleur_jour.pnl, 0) + ' · ' + s.meilleur_jour.jour, 'vert', 'sun.max.fill']);
    if (s.pire_jour && (!s.meilleur_jour || s.pire_jour.jour !== s.meilleur_jour.jour)) cases.push(['Pire jour', e2(s.pire_jour.pnl, 0) + ' · ' + s.pire_jour.jour, 'rouge', 'cloud.rain.fill']);
    let h = '<div class="bl-stats">' + cases.map((c, i) => `<div class="bl-verre bl-r22 bl-case-stat${app(i + 3)}">
      <span class="bl-stat-ic bl-teinte-${c[2]}">${ic(c[3])}</span><small>${c[0]}</small><b>${esc(c[1])}</b></div>`).join('') + '</div>';
    const pm = s.par_marche || {}, ks = Object.keys(pm).sort();
    if (ks.length > 1) {
      const maxi = Math.max(Math.max(...ks.map(k => Math.abs(num(pm[k].pnl) || 0))), 1);
      const hex = { vert: '#30D159', rouge: '#FF453B', doux: 'rgba(255,255,255,.62)' };
      h += `<div class="bl-titre-section${app(10)}"><span class="bl-ts-ic">${ic('square.grid.2x2.fill')}</span><span>Par marché</span></div>
        <section class="bl-verre bl-carte bl-par-marche${app(10)}">` + ks.map(k => {
        const v = pm[k], p = num(v.pnl) || 0, c = couleurPnl(p);
        return `<div class="bl-pm"><div class="bl-pm-l"><b>${esc(k)}</b><small>${v.gagnants || 0}/${v.nb || 0} gagnants</small><span class="bl-c-${c}">${argent(p, true, 2)}</span></div>
          ${barre(Math.abs(p) / maxi, hex[c], 'pm:' + k)}</div>`;
      }).join('') + '</section>';
    }
    return h;
  }

  // ---------- actions ----------
  function clic(ev) {
    const b = ev.target.closest('button');
    if (!b || !racine.contains(b) || b.disabled) return;
    if (b.dataset.vue) { if (b.dataset.vue !== S.vue) { S.vue = b.dataset.vue; S.entree = true; maj(); } }
    else if (b.dataset.mois) { S.mois = moisPlus(S.mois, Number(b.dataset.mois)); S.choisi = null; maj(); }
    else if (b.dataset.jour) {
      S.choisi = S.choisi === b.dataset.jour ? null : b.dataset.jour; maj();
      if (S.choisi && window.innerWidth < 1100) {           // sur un écran étroit, le détail est sous le calendrier
        const d = racine.querySelector('.bl-detail'); if (d && d.scrollIntoView) d.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
      }
    }
    else if (b.dataset.filtre) { S.filtre = b.dataset.filtre; maj(); }
  }

  // Le socle appelle rendre(el, {entree}) à l'affichage puis après chaque chargement ; l'écouteur « etat »
  // couvre un socle qui ne le ferait pas. Un même état n'est jamais rendu deux fois, un espace caché attend son retour.
  let dernierEtat;
  function rendu() { dernierEtat = BG.etat; maj(); }
  BG.enregistrerEspace('bilan', {
    titre: 'Bilan',
    sousTitre: 'Tous tes résultats, jour par jour.',
    icone: 'chart.bar.xaxis',
    rendre(el, info) {
      if (racine !== el || !el.__bl) { racine = el; construire(el); S.entree = true; S.premiere = true; }
      if (info && info.entree) S.entree = true;
      rendu();
    }
  });
  if (typeof BG.on === 'function') {
    BG.on('etat', () => {
      Promise.resolve().then(() => {
        if (racine && racine.isConnected && !racine.closest('[hidden]') && dernierEtat !== BG.etat) rendu();
      });
    });
    BG.on('espace', id => { if (id === 'bilan') S.entree = true; });
  }
})();
