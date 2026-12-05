/* BillyGold PC — espace « Robot » (copie de RobotEspace.swift + Espaces.swift:RobotEspace).
   Orbe vivant, état, verdict, compte à rebours, puis Analyse (duel, tactiques, conditions, lancer un trade)
   ou Journal (frise). Codé contre CONTRAT.md (window.BG). Classes préfixées .rb- (robot.css). */
(function () {
  'use strict';
  if (!window.BG) { console.error('robot.js : window.BG absent (socle.js doit être chargé avant)'); return; }
  const BG = window.BG;

  // ---------- petits outils ----------
  const ORDRE = ['BTCUSD', 'XAUUSD', 'XAGUSD', 'US30', 'US500', 'USTEC', 'DE40', 'EURUSD', 'USDCHF', 'USDJPY', 'AUDUSD'];
  const NOMS = { XAUUSD: 'Or', BTCUSD: 'Bitcoin', XAGUSD: 'Argent', US30: 'Dow Jones', US500: 'S&P 500', USTEC: 'Nasdaq', DE40: 'DAX' };
  const PARIS = 'Europe/Paris';
  const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const num = v => (v == null || v === '' || isNaN(Number(v))) ? null : Number(v);

  // Icônes : celles du contrat viennent de BG.icone (même dessin que le reste de l'app), les autres sont ici.
  const P = {
    'scope': '<circle cx="12" cy="12" r="7.5" fill="none" stroke="currentColor" stroke-width="2.2"/><circle cx="12" cy="12" r="2.4"/><path d="M12 1.5v5M12 17.5v5M1.5 12h5M17.5 12h5" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>',
    'text.book.closed.fill': '<path d="M6 2h12a2 2 0 0 1 2 2v14H7.5a1.5 1.5 0 0 0 0 3H20v1H7.5A3.5 3.5 0 0 1 4 18.5V4a2 2 0 0 1 2-2z"/><path d="M8 6h8M8 9.5h6" stroke="rgba(0,0,0,.45)" stroke-width="1.6" stroke-linecap="round"/>',
    'person.3.fill': '<circle cx="12" cy="7" r="3.4"/><path d="M5.8 19c0-3.6 2.8-6 6.2-6s6.2 2.4 6.2 6z"/><circle cx="5" cy="9" r="2.4"/><path d="M.6 18c0-2.6 1.9-4.4 4.4-4.4 1 0 1.8.2 2.5.7C6 15.6 5.2 16.9 5 18z"/><circle cx="19" cy="9" r="2.4"/><path d="M23.4 18c0-2.6-1.9-4.4-4.4-4.4-1 0-1.8.2-2.5.7 1.5 1.3 2.3 2.6 2.5 3.7z"/>',
    'hourglass': '<path d="M6 2.5h12M6 21.5h12M7.5 2.5v3.2c0 2.2 2.2 3.8 4.5 6.3-2.3 2.5-4.5 4.1-4.5 6.3v3.2M16.5 2.5v3.2c0 2.2-2.2 3.8-4.5 6.3 2.3 2.5 4.5 4.1 4.5 6.3v3.2" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>',
    'chevron.down': '<path d="M5 9l7 7 7-7" fill="none" stroke="currentColor" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/>',
    'checkmark.circle.fill': '<circle cx="12" cy="12" r="10.5"/><path d="M7.3 12.4l3.2 3.2 6.2-6.6" fill="none" stroke="#120b03" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>',
    'xmark.circle': '<circle cx="12" cy="12" r="9.6" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M8.6 8.6l6.8 6.8M15.4 8.6l-6.8 6.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>',
    'info.circle.fill': '<circle cx="12" cy="12" r="10.5"/><circle cx="12" cy="7.3" r="1.5" fill="#120b03"/><path d="M12 11v6.5" stroke="#120b03" stroke-width="2.4" stroke-linecap="round"/>',
    'arrow.up.right.circle.fill': '<circle cx="12" cy="12" r="10.5"/><path d="M8.5 15.5l7-7M10 8.5h5.5V14" fill="none" stroke="#120b03" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>',
    'arrow.down.right.circle.fill': '<circle cx="12" cy="12" r="10.5"/><path d="M8.5 8.5l7 7M15.5 10v5.5H10" fill="none" stroke="#120b03" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>',
    'hand.raised.circle.fill': '<circle cx="12" cy="12" r="10.5"/><path d="M9 13.5V8.6a.9.9 0 0 1 1.8 0V12m0-4.6V6.8a.9.9 0 0 1 1.8 0V12m0-4.8a.9.9 0 0 1 1.8 0V12m0-3a.9.9 0 0 1 1.8 0v4.6c0 2.6-1.8 4.4-4.2 4.4-1.8 0-2.8-.8-3.8-2.4L7 13.6a.9.9 0 0 1 1.5-1z" fill="#120b03"/>',
    'arrow.up': '<path d="M12 20V5M5.5 11.5L12 5l6.5 6.5" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>',
    'arrow.down': '<path d="M12 4v15M5.5 12.5L12 19l6.5-6.5" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>',
    'hand.raised.fill': '<path d="M7 13.5V7a1.4 1.4 0 0 1 2.8 0v4.5V4.6a1.4 1.4 0 0 1 2.8 0v6.9V5.4a1.4 1.4 0 0 1 2.8 0v6.6-3.6a1.4 1.4 0 0 1 2.8 0V15c0 4-2.8 7-6.6 7-2.8 0-4.4-1.3-5.9-3.8l-2.2-3.7a1.4 1.4 0 0 1 2.4-1.4z"/>',
    'lock.fill': '<rect x="4.5" y="10.5" width="15" height="11" rx="2.6"/><path d="M8 10.5V7.5a4 4 0 0 1 8 0v3" fill="none" stroke="currentColor" stroke-width="2.4"/>',
    'minus': '<path d="M5 12h14" stroke="currentColor" stroke-width="3.2" stroke-linecap="round"/>',
    'xmark': '<path d="M6 6l12 12M18 6L6 18" stroke="currentColor" stroke-width="3" stroke-linecap="round"/>',
    'checkmark': '<path d="M4.5 12.5l5 5L19.5 7" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>',
    'arrow.up.right': '<path d="M6 18L18 6M8.5 6H18v9.5" fill="none" stroke="currentColor" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/>',
    'arrow.down.right': '<path d="M6 6l12 12M18 8.5V18H8.5" fill="none" stroke="currentColor" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/>',
    'bolt.fill': '<path d="M13.5 1.5L4 13.5h6.5L9.5 22.5 20 9.8h-6.6z"/>',
    'cpu.fill': '<rect x="5" y="5" width="14" height="14" rx="3"/><rect x="9" y="9" width="6" height="6" rx="1.2" fill="rgba(0,0,0,.35)"/><path d="M9 1.5v3.5M15 1.5v3.5M9 19v3.5M15 19v3.5M1.5 9H5M1.5 15H5M19 9h3.5M19 15h3.5" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>',
    'timer': '<circle cx="12" cy="13.5" r="8.2" fill="none" stroke="currentColor" stroke-width="2.2"/><path d="M12 13.5V9M9.5 2h5M12 2v3.2" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>',
    'exclamationmark.triangle.fill': '<path d="M10.3 3.2a2 2 0 0 1 3.4 0l8.6 15A2 2 0 0 1 20.6 21H3.4a2 2 0 0 1-1.7-2.8z"/><path d="M12 8.8v5" stroke="#120b03" stroke-width="2.3" stroke-linecap="round"/><circle cx="12" cy="17.2" r="1.3" fill="#120b03"/>'
  };
  const DU_CONTRAT = new Set(['bolt.fill', 'cpu.fill', 'xmark', 'checkmark', 'arrow.up.right', 'arrow.down.right', 'timer', 'exclamationmark.triangle.fill']);
  function ic(nom, classe) {
    let s = '';
    if (DU_CONTRAT.has(nom) && typeof BG.icone === 'function') { try { s = BG.icone(nom) || ''; } catch (e) { s = ''; } }
    if (!s && P[nom]) s = '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">' + P[nom] + '</svg>';
    return '<span class="rb-ic' + (classe ? ' ' + classe : '') + '">' + s + '</span>';
  }

  // Mise en forme : celle du socle si elle existe, sinon la même règle que Format.swift.
  const F = BG.fmt || {};
  function prix(v) {
    v = num(v); if (v == null) return '—';
    if (F.prix) { try { return F.prix(v); } catch (e) { /* repli */ } }
    const d = v < 10 ? 5 : (v < 300 ? 3 : 2);
    return v.toLocaleString('fr-FR', { minimumFractionDigits: d, maximumFractionDigits: d });
  }
  function pct(v, dec, signe) {
    v = num(v); if (v == null) return '—';
    if (F.pct) { try { return F.pct(v, { dec: dec, signe: signe }); } catch (e) { /* repli */ } }
    const pre = v < 0 ? '−' : (signe ? '+' : '');
    return pre + Math.abs(v).toLocaleString('fr-FR', { minimumFractionDigits: dec, maximumFractionDigits: dec }) + ' %';
  }
  function echeance(e) {
    if (F.echeance) { try { const r = F.echeance(e); if (r) return r; } catch (x) { /* repli */ } }
    return ({ M15: '15 min', M30: '30 min', H1: '1 heure', H4: '4 heures', D1: '1 jour', W1: '1 semaine' })[e] || (e || '—');
  }
  function echeanceCourte(e) {
    if (!e) return null;
    if (F.echeanceCourte) { try { const r = F.echeanceCourte(e); if (r) return r; } catch (x) { /* repli */ } }
    return ({ M15: '15 min', M30: '30 min', H1: '1 h', H4: '4 h', D1: '1 jour', W1: '1 sem.' })[e] || e;
  }
  const fHeure = new Intl.DateTimeFormat('fr-FR', { timeZone: PARIS, hour: '2-digit', minute: '2-digit' });
  const fJourCourt = new Intl.DateTimeFormat('fr-FR', { timeZone: PARIS, weekday: 'long', day: 'numeric', month: 'short' });
  const hhmm = t => fHeure.format(new Date(t * 1000));
  const motsMaj = s => s.replace(/(^|[\s'-])(\p{L})/gu, (m, a, b) => a + b.toUpperCase()); // .capitalized de Swift
  function duree(s) {
    const t = Math.floor(s), h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), sec = t % 60;
    const z = n => String(n).padStart(2, '0');
    return h > 0 ? `${h} h ${z(m)} min ${z(sec)} s` : `${m} min ${z(sec)} s`;
  }

  // ---------- lecture de l'état ----------
  const E = () => BG.etat || {};
  const R = () => BG.reglages || E().reglages || {};
  const connecte = () => E().connecte === true;
  const actif = () => R().actif !== false;
  const estBTC = () => E().marche === 'btc';
  const estReel = () => !!(E().mt5 && E().mt5.reel === true);
  const symbolePrincipal = () => estBTC() ? 'BTCUSD' : 'XAUUSD';
  const nomMarche = k => { const m = (E().marches || {})[k]; return (m && m.nom) || NOMS[k] || k; };
  const aPosition = t => t && t.position != null && t.position !== false;
  const liste = a => Array.isArray(a) ? a : [];
  function marchesActifs() {
    const ms = E().marches || {};
    const l = ORDRE.filter(k => ms[k] && ms[k].actif === true);
    return l.length ? l : [symbolePrincipal()];
  }

  // ---------- état local de l'écran (survit aux rechargements toutes les 20 s) ----------
  const S = {
    partie: 'marche', symbole: 'XAUUSD', ouverts: new Set(), filtre: 'Tous',   // comme AnalyseRobot : XAUUSD au départ
    lancers: {},            // id tactique -> {envoi, reussi, reponse}
    animes: new Set(),      // listes de conditions déjà animées
    barres: {},             // largeur précédente des barres (transition douce)
    entree: true,           // première peinture : effet « apparition »
    sens: 'g'               // glissement du contenu à l'entrée
  };
  let racine = null;

  // ---------- composants ----------
  function arc(valeur, couleur, epaisseur, taille, cle) {
    // Arc de 76 % du cercle, ouverture en bas (Arc de Motion.swift).
    const r = (taille - epaisseur) / 2, c = taille / 2, v = Math.max(0, Math.min(1, valeur || 0));
    const id = 'rbg' + Math.random().toString(36).slice(2, 8);
    const avant = S.barres[cle] != null ? S.barres[cle] : 0;
    return `<svg class="rb-arc" viewBox="0 0 ${taille} ${taille}" width="${taille}" height="${taille}" aria-hidden="true">
      <defs><linearGradient id="${id}" x1="0" x2="1" y1="0" y2="0"><stop offset="0" stop-color="${couleur}" stop-opacity=".7"/><stop offset="1" stop-color="${couleur}"/></linearGradient></defs>
      <circle cx="${c}" cy="${c}" r="${r}" pathLength="100" fill="none" stroke="rgba(255,255,255,.09)" stroke-width="${epaisseur}" stroke-linecap="round" stroke-dasharray="76 100" transform="rotate(133.2 ${c} ${c})"/>
      <circle class="rb-arc-v" data-k="${esc(cle)}" data-v="${v}" cx="${c}" cy="${c}" r="${r}" pathLength="100" fill="none" stroke="url(#${id})" stroke-width="${epaisseur}" stroke-linecap="round" stroke-dasharray="${(avant * 76).toFixed(2)} 100" transform="rotate(133.2 ${c} ${c})" style="opacity:${avant > 0 ? 1 : 0};filter:drop-shadow(0 0 4px ${couleur}b3)"/>
    </svg>`;
  }
  function barre(part, couleur, cle) {
    const v = Math.max(0, Math.min(1, part || 0));
    const avant = S.barres[cle] != null ? S.barres[cle] : 0;
    return `<div class="rb-barre"><i class="rb-barre-v" data-k="${esc(cle)}" data-v="${v}" style="width:${avant * 100}%;--c:${couleur}"></i></div>`;
  }
  // Les barres et anneaux partent de leur valeur précédente (0 la 1re fois) et glissent vers la nouvelle.
  // Recalcul de style forcé puis pose immédiate : la transition CSS part sans dépendre des images (rAF).
  function lancerAnimations(el) {
    void el.offsetWidth;
    el.querySelectorAll('.rb-barre-v').forEach(b => { const v = +b.dataset.v; b.style.width = (v * 100) + '%'; S.barres[b.dataset.k] = v; });
    el.querySelectorAll('.rb-arc-v').forEach(a => { const v = +a.dataset.v; a.style.opacity = v > 0 ? 1 : 0; a.setAttribute('stroke-dasharray', (v * 76).toFixed(2) + ' 100'); S.barres[a.dataset.k] = v; });
  }
  const radar = () => '<div class="rb-radar" aria-hidden="true"><i></i><i></i><i></i><b></b><em></em><u></u></div>';
  const app = (rang) => S.entree ? ` rb-app" style="--rang:${Math.min(rang, 10)}` : '';

  function compteARebours(cible) {
    return `<div class="rb-rebours" data-cible="${cible == null ? '' : cible}">${texteRebours(cible)}</div>`;
  }
  function texteRebours(cible) {
    cible = num(cible);
    let txt;
    if (cible == null) {
      txt = '<div class="rb-rb-l1 doux">Calcul de la prochaine analyse…</div>';
    } else {
      const reste = cible - Date.now() / 1000;
      txt = reste > 0
        ? `<div class="rb-rb-l1">Prochaine analyse dans ${duree(reste)}</div><div class="rb-rb-l2">à ${hhmm(cible)} · le robot n'entre que si le signal est confirmé</div>`
        : '<div class="rb-rb-l1">Analyse en cours…</div><div class="rb-rb-l2">Le marché vient de clôturer une bougie (ou il est fermé).</div>';
    }
    return ic('timer', 'rb-rb-ic') + '<div class="rb-rb-txt">' + txt + '</div>';
  }
  setInterval(() => {
    document.querySelectorAll('.rb-rebours').forEach(r => { r.innerHTML = texteRebours(r.dataset.cible === '' ? null : r.dataset.cible); });
  }, 1000);

  // ---------- squelette (créé une fois : l'orbe garde son animation) ----------
  function construire(el) {
    el.innerHTML = `
      <div class="rb">
        <div class="rb-grille">
          <div class="rb-gauche">
            <section class="rb-coeur rb-verre rb-r30 rb-app" style="--rang:1">
              <div class="rb-orbe" aria-hidden="true">
                <span class="rb-onde"></span><span class="rb-onde"></span><span class="rb-onde"></span>
                <span class="rb-anneau1"></span>
                <svg class="rb-anneau2" viewBox="0 0 120 120"><path d="M110.4 60 A50.4 50.4 0 0 1 19.2 89.6" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-dasharray="2 5"/></svg>
                <span class="rb-sphere"><span class="rb-sphere-ic">${ic('cpu.fill')}</span></span>
              </div>
              <div class="rb-coeur-infos"></div>
            </section>
            <div class="rb-seg rb-app" style="--rang:2" role="tablist">
              <span class="rb-seg-pilule"></span>
              <button type="button" role="tab" data-partie="marche">${ic('scope')}<span>Analyse</span></button>
              <button type="button" role="tab" data-partie="journal">${ic('text.book.closed.fill')}<span>Journal</span></button>
            </div>
          </div>
          <div class="rb-droite"></div>
        </div>
      </div>`;
    el.addEventListener('click', clic);
    el.__rb = true;
  }

  // ---------- rendu ----------
  function maj() {
    if (!racine || !racine.__rb) return;
    const e = E(), ok = connecte(), act = actif();
    const couleur = !ok ? 'var(--rouge,#FF453B)' : (act ? 'var(--vert,#30D159)' : 'var(--orange,#FF9E0A)');
    const orbe = racine.querySelector('.rb-orbe');
    orbe.style.setProperty('--c', couleur);
    orbe.classList.toggle('actif', ok && act);

    const m = (e.marches || {})[symbolePrincipal()];
    const verdict = (m && m.conditions && m.conditions.si_maintenant) || 'RIEN';
    const r = R();
    const sous = estBTC() ? 'Bitcoin · 4 h + 1 jour'
      : `Or · bougies de ${echeance(r.echeance || 'H4')} · ${(r.mode || 'equipe') === 'equipe' ? 'équipe' : 'simple'}`;
    let h = `<div class="rb-etat">${!ok ? 'Injoignable · relance auto' : (act ? 'En service' : 'En pause')}</div>
             <div class="rb-sous">${esc(sous)}</div>`;
    if (ok) {
      const icv = verdict === 'ACHAT' ? 'arrow.up.right.circle.fill' : (verdict === 'VENTE' ? 'arrow.down.right.circle.fill' : 'hand.raised.circle.fill');
      const cv = verdict === 'ACHAT' ? 'vert' : (verdict === 'VENTE' ? 'rouge' : 'doux');
      const tv = verdict === 'ACHAT' ? 'Maintenant, il ACHÈTERAIT' : (verdict === 'VENTE' ? 'Maintenant, il VENDRAIT' : 'Maintenant, il ne ferait rien');
      h += `<div class="rb-verdict">${ic(icv, 'rb-c-' + cv + (verdict !== 'RIEN' ? ' rb-pulse' : ''))}<span>${tv}</span></div>`;
      h += compteARebours((m && m.prochaine_analyse) != null ? m.prochaine_analyse : e.prochaine_analyse);
    }
    racine.querySelector('.rb-coeur-infos').innerHTML = h;

    // sélecteur Analyse / Journal
    const seg = racine.querySelector('.rb-seg');
    seg.dataset.choix = S.partie;
    seg.querySelectorAll('button').forEach(b => { const c = b.dataset.partie === S.partie; b.classList.toggle('choisi', c); b.setAttribute('aria-selected', c); });

    const droite = racine.querySelector('.rb-droite');
    droite.innerHTML = `<div class="rb-partie${S.entree ? ' rb-glisse-' + S.sens : ''}">${S.partie === 'marche' ? analyse() : journal()}</div>`;
    lancerAnimations(droite);
    S.entree = false;
  }

  // ----- Analyse -----
  function analyse() {
    const e = E(), ms = marchesActifs();
    if (!S.symbole || !ms.includes(S.symbole)) S.symbole = ms[0] || symbolePrincipal();
    const sym = S.symbole;
    let h = '';
    if (ms.length > 1) {
      h += `<div class="rb-choix-marche${app(0)}">` + ms.map(k =>
        `<button type="button" class="rb-capsule${k === sym ? ' choisi' : ''}" data-marche="${esc(k)}">${esc(nomMarche(k))}</button>`).join('') + '</div>';
    }
    const m = (e.marches || {})[sym];
    const c = m && m.conditions;
    if (!c) return h + attente();
    const achat = liste(c.achat), vente = liste(c.vente);
    const equipe = liste(c.equipe);
    // Sans conditions globales (serveur ancien) : le duel prend celles de la 1re tactique, comme pont_serveur.py.
    const dA = achat.length || vente.length ? achat : liste(equipe[0] && equipe[0].achat);
    const dV = achat.length || vente.length ? vente : liste(equipe[0] && equipe[0].vente);
    h += duel(dA, dV, c.si_maintenant || 'RIEN', `${nomMarche(sym)} · bougies de ${echeance(m.echeance || R().echeance || 'H4')}`, sym);
    if (equipe.length) {
      h += `<div class="rb-titre-section${app(1)}"><span class="rb-ts-ic">${ic('person.3.fill')}</span><span>Les tactiques · ${equipe.length}</span></div>`;
      h += '<div class="rb-tactiques">' + equipe.map((t, i) => carteTactique(t, sym, i)).join('') + '</div>';
    } else {
      h += '<div class="rb-listes">' + listeConditions('Pour un ACHAT', 'arrow.up.right', achat, 'vert', sym + ':a', 1)
        + listeConditions('Pour une VENTE', 'arrow.down.right', vente, 'rouge', sym + ':v', 2) + '</div>';
    }
    if (liste(c.robot).length) h += listeConditions('Et côté robot', 'cpu.fill', c.robot, 'or', sym + ':r', 5);
    h += `<div class="rb-note">${ic('info.circle.fill')}<span>Les conditions bougent avec le prix : le robot ne décide qu'à la fin de la bougie.</span></div>`;
    return h;
  }
  function attente() {
    return `<div class="rb-verre rb-carte rb-attente${app(0)}">${radar()}<p>Les conditions arrivent au prochain passage du robot (moins de 15 secondes).</p></div>`;
  }

  function duel(achat, vente, verdict, titre, sym) {
    const na = achat.filter(x => x && x.ok).length, nv = vente.filter(x => x && x.ok).length;
    let phrase;
    if (verdict === 'ACHAT') phrase = "Toutes les conditions d'achat sont là : il achèterait à la fin de la bougie.";
    else if (verdict === 'VENTE') phrase = 'Toutes les conditions de vente sont là : il vendrait à la fin de la bougie.';
    else if (na === 0 && nv === 0) phrase = 'Aucune condition réunie : le marché ne donne pas de signal.';
    else phrase = na >= nv ? `Plus proche d'un achat, mais il manque ${achat.length - na} condition(s).` : `Plus proche d'une vente, mais il manque ${vente.length - nv} condition(s).`;
    const anneau = (t, n, tot, coul, cls, gagne) => `
      <div class="rb-anneau${gagne ? ' gagne' : ''}" style="--c:${coul}">
        <div class="rb-anneau-arc">${arc(tot > 0 ? n / tot : 0, coul, 9, 104, 'duel:' + sym + ':' + t)}
          <div class="rb-anneau-centre"><b>${n}/${tot}</b><small>réunies</small></div></div>
        <span class="rb-anneau-titre rb-c-${cls}">${t}</span>
      </div>`;
    return `<section class="rb-verre rb-r28 rb-duel${app(0)}">
      <div class="rb-duel-titre">${esc(titre)}</div>
      <div class="rb-duel-ligne">
        ${anneau('ACHAT', na, achat.length, '#30D159', 'vert', verdict === 'ACHAT')}
        <div class="rb-vs"><b>VS</b><i></i></div>
        ${anneau('VENTE', nv, vente.length, '#FF453B', 'rouge', verdict === 'VENTE')}
      </div>
      <p class="rb-duel-phrase">${phrase}</p>
    </section>`;
  }

  function ligneCondition(c, couleur, rang, pop) {
    const ok = !!(c && c.ok);
    return `<div class="rb-cond${ok ? ' ok' : ''}">
      <span class="rb-cond-ic${pop ? ' rb-pop' : ''}" style="--rang:${Math.min(rang, 10)}">${ic(ok ? 'checkmark.circle.fill' : 'xmark.circle', ok ? 'rb-c-' + couleur : '')}</span>
      <div><div class="rb-cond-t">${esc(c && c.texte)}</div>${c && c.detail ? `<div class="rb-cond-d">${esc(c.detail)}</div>` : ''}</div>
    </div>`;
  }
  function conditions(conds, couleur, cle) {
    const pop = !S.animes.has(cle);
    S.animes.add(cle);
    return conds.map((c, i) => ligneCondition(c, couleur, i, pop)).join('');
  }

  function listeConditions(titre, icone, conds, couleur, cle, rang) {
    conds = liste(conds);
    const n = conds.filter(x => x && x.ok).length;
    const hex = { vert: '#30D159', rouge: '#FF453B', or: '#FFC74A' }[couleur];
    return `<section class="rb-verre rb-carte rb-liste${app(rang)}">
      <div class="rb-liste-tete"><span class="rb-rond rb-fond-${couleur}">${ic(icone)}</span><b>${esc(titre)}</b><span class="rb-liste-n rb-c-${couleur}">${n}/${conds.length}</span></div>
      ${barre(conds.length ? n / conds.length : 0, hex, 'liste:' + cle)}
      ${conditions(conds, couleur, 'liste:' + cle)}
    </section>`;
  }

  function carteTactique(t, sym, i) {
    const achat = liste(t.achat), vente = liste(t.vente);
    const na = achat.filter(x => x && x.ok).length, nv = vente.filter(x => x && x.ok).length;
    const sm = t.si_maintenant || 'RIEN', pos = aPosition(t);
    const statut = pos ? ['EN POSITION', 'vert'] : (sm === 'ACHAT' ? ['achèterait maintenant', 'vert'] : (sm === 'VENTE' ? ['vendrait maintenant', 'rouge'] : ['attend son signal', 'doux']));
    const icone = pos ? 'bolt.fill' : (sm === 'ACHAT' ? 'arrow.up.right' : (sm === 'VENTE' ? 'arrow.down.right' : 'hourglass'));
    const ouverte = S.ouverts.has(t.id);
    const rend = t.test && num(t.test.rend);
    let h = `<article class="rb-verre rb-r26 rb-tactique${pos ? ' en-position' : ''}${ouverte ? ' ouverte' : ''}${app(1 + i)}" data-id="${esc(t.id)}">
      <button type="button" class="rb-tac-tete" data-basculer="${esc(t.id)}" aria-expanded="${ouverte}">
        <span class="rb-tac-ic rb-st-${statut[1]}${pos ? ' rb-pulse' : ''}">${ic(icone)}</span>
        <span class="rb-tac-noms"><b>${esc(t.nom || t.id)}</b><small class="rb-c-${statut[1]}">${statut[0]}</small></span>
        ${rend != null ? `<span class="rb-tac-test">test ${pct(rend, 0, true)}</span>` : ''}
        <span class="rb-chevron">${ic('chevron.down')}</span>
      </button>
      <div class="rb-tac-barres">
        <div class="rb-tac-barre"><span>Achat</span>${barre(achat.length ? na / achat.length : 0, '#30D159', 'tac:' + sym + ':' + t.id + ':a')}<b>${na}/${achat.length}</b></div>
        <div class="rb-tac-barre"><span>Vente</span>${barre(vente.length ? nv / vente.length : 0, '#FF453B', 'tac:' + sym + ':' + t.id + ':v')}<b>${nv}/${vente.length}</b></div>
      </div>`;
    if (ouverte) {
      const cote = (vente.length ? nv / vente.length : 0) > (achat.length ? na / achat.length : 0);
      const conds = cote ? vente : achat, coul = cote ? 'rouge' : 'vert';
      h += `<div class="rb-tac-detail">
        ${t.description ? `<p class="rb-tac-desc">${esc(t.description)}</p>` : ''}
        <div class="rb-tac-proche rb-c-${coul}">${cote ? 'Le plus proche : une VENTE' : 'Le plus proche : un ACHAT'}</div>
        ${conditions(conds, coul, 'tac:' + sym + ':' + t.id + (cote ? ':v' : ':a'))}
      </div>`;
    }
    h += boutonLancer(t);
    return h + '</article>';
  }

  function boutonLancer(t) {
    const sens = liste(t.lancer);
    if (!sens.length) return '';
    const st = S.lancers[t.id] || {};
    let h = '<div class="rb-lancer">';
    if (!aPosition(t)) {
      h += `<button type="button" class="rb-bouton-or" data-lancer="${esc(t.id)}"${st.envoi ? ' disabled' : ''}>
        ${st.envoi ? '<span class="rb-spinner"></span>' : ic('bolt.fill')}<span>${st.envoi ? 'Envoi au robot…' : 'Lancer un trade maintenant'}</span></button>`;
    }
    if (st.reponse) {
      h += `<button type="button" class="rb-reponse ${st.reussi ? 'rb-c-vert' : 'rb-c-orange'}" data-effacer="${esc(t.id)}">
        ${ic(st.reussi ? 'checkmark.circle.fill' : 'exclamationmark.triangle.fill')}<span>${esc(st.reponse)}</span></button>`;
    }
    return h + '</div>';
  }

  // ----- Journal -----
  function journal() {
    const tout = liste(E().journal).filter(j => j && j.t != null).slice().sort((a, b) => b.t - a.t);
    const noms = Array.from(new Set(tout.map(j => j.nom || j.symbole || '?'))).sort();
    if (S.filtre !== 'Tous' && !noms.includes(S.filtre)) S.filtre = 'Tous';
    const vue = (S.filtre === 'Tous' ? tout : tout.filter(j => (j.nom || j.symbole || '?') === S.filtre)).slice(0, 60);
    let h = '';
    if (noms.length > 1) {
      h += `<div class="rb-choix-marche rb-filtres${app(0)}">` + ['Tous'].concat(noms).map(n =>
        `<button type="button" class="rb-capsule petit${n === S.filtre ? ' choisi' : ''}" data-filtre="${esc(n)}">${esc(n)}</button>`).join('') + '</div>';
    }
    if (!vue.length) {
      return h + `<div class="rb-verre rb-carte rb-attente${app(0)}">${radar()}<p>Le journal se remplit à chaque fin de bougie : ce que le robot a décidé et pourquoi.</p></div>`;
    }
    h += '<div class="rb-frise">' + vue.map((j, i) => etape(j, i === vue.length - 1, i)).join('') + '</div>';
    return h;
  }
  function etape(j, derniere, i) {
    const st = ({ achat: ['arrow.up', 'vert'], vente: ['arrow.down', 'rouge'], 'ignoré': ['hand.raised.fill', 'orange'],
      securise: ['lock.fill', 'vert'], erreur: ['exclamationmark.triangle.fill', 'rouge'] })[j.decision || ''] || ['minus', 'or'];
    const titre = j.titre || motsMaj(j.decision || 'Analyse');
    const morceaux = [j.nom || j.symbole, echeanceCourte(j.echeance), motsMaj(fJourCourt.format(new Date(j.t * 1000)).replace(',', '')),
      num(j.prix) != null ? 'prix ' + prix(j.prix) : null].filter(Boolean);
    return `<div class="rb-etape${S.entree ? ' rb-app" style="--rang:' + Math.min(i, 8) : ''}">
      <div class="rb-etape-axe"><span class="rb-etape-rond rb-st-${st[1]}">${ic(st[0])}</span>${derniere ? '' : '<i></i>'}</div>
      <div class="rb-verre rb-r20 rb-etape-carte">
        <div class="rb-etape-l1"><b>${esc(titre)}</b><time>${hhmm(j.t)}</time></div>
        <div class="rb-etape-l2">${esc(morceaux.join(' · '))}</div>
        ${j.raison ? `<p class="rb-etape-raison">${esc(j.raison)}</p>` : ''}
        ${liste(j.manque).length ? '<div class="rb-manque">' + j.manque.map(m => `<span>${ic('xmark')}${esc(m)}</span>`).join('') + '</div>' : ''}
      </div>
    </div>`;
  }

  // ---------- actions ----------
  function clic(ev) {
    const b = ev.target.closest('button');
    if (!b || !racine.contains(b)) return;
    if (b.dataset.partie) {
      if (b.dataset.partie !== S.partie) { S.sens = b.dataset.partie === 'marche' ? 'g' : 'd'; S.partie = b.dataset.partie; S.entree = true; maj(); }
    } else if (b.dataset.marche) {
      if (b.dataset.marche !== S.symbole) { S.symbole = b.dataset.marche; S.entree = true; maj(); }
    } else if (b.dataset.filtre) {
      S.filtre = b.dataset.filtre; maj();
    } else if (b.dataset.basculer) {
      const id = b.dataset.basculer;
      if (S.ouverts.has(id)) {
        S.ouverts.delete(id);
        Array.from(S.animes).forEach(k => { if (k.indexOf(':' + id + ':') > 0) S.animes.delete(k); });
      } else S.ouverts.add(id);
      maj();
    } else if (b.dataset.lancer) {
      demanderLancer(b.dataset.lancer);
    } else if (b.dataset.effacer) {
      const st = S.lancers[b.dataset.effacer]; if (st) st.reponse = null; maj();
    }
  }

  function membre(id) {
    const m = ((E().marches || {})[S.symbole] || {}).conditions || {};
    return liste(m.equipe).find(t => t.id === id);
  }

  function demanderLancer(id) {
    const t = membre(id); if (!t) return;
    const sens = liste(t.lancer);
    const sm = t.si_maintenant || 'RIEN';
    const etat = sm === 'ACHAT' ? 'En ce moment cette tactique achèterait.' : (sm === 'VENTE' ? 'En ce moment cette tactique vendrait.'
      : "En ce moment ses conditions ne sont pas toutes réunies : c'est toi qui décides.");
    const reel = estReel();
    const titre = (reel ? '⚠️ COMPTE RÉEL · ' : '') + `Lancer « ${t.nom || id} » maintenant ?`;
    const message = etat + ` Le trade part tout de suite au prix du marché, avec le stop, l'objectif et la taille de cette tactique, sur ton compte ${reel ? 'RÉEL' : 'démo'}.`;
    const sym = S.symbole;
    const choix = [];
    if (sens.includes('ACHAT')) choix.push({ texte: 'Acheter maintenant', valeur: 'ACHAT', classe: 'vert' });
    if (sens.includes('VENTE')) choix.push({ texte: 'Vendre maintenant', valeur: 'VENTE', classe: 'rouge' });
    dialogue(titre, message, choix, reel).then(v => { if (v) envoyer(t.id, sym, v); });
  }

  // Boîte de choix au style de l'app (BG.confirmer n'a qu'un seul bouton : ici il en faut 2 + Annuler).
  function dialogue(titre, message, choix, reel) {
    return new Promise(res => {
      const voile = document.createElement('div');
      voile.className = 'rb-dialogue-voile';
      voile.innerHTML = `<div class="rb-dialogue rb-verre rb-r26${reel ? ' reel' : ''}" role="alertdialog" aria-modal="true" aria-labelledby="rb-dlg-t">
        <h3 id="rb-dlg-t">${esc(titre)}</h3><p>${esc(message)}</p>
        <div class="rb-dialogue-boutons">
          ${choix.map(c => `<button type="button" class="rb-bouton-verre ${c.classe}" data-v="${c.valeur}">${esc(c.texte)}</button>`).join('')}
          <button type="button" class="rb-bouton-verre annuler" data-v="">Annuler</button>
        </div></div>`;
      const fin = v => { document.removeEventListener('keydown', touche, true); voile.classList.remove('rb-dialogue-voile'); voile.classList.add('rb-dialogue-voile', 'sortie'); voile.querySelectorAll('button').forEach(b => { b.disabled = true; }); setTimeout(() => voile.remove(), 180); res(v || null); };
      const touche = e => { if (e.key === 'Escape') { e.stopPropagation(); fin(null); } };
      voile.addEventListener('click', e => {
        if (e.target === voile) return fin(null);
        const b = e.target.closest('button[data-v]'); if (b) fin(b.dataset.v);
      });
      document.addEventListener('keydown', touche, true);
      document.body.appendChild(voile);
      const premier = voile.querySelector('button'); if (premier) premier.focus();
    });
  }

  async function envoyer(id, symbole, sens) {
    const st = S.lancers[id] || (S.lancers[id] = {});
    if (st.envoi) return;
    st.envoi = true; st.reponse = null; maj();
    const DEFAUT = 'Pas de réponse du serveur. Regarde tes positions avant de recommencer.';
    let fait = false, texte = DEFAUT;
    try {
      const r = await Promise.race([
        BG.commande({ action: 'lancer', tactique: id, symbole: symbole, sens: sens }),
        new Promise(ok => setTimeout(() => ok(null), 32000))
      ]);
      if (r && typeof r === 'object') {
        fait = r.fait === true;                     // « ok » = envoyé ; seul « fait » veut dire exécuté
        texte = r.message || (fait ? 'Trade lancé.' : DEFAUT);
      }
    } catch (e) { fait = false; texte = DEFAUT; }
    st.envoi = false; st.reussi = fait; st.reponse = texte;
    maj();
  }

  // ---------- enregistrement ----------
  // Le socle appelle rendre(el, {entree}) à l'affichage puis après chaque chargement ; l'écouteur « etat »
  // couvre un socle qui ne le ferait pas. Un même état n'est jamais rendu deux fois, un espace caché attend son retour.
  let dernierEtat;
  function rendu() { dernierEtat = BG.etat; maj(); }
  BG.enregistrerEspace('robot', {
    titre: 'Robot',
    sousTitre: "Ce qu'il voit, ce qu'il ferait, ce qu'il a fait.",
    icone: 'cpu.fill',
    rendre(el, info) {
      if (racine !== el || !el.__rb) { racine = el; construire(el); S.entree = true; }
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
    BG.on('espace', id => { if (id === 'robot') S.entree = true; });
  }
})();
