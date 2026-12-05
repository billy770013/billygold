import SwiftUI

// MARK: - Espace Marché

/// Pouls des marchés surveillés (prix + ce que ferait le robot) puis le graphique interactif.
struct MarcheEspace: View {
    @EnvironmentObject var moteur: Moteur
    var body: some View {
        EcranEspace(titre: "Marché", sousTitre: "Les prix en direct et le graphique.") {
            if let e = moteur.etat { pouls(e).apparition(1) }
            GraphiqueView().apparition(2)
        }
    }

    @ViewBuilder private func pouls(_ e: Etat) -> some View {
        let liste = Format.ordreMarches.compactMap { k in e.marches?[k].flatMap { $0.actif ? (k, $0) : nil } }
        if !liste.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(liste, id: \.0) { k, m in
                        let verdict = m.conditions?.si_maintenant ?? "RIEN"
                        let c: Color = verdict == "ACHAT" ? Theme.vert : (verdict == "VENTE" ? Theme.rouge : Theme.doux)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(m.nom).font(.subheadline.weight(.heavy)).foregroundStyle(.white).lineLimit(1)
                                Spacer()
                                Pastille(couleur: m.blocage == nil ? Theme.vert : Theme.orange, pulse: m.blocage == nil)
                            }
                            Text(m.prix.map { Format.prix($0) } ?? "—")
                                .font(.system(size: 22, weight: .heavy, design: .rounded)).monospacedDigit().foregroundStyle(Theme.or)
                                .contentTransition(.numericText(value: m.prix ?? 0))
                                .animation(.spring, value: m.prix)
                            HStack(spacing: 5) {
                                Image(systemName: verdict == "ACHAT" ? "arrow.up.right" : (verdict == "VENTE" ? "arrow.down.right" : "minus"))
                                Text(verdict == "ACHAT" ? "achèterait" : (verdict == "VENTE" ? "vendrait" : "attend"))
                            }
                            .font(.caption.weight(.bold)).foregroundStyle(c)
                            .padding(.horizontal, 8).padding(.vertical, 4).background(c.opacity(0.14), in: Capsule())
                        }
                        .padding(14)
                        .frame(width: 160, alignment: .leading)
                        .verre(22)
                        .scrollTransition(.interactive, axis: .horizontal) { v, ph in
                            v.scaleEffect(ph.isIdentity ? 1 : 0.9).opacity(ph.isIdentity ? 1 : 0.6)
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }
}

// MARK: - Espace Robot

/// Le cerveau du robot : orbe vivant, verdict, compte à rebours, puis Analyse (tactiques + conditions) ou Journal.
struct RobotEspace: View {
    @EnvironmentObject var moteur: Moteur
    @State private var partie = "marche"
    @Namespace private var ns

    var body: some View {
        EcranEspace(titre: "Robot", sousTitre: "Ce qu'il voit, ce qu'il ferait, ce qu'il a fait.") {
            coeur.apparition(1)
            selecteur.apparition(2)
            Group {
                if partie == "marche" { AnalyseRobot() } else { JournalRobot() }
            }
            .id(partie)
            .transition(.asymmetric(insertion: .move(edge: partie == "marche" ? .leading : .trailing).combined(with: .opacity), removal: .opacity))
            .apparition(3)
        }
    }

    private var coeur: some View {
        let e = moteur.etat
        let ok = e?.connecte == true
        let c: Color = !ok ? Theme.rouge : (moteur.reglages.actif ? Theme.vert : Theme.orange)
        let m = e?.marches?[moteur.symbolePrincipal]
        let verdict = m?.conditions?.si_maintenant ?? "RIEN"
        return VStack(spacing: 6) {
            OrbeRobot(couleur: c, actif: ok && moteur.reglages.actif, taille: 120)
            Text(!ok ? "Injoignable · relance auto" : (moteur.reglages.actif ? "En service" : "En pause"))
                .font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundStyle(.white)
            Text(moteur.estBTC ? "Bitcoin · 4 h + 1 jour" : "Or · bougies de \(Format.echeance(moteur.reglages.echeance)) · \(moteur.reglages.mode == "equipe" ? "équipe" : "simple")")
                .font(.footnote.weight(.semibold)).foregroundStyle(Theme.or)
            if ok {
                HStack(spacing: 8) {
                    Image(systemName: verdict == "ACHAT" ? "arrow.up.right.circle.fill" : (verdict == "VENTE" ? "arrow.down.right.circle.fill" : "hand.raised.circle.fill"))
                        .font(.title3)
                        .foregroundStyle(verdict == "ACHAT" ? Theme.vert : (verdict == "VENTE" ? Theme.rouge : Theme.doux))
                        .symbolEffect(.pulse, isActive: verdict != "RIEN")
                    Text(verdict == "ACHAT" ? "Maintenant, il ACHÈTERAIT" : (verdict == "VENTE" ? "Maintenant, il VENDRAIT" : "Maintenant, il ne ferait rien"))
                        .font(.subheadline.weight(.bold)).foregroundStyle(.white)
                }
                .padding(.top, 6)
                CompteARebours(cible: m?.prochaine_analyse ?? e?.prochaine_analyse).padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18).padding(.horizontal, 16)
        .verre(30)
    }

    private var selecteur: some View {
        HStack(spacing: 4) {
            ForEach([("marche", "Analyse", "scope"), ("journal", "Journal", "text.book.closed.fill")], id: \.0) { id, titre, icone in
                let choisi = partie == id
                Button {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { partie = id }
                } label: {
                    Label(titre, systemImage: icone)
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(choisi ? Theme.encre : Theme.doux)
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background {
                            if choisi {
                                Capsule().fill(Theme.degradeOr).shadow(color: Theme.or.opacity(0.5), radius: 8)
                                    .matchedGeometryEffect(id: "seg", in: ns)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(.black.opacity(0.3), in: Capsule())
        .overlay(Capsule().stroke(Theme.or.opacity(0.25), lineWidth: 1))
        .sensoryFeedback(.selection, trigger: partie)
    }
}

// MARK: - Espace Bilan

/// Les résultats : héros (total + réussite), puis Calendrier · Trades · Stats.
struct BilanView: View {
    @EnvironmentObject var moteur: Moteur
    @State private var vue = "calendrier"
    @State private var filtre = "Tous"
    @Namespace private var ns

    var body: some View {
        EcranEspace(titre: "Bilan", sousTitre: "Tous tes résultats, jour par jour.") {
            if let e = moteur.etat {
                heros(e).apparition(1)
                selecteur.apparition(2)
                Group {
                    switch vue {
                    case "trades": trades(e)
                    case "stats": stats(e)
                    default: CalendrierView()
                    }
                }
                .id(vue)
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else {
                Chargement()
            }
        }
    }

    private func heros(_ e: Etat) -> some View {
        let s = e.stats
        let total = s?.total ?? 0
        return HStack(spacing: 18) {
            ZStack {
                Arc(valeur: (s?.taux ?? 0) / 100, couleur: Theme.or, epaisseur: 10)
                VStack(spacing: 0) {
                    Text(s.flatMap { $0.taux }.map { Format.pct($0, decimales: 0) } ?? "—")
                        .font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                    Text("réussite").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.doux)
                }
            }
            .frame(width: 104, height: 104)
            VStack(alignment: .leading, spacing: 6) {
                Etiquette("Total des trades")
                Montant(valeur: total, devise: e.devise, signe: true, decimales: 2, taille: 28, couleur: couleurPnl(total))
                Text("\(s?.gagnants ?? 0) gagnants sur \(s?.nb ?? 0)").font(.footnote.weight(.semibold)).foregroundStyle(Theme.doux)
                HStack(spacing: 8) {
                    mini("Aujourd'hui", s?.aujourdhui, e.devise)
                    mini("Semaine", s?.semaine, e.devise)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .verre(30)
    }

    private func mini(_ t: String, _ v: Double?, _ dev: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(t).font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.doux)
            Text(v.map { Format.argent($0, dev, signe: true, decimales: 0) } ?? "—").font(.caption.weight(.heavy)).monospacedDigit().foregroundStyle(couleurPnl(v ?? 0))
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var selecteur: some View {
        HStack(spacing: 4) {
            ForEach([("calendrier", "Calendrier"), ("trades", "Trades"), ("stats", "Stats")], id: \.0) { id, titre in
                let choisi = vue == id
                Button { withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { vue = id } } label: {
                    Text(titre).font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(choisi ? Theme.encre : Theme.doux)
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background {
                            if choisi {
                                Capsule().fill(Theme.degradeOr).shadow(color: Theme.or.opacity(0.5), radius: 8)
                                    .matchedGeometryEffect(id: "seg", in: ns)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(.black.opacity(0.3), in: Capsule())
        .overlay(Capsule().stroke(Theme.or.opacity(0.25), lineWidth: 1))
        .sensoryFeedback(.selection, trigger: vue)
    }

    // MARK: trades groupés par jour

    @ViewBuilder private func trades(_ e: Etat) -> some View {
        let tous = (e.trades ?? []).sorted { $0.t > $1.t }
        let noms = Array(Set(tous.compactMap { $0.nom })).sorted()
        let liste = filtre == "Tous" ? tous : tous.filter { $0.nom == filtre }
        if noms.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(["Tous"] + noms, id: \.self) { n in
                        Button { withAnimation(.spring) { filtre = n } } label: {
                            Text(n).font(.caption.weight(.bold))
                                .foregroundStyle(filtre == n ? Theme.encre : .white)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(filtre == n ? AnyShapeStyle(Theme.degradeOr) : AnyShapeStyle(Color.white.opacity(0.08)), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        if liste.isEmpty {
            Text("Pas encore de trade fermé. Ils apparaîtront ici dès que le robot en aura terminé un.")
                .font(.footnote).foregroundStyle(Theme.doux).carte()
        } else {
            let jours = Dictionary(grouping: liste) { Format.heure($0.t, "yyyy-MM-dd") }
            ForEach(Array(jours.keys.sorted(by: >).prefix(60).enumerated()), id: \.element) { i, j in
                let ts = jours[j] ?? []
                let somme = ts.reduce(0) { $0 + $1.pnl }
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(Format.heure(ts[0].t, "EEEE d MMMM").capitalized).font(.subheadline.weight(.heavy)).foregroundStyle(.white)
                        Spacer()
                        Text(Format.argent(somme, e.devise, signe: true, decimales: 2)).font(.subheadline.weight(.heavy)).monospacedDigit().foregroundStyle(couleurPnl(somme))
                    }
                    .padding(.bottom, 4)
                    ForEach(ts) { t in LigneTrade(t: t, devise: e.devise) }
                }
                .carte(14)
                .apparition(min(i, 6))
                .effetDefilement()
            }
        }
    }

    // MARK: statistiques

    @ViewBuilder private func stats(_ e: Etat) -> some View {
        if let s = e.stats, s.nb > 0 {
            let dev = e.devise
            let cases = casesStats(s, dev)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(Array(cases.enumerated()), id: \.offset) { i, c in
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: c.3).font(.system(size: 15, weight: .bold)).foregroundStyle(c.2)
                            .frame(width: 32, height: 32).background(c.2.opacity(0.15), in: Circle())
                        Text(c.0).font(.caption.weight(.semibold)).foregroundStyle(Theme.doux)
                        Text(c.1).font(.subheadline.weight(.heavy)).monospacedDigit().foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
                    .padding(14)
                    .verre(22)
                    .apparition(i)
                }
            }
            if let pm = s.par_marche, pm.count > 1 {
                TitreSection(titre: "Par marché", icone: "square.grid.2x2.fill")
                let maxi = max(pm.values.map { abs($0.pnl) }.max() ?? 1, 1)
                VStack(spacing: 12) {
                    ForEach(pm.keys.sorted(), id: \.self) { k in
                        let v = pm[k]!
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(k).font(.subheadline.weight(.bold)).foregroundStyle(.white)
                                Text("\(v.gagnants)/\(v.nb) gagnants").font(.caption).foregroundStyle(Theme.doux)
                                Spacer()
                                Text(Format.argent(v.pnl, dev, signe: true, decimales: 2)).font(.subheadline.weight(.heavy)).monospacedDigit().foregroundStyle(couleurPnl(v.pnl))
                            }
                            BarreAnimee(part: abs(v.pnl) / maxi, couleur: couleurPnl(v.pnl))
                        }
                    }
                }
                .carte(16)
            }
        } else {
            Text("Pas encore de trade : les statistiques arrivent avec le premier trade fermé.").font(.footnote).foregroundStyle(Theme.doux).carte()
        }
    }
}

private func casesStats(_ s: StatsT, _ dev: String?) -> [(String, String, Color, String)] {
    func euros(_ v: Double?, _ dec: Int = 2) -> String { v.map { Format.argent($0, dev, signe: true, decimales: dec) } ?? "—" }
    var c: [(String, String, Color, String)] = []
    let fp: String = s.facteur_profit.map { String(format: "%.2f", $0) } ?? "aucune perte"
    c.append(("Facteur de profit", fp, Theme.or, "scalemass.fill"))
    c.append(("Gain moyen", euros(s.gain_moyen), Theme.vert, "arrow.up.circle.fill"))
    c.append(("Perte moyenne", s.perte_moyenne == nil ? "aucune perte" : euros(s.perte_moyenne), Theme.rouge, "arrow.down.circle.fill"))
    c.append(("Meilleur trade", euros(s.meilleur_trade), Theme.vert, "star.fill"))
    c.append(("Pire trade", euros(s.pire_trade), Theme.rouge, "exclamationmark.triangle.fill"))
    if let mj = s.meilleur_jour {
        c.append(("Meilleur jour", euros(mj.pnl, 0) + " · " + mj.jour, Theme.vert, "sun.max.fill"))
    }
    if let pj = s.pire_jour, pj.jour != s.meilleur_jour?.jour {
        c.append(("Pire jour", euros(pj.pnl, 0) + " · " + pj.jour, Theme.rouge, "cloud.rain.fill"))
    }
    return c
}

/// Barre qui se remplit en douceur à l'apparition.
struct BarreAnimee: View {
    let part: Double
    let couleur: Color
    @State private var v: Double = 0
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.08))
                Capsule().fill(couleur.gradient).frame(width: g.size.width * v).shadow(color: couleur.opacity(0.6), radius: 4)
            }
        }
        .frame(height: 7)
        .onAppear { withAnimation(.spring(response: 1, dampingFraction: 0.8).delay(0.15)) { v = min(max(part, 0), 1) } }
    }
}
