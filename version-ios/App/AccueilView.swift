import SwiftUI

/// Espace « Accueil » : ton compte en un coup d'œil (valeur qui roule, courbe qui se dessine, journée,
/// positions en cours avec leur rail stop → objectif, annonces, derniers trades).
struct AccueilView: View {
    @EnvironmentObject var moteur: Moteur
    @EnvironmentObject var maj: MiseAJour
    @EnvironmentObject var nav: Navigation
    @State private var aFermer: PositionM?
    @State private var aCouper: PositionM?

    var body: some View {
        EcranEspace(titre: salut, sousTitre: sousTitre) {
            if maj.dispo { BandeauMaj(date: maj.date) { maj.lancer() }.apparition(1) }
            CarteArrivee()   // 21/11 : tant que le compte MT5 n'est pas branché (disparaît ensuite)
            if let e = moteur.etat {
                heros(e).apparition(1)
                journee(e).apparition(2)
                blocages(e)
                positions(e)
                annonces(e)
                derniers(e)
                Text("Le passé ne garantit pas l'avenir. Le trading comporte des risques de perte.")
                    .font(.caption2).foregroundStyle(Theme.tresDoux).padding(.top, 4)
            } else if let err = moteur.erreur {
                Label(err, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.orange).carte()
            } else {
                Chargement()
            }
        }
        .confirmationDialog("Fermer cette position maintenant ?", isPresented: Binding(get: { aFermer != nil }, set: { if !$0 { aFermer = nil } }),
                            titleVisibility: .visible) {
            Button("Fermer la position", role: .destructive) {
                if let p = aFermer { Task { await moteur.commande("fermer", ticket: p.ticket) } }
            }
        } message: { Text("Elle sera fermée au prix du marché sur ton compte \(moteur.motCompte).") }
        .confirmationDialog("Encaisser la moitié ?", isPresented: Binding(get: { aCouper != nil }, set: { if !$0 { aCouper = nil } }),
                            titleVisibility: .visible) {
            Button("Encaisser la moitié") {
                if let p = aCouper { Task { await moteur.commande("moitie", ticket: p.ticket) } }
            }
        } message: { Text("La moitié du lot est fermée au prix du marché. Si le trade est en gain, le stop remonte au prix d'entrée : le reste ne peut plus finir en perte.") }
    }

    private var salut: String {
        let h = Calendar.current.component(.hour, from: Date())
        return h < 6 ? "Bonne nuit" : (h < 18 ? "Bonjour" : "Bonsoir")
    }
    private var sousTitre: String {
        guard let e = moteur.etat else { return "Connexion au robot…" }
        let n = e.positions?.count ?? 0
        if e.connecte != true { return "Le robot est injoignable, il se relance tout seul." }
        if n == 0 { return moteur.reglages.actif ? "Le robot surveille le marché pour toi." : "Le robot est en pause." }
        return n == 1 ? "1 position en cours." : "\(n) positions en cours."
    }

    // MARK: héros : valeur du compte

    private func heros(_ e: Etat) -> some View {
        let eq = e.equity ?? 0
        let depart = e.depart ?? eq
        let total = eq - depart
        let points = (e.courbe ?? []).compactMap { $0.last }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Etiquette("Valeur du compte")
                Spacer()
                if let s = e.spot {
                    HStack(spacing: 5) {
                        Text(moteur.estBTC ? "₿" : "Au").font(.system(size: 11, weight: .black)).foregroundStyle(Theme.encre)
                            .frame(width: 20, height: 20).background(Theme.degradeOr, in: Circle())
                        Text(Format.prix(s) + " $").font(.caption.weight(.bold)).monospacedDigit().foregroundStyle(Theme.or)
                            .contentTransition(.numericText(value: s))
                            .animation(.spring, value: s)
                    }
                }
            }
            Montant(valeur: eq, devise: e.devise, decimales: 2, taille: 42)
                .brillance()
            HStack(spacing: 8) {
                Image(systemName: total >= 0 ? "arrow.up.right" : "arrow.down.right").font(.caption.weight(.heavy))
                Text(Format.argent(total, e.devise, signe: true, decimales: 2))
                    .contentTransition(.numericText(value: total))
                if depart > 0 { Text("· " + Format.pct(total / depart * 100, decimales: 2, signe: true)) }
                Text("depuis le début").foregroundStyle(Theme.doux)
            }
            .font(.footnote.weight(.bold)).monospacedDigit()
            .foregroundStyle(couleurPnl(total))
            if points.count > 2 {
                CourbeVivante(points: points)
                    .frame(height: 120)
                    .padding(.top, 4)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .verre(30)
    }

    // MARK: la journée

    /// Une seule logique partout : « Aujourd'hui » = trades FERMÉS depuis minuit (heure de Paris), exactement comme
    /// le Bilan et le Calendrier ; « en cours » = gain/perte des positions encore ouvertes (pas encore encaissé).
    /// L'anneau montre la part de la limite de perte du jour déjà utilisée (règle du robot).
    private func journee(_ e: Etat) -> some View {
        let fermes = e.stats?.aujourdhui ?? 0
        let enCours = (e.positions ?? []).reduce(0) { $0 + $1.profit }
        let eq = e.equity ?? 0
        let debut = e.statut?.equity_debut_jour ?? eq
        let limite = max(debut * moteur.reglages.perte_max_jour_pct / 100, 1)
        let perteJour = max(debut - eq, 0)
        return HStack(spacing: 14) {
            ZStack {
                Arc(valeur: min(perteJour / limite, 1), couleur: perteJour > 0 ? Theme.rouge : Theme.vert, epaisseur: 9)
                VStack(spacing: 2) {
                    Text("Aujourd'hui").font(.caption2.weight(.bold)).foregroundStyle(Theme.doux)
                    Text(Format.argent(fermes, e.devise, signe: true, decimales: 0))
                        .font(.system(size: 19, weight: .heavy, design: .rounded)).monospacedDigit()
                        .foregroundStyle(couleurPnl(fermes)).minimumScaleFactor(0.6).lineLimit(1)
                        .contentTransition(.numericText(value: fermes))
                    if !(e.positions ?? []).isEmpty {
                        Text("en cours " + Format.argent(enCours, e.devise, signe: true, decimales: 0))
                            .font(.caption2.weight(.bold)).monospacedDigit()
                            .foregroundStyle(couleurPnl(enCours).opacity(0.85)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .padding(.horizontal, 12)
            }
            .frame(width: 124, height: 124)
            VStack(spacing: 12) {
                tuile("Analyse", icone: "timer") { CompteARebours(cible: e.prochaine_analyse, compact: true).lineLimit(1).fixedSize() }
                tuile("Réussite", icone: "target") {
                    Text(e.stats.flatMap { $0.nb > 0 ? $0.taux : nil }.map { Format.pct($0, decimales: 0) } ?? "—")
                        .font(.caption.weight(.bold)).foregroundStyle(Theme.or)
                }
                tuile("Limite/jour", icone: "shield.lefthalf.filled") {
                    Text("reste " + Format.argent(limite - perteJour, e.devise, decimales: 0))
                        .font(.caption.weight(.bold)).monospacedDigit().foregroundStyle(perteJour > 0 ? Theme.orange : Theme.doux)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .verre(28)
        .accessibilityElement(children: .combine)
    }

    private func tuile<V: View>(_ titre: String, icone: String, @ViewBuilder valeur: () -> V) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icone).font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.or)
                .frame(width: 24, height: 24).background(Theme.or.opacity(0.13), in: Circle())
            Text(titre).font(.caption.weight(.semibold)).foregroundStyle(Theme.doux).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            valeur()
        }
    }

    // MARK: blocages

    @ViewBuilder private func blocages(_ e: Etat) -> some View {
        let liste = textesBlocage(e)
        if !liste.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(liste.enumerated()), id: \.offset) { i, t in
                    HStack(spacing: 10) {
                        Image(systemName: "pause.circle.fill").font(.title3).foregroundStyle(Theme.orange)
                            .symbolEffect(.pulse)
                        Text(t).font(.footnote.weight(.semibold)).foregroundStyle(.white)
                        Spacer(minLength: 0)
                    }
                    .apparition(3 + i)
                }
            }
            .padding(14)
            .background(Theme.orange.opacity(0.13), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.orange.opacity(0.45), lineWidth: 1))
        }
    }

    private func textesBlocage(_ e: Etat) -> [String] {
        var b: [String] = []
        if !moteur.reglages.actif { b.append("Robot en pause : aucune nouvelle position.") }
        if e.statut?.bloque_jour == true { b.append("Perte max du jour atteinte : reprise demain.") }
        if e.statut?.hors_horaires == true { b.append("En dehors de tes horaires de trading.") }
        let annonces = Set((e.marches ?? [:]).values.compactMap { $0.blocage }.filter { $0.hasPrefix("annonce") })
        b += annonces.sorted().map { "Pause : \($0)" }
        return b
    }

    // MARK: positions

    @ViewBuilder private func positions(_ e: Etat) -> some View {
        let ps = e.positions ?? []
        TitreSection(titre: ps.isEmpty ? "Positions" : "Positions · \(ps.count)", icone: "bolt.fill").apparition(3)
        if ps.isEmpty {
            HStack(spacing: 16) {
                Radar().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Aucune position").font(.headline).foregroundStyle(.white)
                    Text(moteur.reglages.actif ? "Le robot scanne le marché et attend un signal confirmé." : "Le robot est en pause.")
                        .font(.footnote).foregroundStyle(Theme.doux)
                }
                Spacer(minLength: 0)
            }
            .carte(16)
            .apparition(4)
        } else {
            ForEach(Array(ps.enumerated()), id: \.element.id) { i, p in
                CartePosition(p: p, devise: e.devise, encaisser: { aCouper = p }, fermer: { aFermer = p })
                    .apparition(4 + i)
                    .transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
            }
        }
    }

    // MARK: annonces

    @ViewBuilder private func annonces(_ e: Etat) -> some View {
        let maintenant = Int(Date().timeIntervalSince1970)
        let liste = Array((e.annonces ?? []).filter { $0.t > maintenant - 3600 }.prefix(8))
        if !liste.isEmpty {
            TitreSection(titre: "Annonces à venir", icone: "megaphone.fill").apparition(6)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(liste) { a in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(Format.drapeau(a.pays)).font(.title2)
                                Spacer()
                                Text(Format.heure(a.t, "HH:mm")).font(.subheadline.weight(.heavy)).monospacedDigit().foregroundStyle(Theme.or)
                            }
                            Text(a.titre).font(.footnote.weight(.semibold)).foregroundStyle(.white).lineLimit(3)
                            Spacer(minLength: 0)
                            Text(Format.heure(a.t, "EEEE d MMM").capitalized).font(.caption2.weight(.semibold)).foregroundStyle(Theme.doux)
                        }
                        .padding(14)
                        .frame(width: 170, height: 140, alignment: .topLeading)
                        .verre(22)
                        .scrollTransition(.interactive, axis: .horizontal) { v, ph in
                            v.scaleEffect(ph.isIdentity ? 1 : 0.88).opacity(ph.isIdentity ? 1 : 0.6)
                                .rotation3DEffect(.degrees(ph.value * -14), axis: (x: 0, y: 1, z: 0))
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .apparition(7)
            if moteur.reglages.pause_annonces {
                Text("Le robot fait une pause de ±\(moteur.reglages.annonces_minutes) min autour de ces annonces.")
                    .font(.caption).foregroundStyle(Theme.doux)
            }
        }
    }

    // MARK: derniers trades

    @ViewBuilder private func derniers(_ e: Etat) -> some View {
        let ts = Array((e.trades ?? []).sorted { $0.t > $1.t }.prefix(4))
        if !ts.isEmpty {
            TitreSection(titre: "Derniers trades", icone: "clock.arrow.circlepath", action: ("Tout voir", { nav.aller(.bilan) })).apparition(8)
            VStack(spacing: 0) {
                ForEach(Array(ts.enumerated()), id: \.element.id) { i, t in
                    LigneTrade(t: t, devise: e.devise)
                    if i < ts.count - 1 { Divider().overlay(Theme.or.opacity(0.15)) }
                }
            }
            .carte(14)
            .apparition(9)
        }
    }
}

// MARK: - Carte d'une position

struct CartePosition: View {
    let p: PositionM
    let devise: String?
    let encaisser: () -> Void
    let fermer: () -> Void
    @State private var details = false

    var body: some View {
        let achat = p.sens == 1
        VStack(alignment: .leading, spacing: 14) {
            Button { withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { details.toggle() } } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: achat ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 18, weight: .heavy)).foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background((achat ? Theme.vert : Theme.rouge).gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: (achat ? Theme.vert : Theme.rouge).opacity(0.6), radius: 8)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(achat ? "ACHAT" : "VENTE") · \(p.nom)").font(.headline).foregroundStyle(.white).lineLimit(1)
                        Text([String(format: "%.2f lot", p.taille), p.tactique, p.manuel == true ? "à la main" : nil].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption.weight(.semibold)).foregroundStyle(Theme.doux).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 2) {
                        Montant(valeur: p.profit, devise: devise, signe: true, decimales: 2, taille: 20, couleur: couleurPnl(p.profit))
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.tresDoux)
                            .rotationEffect(.degrees(details ? 180 : 0))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            RailPosition(p: p)

            if details {
                HStack(spacing: 10) {
                    bulle("Si stop", p.au_stop, Theme.rouge)
                    bulle("Si objectif", p.a_objectif, Theme.vert)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ouverte").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.doux)
                        Text(Format.heure(p.ouvert, "dd/MM HH:mm")).font(.caption.weight(.bold)).monospacedDigit().foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            HStack(spacing: 10) {
                Button(action: encaisser) { Label("Encaisser ½", systemImage: "scissors") }.buttonStyle(BoutonOr())
                Button(action: fermer) { Label("Fermer", systemImage: "xmark") }.buttonStyle(BoutonOr(danger: true))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .verre(26)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Position \(p.nom), \(achat ? "achat" : "vente"), \(p.profit >= 0 ? "gain" : "perte") de \(Format.argent(abs(p.profit), devise, decimales: 2))")
        .overlay(alignment: .leading) {
            // liseré de couleur qui pulse selon gain/perte
            RoundedRectangle(cornerRadius: 2).fill(couleurPnl(p.profit)).frame(width: 3).padding(.vertical, 22)
                .shadow(color: couleurPnl(p.profit), radius: 6)
        }
    }

    private func bulle(_ titre: String, _ v: Double?, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titre).font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.doux)
            Text(v.map { Format.argent($0, devise, signe: true, decimales: 0) } ?? "—").font(.caption.weight(.heavy)).monospacedDigit().foregroundStyle(c)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Ligne de trade (accueil + bilan)

struct LigneTrade: View {
    let t: Trade
    let devise: String?
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: t.pnl >= 0 ? "checkmark" : "xmark")
                .font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(couleurPnl(t.pnl).gradient, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text("\(t.sens) · \(t.nom ?? "Or")")
                    .font(.subheadline.weight(.bold)).foregroundStyle(.white).lineLimit(1)
                Text([t.lot.map { String(format: "%.2f lot", $0) }, t.tactique.map { $0 + (t.manuel == true ? " · à la main" : "") }, t.raison].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(Theme.doux).lineLimit(1)
                Text("\(Format.prix(t.entree)) → \(Format.prix(t.sortie)) · \(Format.heure(t.t))")
                    .font(.caption2).monospacedDigit().foregroundStyle(Theme.tresDoux)
            }
            Spacer(minLength: 4)
            Text(Format.argent(t.pnl, devise, signe: true, decimales: 2))
                .font(.subheadline.weight(.heavy)).monospacedDigit().foregroundStyle(couleurPnl(t.pnl))
        }
        .padding(.vertical, 8)
    }
}

// MARK: - Petits éléments animés

/// Radar qui balaie : « le robot cherche ».
struct Radar: View {
    @Environment(\.accessibilityReduceMotion) private var calme
    var body: some View { contenu.accessibilityHidden(true) }
    private var contenu: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: calme)) { ctx in
            let t = calme ? 0 : ctx.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(1..<4) { i in Circle().stroke(Theme.or.opacity(0.18), lineWidth: 1).scaleEffect(CGFloat(i) / 3) }
                Circle().fill(AngularGradient(colors: [Theme.or.opacity(0.55), Theme.or.opacity(0)], center: .center, startAngle: .degrees(0), endAngle: .degrees(90)))
                    .rotationEffect(.radians(t * 2.2))
                Circle().fill(Theme.or).frame(width: 6, height: 6).shadow(color: Theme.or, radius: 4)
                Circle().fill(Theme.vert).frame(width: 5, height: 5)
                    .offset(x: 18, y: -10).opacity(0.5 + 0.5 * sin(t * 3))
            }
        }
    }
}

/// Écran de chargement : pièce d'or qui tourne.
struct Chargement: View {
    @State private var tourne = false
    var body: some View {
        VStack(spacing: 14) {
            Text("Au").font(.system(size: 26, weight: .black, design: .rounded)).foregroundStyle(Theme.encre)
                .frame(width: 70, height: 70).background(Theme.degradeOr, in: Circle())
                .shadow(color: Theme.or.opacity(0.8), radius: 18)
                .rotation3DEffect(.degrees(tourne ? 360 : 0), axis: (x: 0, y: 1, z: 0))
            Text("Connexion au robot…").font(.footnote.weight(.semibold)).foregroundStyle(Theme.doux)
        }
        .frame(maxWidth: .infinity).padding(.top, 60)
        .onAppear { withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) { tourne = true } }
    }
}
