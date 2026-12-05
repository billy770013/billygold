import SwiftUI

// MARK: - Unités, styles, cadrage

/// Unité de temps d'une bougie (le robot envoie un long historique pour chacune).
enum Unite: String, CaseIterable, Identifiable {
    case m15 = "M15", h1 = "H1", h4 = "H4", d1 = "D1", w1 = "W1"
    var id: String { rawValue }
    var duree: Int {
        switch self { case .m15: return 900; case .h1: return 3600; case .h4: return 14400; case .d1: return 86400; case .w1: return 604800 }
    }
    var nom: String {
        switch self { case .m15: return "15 min"; case .h1: return "1 h"; case .h4: return "4 h"; case .d1: return "1 jour"; case .w1: return "1 sem." }
    }
    var nomLong: String {
        switch self { case .m15: return "15 minutes"; case .h1: return "1 heure"; case .h4: return "4 heures"; case .d1: return "1 jour"; case .w1: return "1 semaine" }
    }
    /// l'unité la plus fine qui montre cette durée en 450 bougies maximum
    static func pour(_ secondes: Int) -> Unite { allCases.first { secondes / $0.duree <= 450 } ?? .w1 }
}

enum StyleGraphique: String, CaseIterable, Identifiable {
    case bougies, ligne, relief
    var id: String { rawValue }
    var nom: String { switch self { case .bougies: return "Bougies"; case .ligne: return "Ligne"; case .relief: return "3D" } }
    var icone: String { switch self { case .bougies: return "chart.bar.fill"; case .ligne: return "chart.xyaxis.line"; case .relief: return "cube.fill" } }
}

/// Fenêtre de temps voulue (heure réelle, secondes) : appliquée dès que les bougies arrivent.
struct Cadre { var debut: Int?; var fin: Int? }

/// Petite puce pour les rangées qui défilent (la Puce du thème prend toute la largeur).
struct PucePetite: View {
    let texte: String
    let choisi: Bool
    var icone: String? = nil
    var body: some View {
        HStack(spacing: 5) {
            if let icone { Image(systemName: icone).font(.system(size: 11, weight: .bold)) }
            Text(texte).font(.system(size: 13, weight: .semibold))
        }
        .foregroundStyle(choisi ? Color(red: 0.2, green: 0.12, blue: 0) : .white)
        .padding(.horizontal, 13).padding(.vertical, 8)
        .background(choisi ? AnyShapeStyle(Theme.degradeOr) : AnyShapeStyle(Color.white.opacity(0.10)), in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(choisi ? 0 : 0.16), lineWidth: 1))
    }
}

// MARK: - Onglet Marché

struct GraphiqueView: View {
    @EnvironmentObject var moteur: Moteur
    @State private var symbole = "XAUUSD"
    @State private var donnees: DonneesGraphique?
    @AppStorage("bg_unite") private var uniteBrute = Unite.h1.rawValue
    @AppStorage("bg_style") private var styleBrut = StyleGraphique.bougies.rawValue
    @State private var visible = 120
    @State private var fin = 0
    @State private var cible: Cadre?
    @State private var periode: Int? = 7 * 86400
    @State private var chargement = false
    @State private var pleinEcran = false
    @State private var choixDates = false
    @State private var du = Date().addingTimeInterval(-30 * 86400)
    @State private var au = Date()

    private var unite: Unite { Unite(rawValue: uniteBrute) ?? .h1 }
    private var style: StyleGraphique { StyleGraphique(rawValue: styleBrut) ?? .bougies }

    static let periodes: [(String, Int)] = [("1 jour", 86400), ("1 sem.", 7 * 86400), ("1 mois", 31 * 86400), ("3 mois", 92 * 86400),
                                            ("6 mois", 183 * 86400), ("1 an", 366 * 86400), ("5 ans", 5 * 366 * 86400), ("Tout", 0)]

    private var choix: [(String, String)] {
        let m = moteur.etat?.marches ?? [:]
        let actifs = Format.ordreMarches.filter { m[$0]?.actif == true }
        return (actifs.isEmpty ? ["XAUUSD"] : actifs).map { ($0, m[$0]?.nom ?? "Or") }
    }

    var body: some View {
        Page {
            EnTete(titre: "Marché")
            if choix.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(choix, id: \.0) { k, nom in
                            Button { symbole = k } label: { Puce(texte: nom, choisi: symbole == k).frame(width: 120) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                entete
                if let d = donnees, d.bougies.count > 2 {
                    GraphiqueInteractif(d: d, visible: $visible, fin: $fin, style: style, surGeste: { periode = nil })
                        .frame(height: 360)
                    noteHistorique(d)
                } else {
                    ZStack {
                        if chargement { ProgressView().tint(.white) }
                        else { Text("Le graphique arrive (moins d'une minute).").font(.subheadline).foregroundStyle(Theme.doux) }
                    }
                    .frame(maxWidth: .infinity).frame(height: 360)
                }
                rangee(titre: "Période") {
                    ForEach(Self.periodes, id: \.1) { nom, s in
                        Button { choisirPeriode(s) } label: { PucePetite(texte: nom, choisi: periode == s) }.buttonStyle(.plain)
                    }
                    Button { choixDates = true } label: { PucePetite(texte: "Dates…", choisi: false, icone: "calendar") }.buttonStyle(.plain)
                }
                rangee(titre: "Une bougie =") {
                    ForEach(Unite.allCases) { u in
                        Button { changerUnite(u) } label: { PucePetite(texte: u.nom, choisi: unite == u) }.buttonStyle(.plain)
                    }
                }
                HStack(spacing: 8) {
                    ForEach(StyleGraphique.allCases) { s in
                        Button { withAnimation(.spring(response: 0.55, dampingFraction: 0.75)) { styleBrut = s.rawValue } } label: {
                            PucePetite(texte: s.nom, choisi: style == s, icone: s.icone)
                        }.buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                    if fin > 0 {
                        Button { withAnimation(.snappy) { fin = 0 } } label: {
                            Image(systemName: "forward.end.fill").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                                .frame(width: 38, height: 34).background(.white.opacity(0.12), in: Capsule())
                        }.buttonStyle(.plain)
                    }
                    Button { pleinEcran = true } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right").font(.subheadline.weight(.bold))
                            .foregroundStyle(Color(red: 0.24, green: 0.15, blue: 0))
                            .frame(width: 44, height: 34).background(Theme.degradeOr, in: Capsule())
                    }.buttonStyle(.plain)
                }
            }
            .carte(16)
            EmptyView() /* BillyGold 2 : l'analyse du robot est dans l'onglet Robot */
            legende.carte(16)
        }
        .task(id: "\(symbole)|\(uniteBrute)|\(moteur.etat?.maj ?? 0)") {
            if !choix.contains(where: { $0.0 == symbole }) { symbole = choix.first?.0 ?? "XAUUSD" }
            await recharger()
        }
        .refreshable { await moteur.charger(); await recharger() }
        .fullScreenCover(isPresented: $pleinEcran) {
            GraphiquePleinEcran(donnees: donnees, visible: $visible, fin: $fin, nom: moteur.etat?.marches?[symbole]?.nom ?? "Or",
                                unite: unite, style: style,
                                changerUnite: changerUnite, changerStyle: { s in withAnimation(.spring) { styleBrut = s.rawValue } })
        }
        .sheet(isPresented: $choixDates) { feuilleDates }
    }

    // MARK: en-tête : prix, variation et bornes de la fenêtre affichée

    @ViewBuilder private var entete: some View {
        let f = fenetre
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(moteur.etat?.marches?[symbole]?.nom ?? "Or").font(.title3.weight(.bold)).foregroundStyle(.white)
                if let a = f.first, let b = f.last, let d = donnees {
                    Text("\(Format.heure(a.t - (d.decalage ?? 7200), formatDate)) → \(fin == 0 ? "maintenant" : Format.heure(b.t - (d.decalage ?? 7200), formatDate))")
                        .font(.caption).foregroundStyle(Theme.doux)
                    Text("\(f.count) bougies de \(unite.nomLong)").font(.caption2).foregroundStyle(Theme.tresDoux)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                if let der = (fin == 0 ? donnees?.bougies.last : f.last) {
                    Text(Format.prix(der.close)).font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(.white)
                        .contentTransition(.numericText()).animation(.snappy, value: der.close)
                }
                if let a = f.first, let b = f.last, a.open > 0 {
                    let v = (b.close - a.open) / a.open * 100
                    Text(String(format: "%@%.2f %%", v >= 0 ? "+" : "−", abs(v)))
                        .font(.caption.weight(.heavy)).monospacedDigit().foregroundStyle(v >= 0 ? Theme.vert : Theme.rouge)
                        .padding(.horizontal, 8).padding(.vertical, 3).background((v >= 0 ? Theme.vert : Theme.rouge).opacity(0.15), in: Capsule())
                    let hi = f.map(\.high).max() ?? 0, lo = f.map(\.low).min() ?? 0
                    Text("haut \(Format.prix(hi)) · bas \(Format.prix(lo))").font(.caption2).monospacedDigit().foregroundStyle(Theme.tresDoux)
                }
            }
        }
    }

    private var formatDate: String {
        switch unite { case .m15, .h1, .h4: return "d MMM HH'h'mm"; default: return "d MMM yyyy" }
    }

    private var fenetre: [Bougie] {
        guard let b = donnees?.bougies, !b.isEmpty else { return [] }
        let n = min(max(visible, 2), b.count)
        let k = min(max(fin, 0), b.count - n)
        return Array(b[(b.count - k - n)..<(b.count - k)])
    }

    @ViewBuilder private func noteHistorique(_ d: DonneesGraphique) -> some View {
        let b = d.bougies
        if fin + min(visible, b.count) >= b.count, let premier = b.first, unite != .w1 {
            Label("Début de l'historique en \(unite.nom) : \(Format.heure(premier.t - (d.decalage ?? 7200), "d MMM yyyy")). Choisis une bougie plus grande pour voir plus loin.",
                  systemImage: "info.circle")
                .font(.caption2).foregroundStyle(Theme.tresDoux)
        }
    }

    private func rangee<C: View>(titre: String, @ViewBuilder _ contenu: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titre).font(.caption2.weight(.semibold)).foregroundStyle(Theme.tresDoux)
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 7) { contenu() } }
        }
    }

    // MARK: choix de la fenêtre

    private func choisirPeriode(_ s: Int) {
        periode = s
        let maintenant = Int(Date().timeIntervalSince1970)
        let c = Cadre(debut: s == 0 ? nil : maintenant - s, fin: nil)
        let u = s == 0 ? Unite.w1 : Unite.pour(s)
        if u == unite, let d = donnees, d.bougies.count > 2 {
            withAnimation(.snappy) { cadrer(d, c) }
        } else {
            cible = c
            uniteBrute = u.rawValue
        }
    }

    /// Change la taille des bougies en gardant la même période à l'écran.
    private func changerUnite(_ u: Unite) {
        guard u != unite else { return }
        if let d = donnees, d.bougies.count > 2 {
            let dec = d.decalage ?? 7200, n = d.bougies.count
            let k = min(max(fin, 0), n - 1), v = min(max(visible, 2), n - k)
            let duree = Unite(rawValue: d.echeance ?? "")?.duree ?? unite.duree
            cible = Cadre(debut: d.bougies[n - k - v].t - dec, fin: k == 0 ? nil : d.bougies[n - 1 - k].t - dec + duree)
        }
        periode = nil
        uniteBrute = u.rawValue
    }

    private func cadrer(_ d: DonneesGraphique, _ c: Cadre) {
        let b = d.bougies
        guard b.count > 2 else { return }
        let dec = d.decalage ?? 7200
        let iFin = c.fin.map { f in b.lastIndex { $0.t - dec < f } ?? 0 } ?? (b.count - 1)
        let iDeb = c.debut.map { x in b.firstIndex { $0.t - dec >= x } ?? iFin } ?? 0
        visible = min(max(iFin - iDeb + 1, 12), b.count)
        fin = max(b.count - 1 - iFin, 0)
    }

    private func recharger() async {
        let u = unite, s = symbole
        chargement = donnees == nil
        defer { chargement = false }
        guard let nouv = await moteur.graphique(s, unite: u.rawValue), u == unite, s == symbole else { return }
        let ancien = donnees
        let meme = ancien?.echeance == u.rawValue && ancien?.symbole == s && !(ancien?.bougies.isEmpty ?? true) && ancien?.symbole != nil
        if meme, cible == nil, let a = ancien, fin > 0 {
            // l'utilisateur regarde le passé : on garde la même bougie au bord droit quand une nouvelle arrive
            let t = a.bougies[a.bougies.count - 1 - min(fin, a.bougies.count - 1)].t
            donnees = nouv
            if let j = nouv.bougies.lastIndex(where: { $0.t <= t }) { fin = nouv.bougies.count - 1 - j }
        } else {
            donnees = nouv
            if !meme && cible == nil {
                let p = periode ?? 7 * 86400
                cible = Cadre(debut: p == 0 ? nil : Int(Date().timeIntervalSince1970) - p, fin: nil)
            }
        }
        if let c = cible, nouv.bougies.count > 2 { cadrer(nouv, c); cible = nil }
    }

    // MARK: dates au choix

    private var feuilleDates: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Du", selection: $du, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                    DatePicker("Au", selection: $au, in: du...Date(), displayedComponents: [.date, .hourAndMinute])
                } footer: {
                    Text("La taille des bougies s'adapte toute seule à la durée choisie. Tu peux la changer après, la période reste la même.")
                }
                Section {
                    ForEach([("Hier", 1), ("Les 3 derniers jours", 3), ("Les 2 dernières semaines", 14), ("Depuis le 1er janvier", -1)], id: \.1) { nom, j in
                        Button(nom) {
                            au = Date()
                            if j == -1 {
                                du = Calendar.current.date(from: Calendar.current.dateComponents([.year], from: Date())) ?? Date()
                            } else {
                                du = Calendar.current.startOfDay(for: Date().addingTimeInterval(-Double(j) * 86400))
                                if j == 1 { au = Calendar.current.startOfDay(for: Date()) }
                            }
                        }
                    }
                } header: { Text("Raccourcis") }
            }
            .navigationTitle("Choisir les dates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { choixDates = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Afficher") {
                        let a = Int(min(du, au).timeIntervalSince1970), b = Int(max(du, au).timeIntervalSince1970)
                        let c = Cadre(debut: a, fin: b >= Int(Date().timeIntervalSince1970) - 60 ? nil : b)
                        let u = Unite.pour(max(b - a, 3600))
                        periode = nil
                        choixDates = false
                        if u == unite, let d = donnees, d.bougies.count > 2 { withAnimation(.snappy) { cadrer(d, c) } }
                        else { cible = c; uniteBrute = u.rawValue }
                    }.bold()
                }
            }
        }
        .tint(Theme.or)
        .presentationDetents([.medium, .large])
    }

    private var legende: some View {
        VStack(alignment: .leading, spacing: 8) {
            Etiquette("Comment s'en servir")
            ligne(Theme.or, "Pince pour zoomer, glisse à gauche ou à droite pour remonter le temps")
            ligne(Theme.or, "Appui long puis glisse : la date et le prix de chaque bougie")
            ligne(Theme.or, "Période ou « Dates… » pour voir ce que tu veux, d'un jour à plusieurs années")
            ligne(Color(red: 1, green: 0.78, blue: 0.29), "Moyenne 20 bougies")
            ligne(.white.opacity(0.7), "Moyenne 50 bougies")
            ligne(Theme.vert, "▲ achat du robot · ligne verte = objectif")
            ligne(Theme.rouge, "▼ vente du robot · ligne rouge = stop")
            ligne(.white, "● sortie d'un trade · pointillés blancs = entrée")
        }
    }
    private func ligne(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 8) { Capsule().fill(c).frame(width: 18, height: 4); Text(t).font(.caption).foregroundStyle(Theme.doux) }
    }
}

// MARK: - Graphique tactile (zoom, défilement, curseur, 3D)

struct GraphiqueInteractif: View {
    let d: DonneesGraphique
    @Binding var visible: Int
    @Binding var fin: Int
    var style: StyleGraphique
    var couche = false            // plein écran couché : le glisser se lit sur l'autre axe
    var surGeste: () -> Void = {}
    @State private var visibleDepart: Int?
    @State private var finDepart: Int?
    @State private var curseur: CGFloat?

    var body: some View {
        GeometryReader { g in
            GraphiqueDessin(d: d, nb: visible, fin: fin, curseur: curseur, style: style)
                .rotation3DEffect(.degrees(style == .relief ? 20 : 0), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.5)
                .rotation3DEffect(.degrees(style == .relief ? -6 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                .scaleEffect(style == .relief ? 0.97 : 1, anchor: .bottom)
                .background(alignment: .bottom) {
                    if style == .relief {
                        Ellipse().fill(RadialGradient(colors: [Theme.or.opacity(0.22), .clear], center: .center, startRadius: 4, endRadius: g.size.width * 0.55))
                            .frame(height: 70).offset(y: 22).blur(radius: 8).allowsHitTesting(false)
                    }
                }
                .contentShape(Rectangle())
                .gesture(appuiLong)
                .simultaneousGesture(glisser(largeur: g.size.width))
                .simultaneousGesture(pincer)
        }
    }

    private var maxFin: Int { max(d.bougies.count - visible, 0) }

    private func glisser(largeur: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: couche ? .global : .local)
            .onChanged { v in
                guard curseur == nil, visibleDepart == nil else { return }
                let dx = couche ? v.translation.height : v.translation.width
                let dy = couche ? v.translation.width : v.translation.height
                if finDepart == nil {
                    guard abs(dx) > abs(dy) * 1.2 else { return }   // glisser vertical = faire défiler la page
                    finDepart = fin
                    surGeste()
                }
                let pas = max((largeur - 60) / CGFloat(max(visible, 1)), 0.2)
                fin = min(max((finDepart ?? fin) + Int((dx / pas).rounded()), 0), maxFin)
            }
            .onEnded { _ in finDepart = nil }
    }

    private var pincer: some Gesture {
        MagnifyGesture()
            .onChanged { v in
                if visibleDepart == nil { visibleDepart = visible; finDepart = nil; surGeste() }
                let n = Int(Double(visibleDepart ?? visible) / max(v.magnification, 0.05))
                visible = min(max(n, 12), d.bougies.count)
                fin = min(fin, maxFin)
            }
            .onEnded { _ in visibleDepart = nil }
    }

    private var appuiLong: some Gesture {
        LongPressGesture(minimumDuration: 0.3)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .onChanged { v in
                if case .second(true, let drag) = v {
                    if curseur == nil { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                    curseur = drag?.location.x ?? curseur ?? 0
                }
            }
            .onEnded { _ in withAnimation(.easeOut(duration: 0.2)) { curseur = nil } }
    }
}

// MARK: - Dessin

struct GraphiqueDessin: View {
    let d: DonneesGraphique
    let nb: Int
    let fin: Int
    var curseur: CGFloat?
    var style: StyleGraphique

    private static func fmt(_ f: String) -> DateFormatter {
        let x = DateFormatter(); x.locale = Locale(identifier: "fr_FR"); x.dateFormat = f; return x
    }
    private static let fHeure = fmt("H'h'"), fHeureMin = fmt("H'h'mm"), fJour = fmt("EEE d"), fJourMois = fmt("d MMM"),
                       fMois = fmt("MMM yy"), fAn = fmt("yyyy"), fCurseurCourt = fmt("EEE d MMM · H'h'mm"),
                       fCurseurJour = fmt("EEE d MMM yyyy"), fCurseurSem = fmt("'semaine du' d MMM yyyy")

    /// moyenne mobile exponentielle sur toute la série (les premières valeurs sont « chauffées » sur le passé)
    private static func ema(_ v: [Double], _ n: Int) -> [Double] {
        guard let p = v.first else { return [] }
        let k = 2 / Double(n + 1)
        var r = [Double](); r.reserveCapacity(v.count)
        var e = p
        for x in v { e = x * k + e * (1 - k); r.append(e) }
        return r
    }

    private static func joli(_ x: Double) -> Double {
        guard x > 0 else { return 1 }
        let e = pow(10, floor(log10(x))), f = x / e
        return (f < 1.5 ? 1 : f < 3 ? 2 : f < 7 ? 5 : 10) * e
    }

    var body: some View {
        Canvas { ctx, taille in
            let axe: CGFloat = 20, droite: CGFloat = 60
            let haut: CGFloat = 6
            let size = CGSize(width: taille.width, height: taille.height - axe)
            let dec = d.decalage ?? 7200
            let unite = Unite(rawValue: d.echeance ?? "") ?? .h1
            let tout = d.bougies
            let total = tout.count
            guard total > 1 else { return }
            let n = min(max(nb, 2), total)
            let k = min(max(fin, 0), total - n)
            let debut = total - k - n
            let b = Array(tout[debut..<(debut + n)])
            let closes = tout.map(\.close)
            let e20 = Array(Self.ema(closes, 20)[debut..<(debut + n)])
            let e50 = Array(Self.ema(closes, 50)[debut..<(debut + n)])
            let pos = k == 0 ? (d.positions ?? []) : []
            let enLigne = style == .ligne || n > 360
            var lo = b.map(\.low).min() ?? 0, hi = b.map(\.high).max() ?? 1
            if enLigne { lo = b.map(\.close).min() ?? lo; hi = b.map(\.close).max() ?? hi }
            for p in pos { lo = min(lo, p.sl > 0 ? p.sl : lo, p.tp > 0 ? p.tp : lo, p.entree); hi = max(hi, p.sl, p.tp, p.entree) }
            let marge = max((hi - lo) * 0.06, hi * 0.0002)
            lo -= marge; hi += marge
            let largeur = size.width - droite
            let pas = largeur / CGFloat(n)
            func y(_ v: Double) -> CGFloat { haut + (size.height - haut) * CGFloat(1 - (v - lo) / max(hi - lo, 1e-9)) }
            func x(_ i: Int) -> CGFloat { pas * (CGFloat(i) + 0.5) }
            func date(_ t: Int) -> Date { Date(timeIntervalSince1970: TimeInterval(t - dec)) }

            // fond : léger dégradé
            ctx.fill(Path(CGRect(origin: .zero, size: CGSize(width: largeur, height: size.height))),
                     with: .linearGradient(Gradient(colors: [.white.opacity(0.035), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

            // grille des prix (pas « rond ») + prix à droite
            let pasPrix = Self.joli((hi - lo) / 5)
            var v = (lo / pasPrix).rounded(.up) * pasPrix
            while v <= hi {
                var l = Path(); l.move(to: CGPoint(x: 0, y: y(v))); l.addLine(to: CGPoint(x: largeur, y: y(v)))
                ctx.stroke(l, with: .color(.white.opacity(0.07)), lineWidth: 1)
                ctx.draw(Text(Format.prix(v)).font(.system(size: 9).monospacedDigit()).foregroundColor(.white.opacity(0.5)),
                         at: CGPoint(x: largeur + 5, y: y(v)), anchor: .leading)
                v += pasPrix
            }

            // axe du temps : l'écart entre deux repères s'adapte au zoom (heures, jours, mois, années)
            let echelons = [900, 1800, 3600, 7200, 10800, 14400, 21600, 43200, 86400, 172800, 604800, 1209600,
                            2_629_800, 7_889_400, 15_778_800, 31_557_600, 63_115_200, 157_788_000]
            let parRepere = Int(ceil(64 / max(pas, 0.01))) * unite.duree
            let ech = echelons.first { $0 >= parRepere } ?? echelons.last!
            let cal = Calendar.current
            func cle(_ dt: Date) -> Int {
                let tz = TimeZone.current.secondsFromGMT(for: dt)
                let s = Int(dt.timeIntervalSince1970) + tz
                if ech < 604800 { return s / ech }
                if ech < 2_629_800 { return (s + 3 * 86400) / ech }   // semaines qui commencent le lundi
                let c = cal.dateComponents([.year, .month], from: dt)
                let mois = (c.year ?? 0) * 12 + (c.month ?? 1) - 1
                return mois / max(ech / 2_629_800, 1)
            }
            var prec: Int?, jourPrec: Int?, anPrec: Int?
            var dernierX: CGFloat = -100
            for (i, c) in b.enumerated() {
                let dt = date(c.t)
                let kk = cle(dt)
                let jour = cal.ordinality(of: .day, in: .era, for: dt) ?? 0
                let an = cal.component(.year, from: dt)
                defer { prec = kk; jourPrec = jour; anPrec = an }
                guard let p = prec, kk != p else { continue }
                let fort: Bool, txt: String
                if ech < 86400 {
                    fort = jour != jourPrec
                    txt = fort ? Self.fJour.string(from: dt) : (ech < 3600 ? Self.fHeureMin : Self.fHeure).string(from: dt)
                } else if ech < 2_629_800 {
                    fort = an != anPrec
                    txt = fort ? Self.fAn.string(from: dt) : Self.fJourMois.string(from: dt)
                } else if ech < 31_557_600 {
                    fort = an != anPrec
                    txt = fort ? Self.fAn.string(from: dt) : Self.fMois.string(from: dt)
                } else {
                    fort = false
                    txt = Self.fAn.string(from: dt)
                }
                guard x(i) - dernierX >= 44, x(i) > 14, x(i) < largeur - 14 else { continue }
                dernierX = x(i)
                var l = Path(); l.move(to: CGPoint(x: x(i), y: 0)); l.addLine(to: CGPoint(x: x(i), y: size.height))
                ctx.stroke(l, with: .color(.white.opacity(fort ? 0.13 : 0.055)), style: StrokeStyle(lineWidth: 1, dash: fort ? [] : [2, 3]))
                ctx.draw(Text(txt).font(.system(size: 9, weight: fort ? .bold : .regular)).foregroundColor(fort ? Theme.or : .white.opacity(0.5)),
                         at: CGPoint(x: x(i), y: size.height + axe / 2 + 1), anchor: .center)
            }

            // prix : ligne (beaucoup de bougies, ou style Ligne) ou bougies (plates ou en relief)
            if enLigne {
                var p = Path()
                for (i, c) in b.enumerated() {
                    let pt = CGPoint(x: x(i), y: y(c.close))
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                var aire = p
                aire.addLine(to: CGPoint(x: x(n - 1), y: size.height)); aire.addLine(to: CGPoint(x: x(0), y: size.height)); aire.closeSubpath()
                let monte = (b.last?.close ?? 0) >= (b.first?.close ?? 0)
                let col = monte ? Theme.or : Theme.rouge
                ctx.fill(aire, with: .linearGradient(Gradient(colors: [col.opacity(style == .relief ? 0.45 : 0.30), col.opacity(0)]),
                                                     startPoint: CGPoint(x: 0, y: y(hi)), endPoint: CGPoint(x: 0, y: size.height)))
                if style == .relief {   // épaisseur du ruban
                    for e in stride(from: 6, through: 1, by: -1) {
                        ctx.stroke(p.offsetBy(dx: CGFloat(e) * 0.8, dy: -CGFloat(e) * 0.8), with: .color(col.opacity(0.10)), lineWidth: 2)
                    }
                }
                ctx.drawLayer { l in
                    l.addFilter(.blur(radius: 5))
                    l.stroke(p, with: .color(col.opacity(0.85)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                }
                ctx.stroke(p, with: .color(col), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            } else {
                let relief = style == .relief
                let prof = relief ? min(max(pas * 0.30, 1.5), 7) : 0
                for (i, c) in b.enumerated() {
                    let monte = c.close >= c.open
                    let col: Color = monte ? Theme.vert : Theme.rouge
                    var m = Path(); m.move(to: CGPoint(x: x(i) + prof * 0.5, y: y(c.high) - prof * 0.5)); m.addLine(to: CGPoint(x: x(i) + prof * 0.5, y: y(c.low) - prof * 0.5))
                    ctx.stroke(m, with: .color(col.opacity(0.85)), lineWidth: 1)
                    let h = y(max(c.open, c.close)), bas = y(min(c.open, c.close))
                    let corps = CGRect(x: x(i) - pas * 0.34, y: h, width: max(pas * 0.68, 1), height: max(bas - h, 1))
                    if relief {
                        var cote = Path()   // face de droite (ombre)
                        cote.move(to: CGPoint(x: corps.maxX, y: corps.minY)); cote.addLine(to: CGPoint(x: corps.maxX + prof, y: corps.minY - prof))
                        cote.addLine(to: CGPoint(x: corps.maxX + prof, y: corps.maxY - prof)); cote.addLine(to: CGPoint(x: corps.maxX, y: corps.maxY)); cote.closeSubpath()
                        ctx.fill(cote, with: .color(col.opacity(0.45)))
                        ctx.fill(cote, with: .color(.black.opacity(0.35)))
                        var dessus = Path()   // face du dessus (lumière)
                        dessus.move(to: CGPoint(x: corps.minX, y: corps.minY)); dessus.addLine(to: CGPoint(x: corps.minX + prof, y: corps.minY - prof))
                        dessus.addLine(to: CGPoint(x: corps.maxX + prof, y: corps.minY - prof)); dessus.addLine(to: CGPoint(x: corps.maxX, y: corps.minY)); dessus.closeSubpath()
                        ctx.fill(dessus, with: .color(col))
                        ctx.fill(dessus, with: .color(.white.opacity(0.35)))
                        ctx.fill(Path(corps), with: .linearGradient(Gradient(colors: [col, col.opacity(0.72)]),
                                                                   startPoint: CGPoint(x: corps.minX, y: corps.minY), endPoint: CGPoint(x: corps.maxX, y: corps.maxY)))
                    } else {
                        ctx.fill(Path(roundedRect: corps, cornerRadius: min(2, pas * 0.15)), with: .color(col))
                    }
                }
            }

            // moyennes 20 et 50
            func courbe(_ v: [Double], _ col: Color, _ ep: CGFloat) {
                guard v.count == n else { return }
                var p = Path()
                for (i, val) in v.enumerated() {
                    let pt = CGPoint(x: x(i), y: y(val))
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                ctx.stroke(p, with: .color(col), style: StrokeStyle(lineWidth: ep, lineCap: .round, lineJoin: .round))
            }
            courbe(e50, .white.opacity(enLigne ? 0.35 : 0.55), 1.3)
            courbe(e20, Color(red: 1, green: 0.78, blue: 0.29).opacity(enLigne ? 0.6 : 1), 1.5)

            // position ouverte : entrée, stop, objectif
            for p in pos {
                for (v, col, nom) in [(p.entree, Color.white, "entrée"), (p.sl, Theme.rouge, "stop"), (p.tp, Theme.vert, "objectif")] where v > 0 {
                    var l = Path(); l.move(to: CGPoint(x: 0, y: y(v))); l.addLine(to: CGPoint(x: largeur, y: y(v)))
                    ctx.stroke(l, with: .color(col.opacity(0.85)), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                    ctx.draw(Text(nom).font(.system(size: 9, weight: .bold)).foregroundColor(col), at: CGPoint(x: 4, y: y(v) - 7), anchor: .leading)
                }
            }

            // entrées / sorties des trades
            let t0 = b.first?.t ?? 0, t1 = (b.last?.t ?? 0) + unite.duree
            func indice(_ t: Int?) -> Int? {
                guard let t, t >= t0, t < t1 else { return nil }
                return b.lastIndex(where: { $0.t <= t })
            }
            for t in d.trades ?? [] {
                let achat = t.sens == "ACHAT"
                if let i = indice(t.t_entree) { triangle(ctx, CGPoint(x: x(i), y: y(t.entree)), achat) }
                if let i = indice(t.t) {
                    let r = CGRect(x: x(i) - 4, y: y(t.sortie) - 4, width: 8, height: 8)
                    ctx.fill(Path(ellipseIn: r), with: .color(.white))
                    ctx.stroke(Path(ellipseIn: r), with: .color(t.pnl >= 0 ? Theme.vert : Theme.rouge), lineWidth: 2)
                }
            }
            for p in pos { if let i = indice(p.ouvert) { triangle(ctx, CGPoint(x: x(i), y: y(p.entree)), p.sens == 1) } }

            // dernier prix : étiquette dorée sur l'axe de droite
            if k == 0, let der = b.last {
                var l = Path(); l.move(to: CGPoint(x: 0, y: y(der.close))); l.addLine(to: CGPoint(x: largeur, y: y(der.close)))
                ctx.stroke(l, with: .color(Theme.or.opacity(0.45)), style: StrokeStyle(lineWidth: 1, dash: [1, 3]))
                let txt = ctx.resolve(Text(Format.prix(der.close)).font(.system(size: 9, weight: .heavy).monospacedDigit()).foregroundColor(.black))
                let tt = txt.measure(in: taille)
                let r = CGRect(x: largeur + 1, y: y(der.close) - 8, width: max(tt.width + 8, droite - 2), height: 16)
                ctx.fill(Path(roundedRect: r, cornerRadius: 5), with: .color(Theme.or))
                ctx.draw(txt, at: CGPoint(x: r.midX, y: r.midY), anchor: .center)
            }

            // curseur au doigt
            if let cx = curseur {
                let i = min(max(Int(cx / pas), 0), n - 1)
                let c = b[i]
                var l = Path(); l.move(to: CGPoint(x: x(i), y: 0)); l.addLine(to: CGPoint(x: x(i), y: size.height))
                ctx.stroke(l, with: .color(Theme.or), lineWidth: 1)
                var lh = Path(); lh.move(to: CGPoint(x: 0, y: y(c.close))); lh.addLine(to: CGPoint(x: largeur, y: y(c.close)))
                ctx.stroke(lh, with: .color(Theme.or.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                let f = unite == .w1 ? Self.fCurseurSem : (unite == .d1 ? Self.fCurseurJour : Self.fCurseurCourt)
                let rh = ctx.resolve(Text(f.string(from: date(c.t))).font(.system(size: 10, weight: .bold)).foregroundColor(.black))
                let th = rh.measure(in: taille)
                let bx = min(max(x(i) - th.width / 2 - 6, 0), taille.width - th.width - 12)
                let boite = CGRect(x: bx, y: size.height + 1, width: th.width + 12, height: axe - 2)
                ctx.fill(Path(roundedRect: boite, cornerRadius: 5), with: .color(Theme.or))
                ctx.draw(rh, at: CGPoint(x: boite.midX, y: boite.midY), anchor: .center)
                let monte = c.close >= c.open
                let var100 = c.open > 0 ? (c.close - c.open) / c.open * 100 : 0
                let info = Text("O \(Format.prix(c.open))  H \(Format.prix(c.high))  B \(Format.prix(c.low))  C ")
                    .font(.system(size: 10, weight: .semibold)).foregroundColor(.white)
                    + Text(Format.prix(c.close) + String(format: "  %@%.2f %%", var100 >= 0 ? "+" : "−", abs(var100)))
                    .font(.system(size: 10, weight: .heavy)).foregroundColor(monte ? Theme.vert : Theme.rouge)
                let ri = ctx.resolve(info); let ti = ri.measure(in: taille)
                let r = CGRect(x: min(max(x(i) - ti.width / 2 - 8, 0), taille.width - ti.width - 16), y: 2, width: ti.width + 16, height: 22)
                ctx.fill(Path(roundedRect: r, cornerRadius: 8), with: .color(.black.opacity(0.85)))
                ctx.stroke(Path(roundedRect: r, cornerRadius: 8), with: .color(Theme.or.opacity(0.6)), lineWidth: 1)
                ctx.draw(ri, at: CGPoint(x: r.midX, y: r.midY), anchor: .center)
            }
        }
    }

    private func triangle(_ ctx: GraphicsContext, _ c: CGPoint, _ achat: Bool) {
        var t = Path()
        let base = c.y + (achat ? 4 : -4), h: CGFloat = achat ? 8 : -8
        t.move(to: CGPoint(x: c.x, y: base))
        t.addLine(to: CGPoint(x: c.x - 6, y: base + h))
        t.addLine(to: CGPoint(x: c.x + 6, y: base + h))
        t.closeSubpath()
        ctx.fill(t, with: .color(achat ? Theme.vert : Theme.rouge))
    }
}

// MARK: - Plein écran couché

/// Graphique plein écran couché (téléphone tourné) : mêmes gestes, même fenêtre que dans l'onglet.
struct GraphiquePleinEcran: View {
    @Environment(\.dismiss) private var fermer
    let donnees: DonneesGraphique?
    @Binding var visible: Int
    @Binding var fin: Int
    let nom: String
    let unite: Unite
    let style: StyleGraphique
    let changerUnite: (Unite) -> Void
    let changerStyle: (StyleGraphique) -> Void

    var body: some View {
        GeometryReader { g in
            let largeur = g.size.height, hauteur = g.size.width  // dimensions une fois couché
            ZStack {
                Theme.nuit.ignoresSafeArea()
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Text(nom).font(.headline.weight(.bold)).foregroundStyle(.white)
                        if let der = donnees?.bougies.last {
                            Text(Format.prix(der.close)).font(.headline).monospacedDigit().foregroundStyle(Theme.or)
                        }
                        Spacer(minLength: 4)
                        ForEach(Unite.allCases) { u in
                            Button { changerUnite(u) } label: { PucePetite(texte: u.nom, choisi: u == unite) }.buttonStyle(.plain)
                        }
                        Button { changerStyle(style == .relief ? .bougies : (style == .bougies ? .ligne : .relief)) } label: {
                            PucePetite(texte: style.nom, choisi: false, icone: style.icone)
                        }.buttonStyle(.plain)
                        if fin > 0 {
                            Button { withAnimation(.snappy) { fin = 0 } } label: {
                                Image(systemName: "forward.end.fill").font(.caption.weight(.bold)).foregroundStyle(.white)
                                    .frame(width: 34, height: 32).background(.white.opacity(0.12), in: Capsule())
                            }.buttonStyle(.plain)
                        }
                        Button { fermer() } label: {
                            Image(systemName: "xmark").font(.headline.weight(.bold)).foregroundStyle(.white)
                                .frame(width: 34, height: 34).background(.white.opacity(0.14), in: Circle())
                        }
                    }
                    if let d = donnees, d.bougies.count > 2 {
                        GraphiqueInteractif(d: d, visible: $visible, fin: $fin, style: style, couche: true)
                    } else {
                        ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    Text("Pince pour zoomer · glisse pour remonter le temps · appui long pour la date et le prix")
                        .font(.caption2).foregroundStyle(Theme.tresDoux)
                }
                .padding(.leading, 54).padding(.trailing, 34).padding(.vertical, 14)
                .frame(width: largeur, height: hauteur)
                .rotationEffect(.degrees(90))
                .frame(width: g.size.width, height: g.size.height)
            }
        }
        .ignoresSafeArea()
        .statusBarHidden()
    }
}
