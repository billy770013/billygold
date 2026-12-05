import WidgetKit
import SwiftUI
import ActivityKit

// MARK: - BillyGold : widget de l'écran verrouillé / d'accueil + activité en direct des trades (16/11/2026)

private let or = Color(red: 1.0, green: 0.80, blue: 0.30)
private let vert = Color(red: 0.30, green: 0.88, blue: 0.56)
private let rouge = Color(red: 1.0, green: 0.42, blue: 0.42)
private func couleur(_ v: Double) -> Color { v >= 0 ? vert : rouge }

@main
struct BillyGoldWidgets: WidgetBundle {
    var body: some Widget {
        SoldeWidget()
        TradeEnDirect()
    }
}

// MARK: Solde

struct EntreeSolde: TimelineEntry {
    let date: Date
    let r: ResumeWidget?
}

struct FournisseurSolde: TimelineProvider {
    static let exemple = ResumeWidget(t: 0, comptes: [CompteWidget(id: "or", nom: "Or", equity: 103_276, depart: 100_000, jour: 413.95, devise: "EUR", connecte: true,
                                                                  positions: [PositionWidget(nom: "Or", sens: -1, profit: 57.9)])], total: 103_276, jour: 413.95)
    func placeholder(in context: Context) -> EntreeSolde { EntreeSolde(date: .now, r: Self.exemple) }
    func getSnapshot(in context: Context, completion: @escaping (EntreeSolde) -> Void) {
        if context.isPreview { return completion(EntreeSolde(date: .now, r: Partage.dernierResume ?? Self.exemple)) }
        Task { completion(EntreeSolde(date: .now, r: await Partage.chargerResume())) }
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<EntreeSolde>) -> Void) {
        Task {
            let r = await Partage.chargerResume()
            // iOS rafraîchit au mieux toutes les ~15 min ; l'app le relance aussi à chaque ouverture
            completion(Timeline(entries: [EntreeSolde(date: .now, r: r)], policy: .after(.now.addingTimeInterval(15 * 60))))
        }
    }
}

struct SoldeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "billygold.solde", provider: FournisseurSolde()) { e in
            VueSolde(e: e).containerBackground(for: .widget) { Color.black }
        }
        .configurationDisplayName("BillyGold")
        .description("Ton gain du jour, ton solde et tes positions ouvertes.")
        .supportedFamilies([.accessoryInline, .accessoryRectangular, .accessoryCircular, .systemSmall])
    }
}

struct VueSolde: View {
    @Environment(\.widgetFamily) var famille
    let e: EntreeSolde
    var body: some View {
        let r = e.r
        let jour = r?.jour ?? 0
        let pos = r?.comptes.flatMap(\.positions) ?? []
        switch famille {
        case .accessoryInline:
            Text("BillyGold \(Partage.euros(jour, signe: true)) auj.")
        case .accessoryCircular:
            VStack(spacing: 0) {
                Text("Au").font(.system(size: 11, weight: .black))
                Text(courtSigne(jour)).font(.system(size: 13, weight: .bold)).minimumScaleFactor(0.6)
                Text("auj.").font(.system(size: 9))
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text("BILLYGOLD").font(.system(size: 11, weight: .heavy))
                    Spacer(minLength: 0)
                    Text(pos.isEmpty ? "aucune position" : "\(pos.count) position\(pos.count > 1 ? "s" : "")").font(.system(size: 11))
                }
                Text(Partage.euros(jour, signe: true) + " aujourd'hui").font(.system(size: 15, weight: .bold)).minimumScaleFactor(0.7)
                if let p = pos.first {
                    Text("\(p.sens == 1 ? "▲" : "▼") \(p.nom) \(Partage.euros(p.profit, signe: true))").font(.system(size: 12)).lineLimit(1)
                } else {
                    Text(Partage.euros(r?.total ?? 0)).font(.system(size: 12)).lineLimit(1)
                }
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("BILLYGOLD").font(.system(size: 11, weight: .heavy)).foregroundStyle(or)
                    Spacer()
                    Circle().fill((r?.comptes.allSatisfy { $0.connecte != false } ?? false) ? vert : rouge).frame(width: 7, height: 7)
                }
                Text(Partage.euros(r?.total ?? 0)).font(.system(size: 19, weight: .bold)).minimumScaleFactor(0.6).foregroundStyle(.white)
                Text(Partage.euros(jour, signe: true) + " auj.").font(.system(size: 14, weight: .semibold)).foregroundStyle(couleur(jour))
                Spacer(minLength: 0)
                ForEach(Array(pos.prefix(2).enumerated()), id: \.offset) { _, p in
                    HStack {
                        Text("\(p.sens == 1 ? "▲" : "▼") \(p.nom)").foregroundStyle(.white.opacity(0.85))
                        Spacer()
                        Text(Partage.euros(p.profit, signe: true)).foregroundStyle(couleur(p.profit))
                    }.font(.system(size: 11, weight: .medium))
                }
                if pos.isEmpty { Text("Aucune position").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)) }
            }
        }
    }
    private func courtSigne(_ v: Double) -> String {
        let a = abs(v)
        let t = a >= 1000 ? String(format: "%.1fk", a / 1000).replacingOccurrences(of: ".", with: ",") : String(format: "%.0f", a)
        return (v >= 0 ? "+" : "−") + t
    }
}

// MARK: Trade en direct — v2 (16/11/2026 soir) : bannière motion design façon BillyCut

private let orClair = Color(red: 1.0, green: 0.90, blue: 0.55)
private let orFonce = Color(red: 0.85, green: 0.58, blue: 0.12)
private let degradeOr = LinearGradient(colors: [orClair, or, orFonce], startPoint: .topLeading, endPoint: .bottomTrailing)

extension TradeAttributs.ContentState {
    /// position du prix entre le stop (0) et l'objectif (1)
    func position(_ v: Double) -> Double? {
        guard sl > 0, tp > 0, tp != sl else { return nil }
        return max(0, min(1, (v - sl) / (tp - sl)))
    }
    var debut: Date? { (ouvert ?? 0) > 0 ? Date(timeIntervalSince1970: ouvert!) : nil }
}

struct TradeEnDirect: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TradeAttributs.self) { ctx in
            VueActivite(a: ctx.attributes, s: ctx.state)
                .activityBackgroundTint(Color(red: 0.05, green: 0.04, blue: 0.02).opacity(0.93))
                .activitySystemActionForegroundColor(or)
        } dynamicIsland: { ctx in
            let a = ctx.attributes, s = ctx.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 7) {
                        Logo(taille: 26)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(a.nom).font(.system(size: 15, weight: .heavy)).lineLimit(1)
                            Text(a.sens == 1 ? "ACHAT" : "VENTE").font(.system(size: 9, weight: .heavy)).tracking(1.2).foregroundStyle(a.sens == 1 ? vert : rouge)
                        }
                    }.padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(Partage.euros(s.profit, signe: true)).font(.system(size: 19, weight: .heavy, design: .rounded))
                            .foregroundStyle(couleur(s.profit)).contentTransition(.numericText(value: s.profit))
                        if let d = s.debut, !s.ferme { Text(d, style: .timer).font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(.secondary) }
                    }.padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        Courbe(points: s.courbe ?? [], hauteur: 30)
                        Piste(a: a, s: s, compact: true)
                    }.padding(.horizontal, 4)
                }
            } compactLeading: {
                HStack(spacing: 4) {
                    Logo(taille: 18)
                    Image(systemName: a.sens == 1 ? "arrow.up.right" : "arrow.down.right").font(.caption2.weight(.black)).foregroundStyle(or)   // 25/11 : sens du trade en or, la couleur = le gain (à droite)
                }
            } compactTrailing: {
                Text(Partage.euros(s.profit, signe: true)).font(.caption2.weight(.heavy)).foregroundStyle(couleur(s.profit))
                    .contentTransition(.numericText(value: s.profit))
            } minimal: {
                ZStack {
                    Circle().fill(couleur(s.profit).opacity(0.25))
                    Image(systemName: s.profit >= 0 ? "arrow.up" : "arrow.down").font(.caption2.weight(.black)).foregroundStyle(couleur(s.profit))
                }
            }
            .keylineTint(or)
        }
        .familleCarPlay()
    }
}

/// 25/11 : famille .small → tableau de bord CarPlay (iOS 26) et Apple Watch (iOS 18+ seulement ; SE-0360)
extension WidgetConfiguration {
    func familleCarPlay() -> some WidgetConfiguration {
        if #available(iOS 18.0, *) { return self.supplementalActivityFamilies([.small]) }
        return self
    }
}

/// 25/11 : choisit la mise en page selon l'endroit (iPhone = grande bannière, CarPlay / Watch = petite carte .small)
struct VueActivite: View {
    let a: TradeAttributs
    let s: TradeAttributs.ContentState
    var body: some View {
        if #available(iOS 18.0, *) { VueActiviteFamille(a: a, s: s) } else { BanniereTrade(a: a, s: s) }
    }
}

@available(iOS 18.0, *)
struct VueActiviteFamille: View {
    @Environment(\.activityFamily) var famille
    let a: TradeAttributs
    let s: TradeAttributs.ContentState
    var body: some View {
        switch famille {
        case .small: CarteCarPlay(a: a, s: s)
        default: BanniereTrade(a: a, s: s)
        }
    }
}

/// Carte « en voiture » : lisible d'un coup d'œil — un gros gain d'UNE couleur (vert gagne / rouge perd), le logo Au, la piste.
struct CarteCarPlay: View {
    // 2.1.1 : tout tient dans la petite case CarPlay (photo de Billy : haut rogné, « Arg… », bas coupé)
    let a: TradeAttributs
    let s: TradeAttributs.ContentState
    var body: some View {
        let c = couleur(s.profit)
        ZStack {
            GeometryReader { g in
                Circle().fill(or.opacity(0.22)).frame(width: 110).blur(radius: 40).offset(x: -40, y: -50)
                Circle().fill(c.opacity(0.26)).frame(width: 110).blur(radius: 40).offset(x: g.size.width - 70, y: g.size.height - 60)
            }
            VStack(alignment: .leading, spacing: 3) {
                ViewThatFits(in: .horizontal) {
                    entete(nom: true)
                    entete(nom: false)
                }
                Spacer(minLength: 0)
                Text(Partage.euros(s.profit, signe: true))
                    .font(.system(size: 30, weight: .heavy, design: .rounded)).minimumScaleFactor(0.4).lineLimit(1)
                    .foregroundStyle(c).shadow(color: c.opacity(0.5), radius: 6)
                    .contentTransition(.numericText(value: s.profit))
                Spacer(minLength: 0)
                ZStack {
                    Piste(a: a, s: s, compact: true, texte: false).padding(.horizontal, 9)
                    HStack {   // repères DANS la piste : stop à gauche, objectif à droite
                        Circle().fill(s.protege ? vert : rouge).frame(width: 6, height: 6)
                        Spacer()
                        Text("🏁").font(.system(size: 8))
                    }
                }
                .frame(height: 14)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
        }
    }

    private func entete(nom: Bool) -> some View {
        HStack(spacing: 5) {
            Logo(taille: 16)
            if nom { Text(nomCourt(a.nom)).font(.system(size: 12, weight: .heavy)).foregroundStyle(.white).lineLimit(1).fixedSize() }
            Spacer(minLength: 2)
            Text(s.ferme ? "FERMÉ" : (a.sens == 1 ? "ACHAT" : "VENTE")).font(.system(size: 8.5, weight: .heavy)).tracking(0.8)
                .padding(.horizontal, 5).padding(.vertical, 1.5)
                .background(or.opacity(0.18), in: Capsule()).foregroundStyle(or).fixedSize()
        }
    }
}

/// Nom de marché court pour les petites cases (CarPlay / Watch)
func nomCourt(_ n: String) -> String {
    let m = n.lowercased()
    if m.contains("argent") || m.contains("silver") || m.contains("xag") { return "ARGENT" }
    if m.contains("or") && !m.contains("ord") || m.contains("gold") || m.contains("xau") { return "OR" }
    if m.contains("btc") || m.contains("bitcoin") { return "BTC" }
    if m.contains("eth") { return "ETH" }
    if m.contains("pétrole") || m.contains("petrole") || m.contains("oil") || m.contains("wti") { return "PÉTROLE" }
    let mot = n.split(separator: " ").first.map(String.init) ?? n
    return String(mot.prefix(8)).uppercased()
}

struct Logo: View {
    let taille: CGFloat
    var body: some View {
        ZStack {
            if let img = LogoBG.image {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                RoundedRectangle(cornerRadius: taille * 0.3, style: .continuous).fill(degradeOr)
                Text("Au").font(.system(size: taille * 0.42, weight: .black, design: .rounded)).foregroundStyle(Color(red: 0.25, green: 0.15, blue: 0.0))
            }
        }
        .frame(width: taille, height: taille)
        .clipShape(RoundedRectangle(cornerRadius: taille * 0.26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: taille * 0.26, style: .continuous).stroke(or.opacity(0.5), lineWidth: 0.8))
        .shadow(color: or.opacity(0.55), radius: taille * 0.25)
    }
}

struct BanniereTrade: View {
    let a: TradeAttributs
    let s: TradeAttributs.ContentState
    var body: some View {
        ZStack {
            GeometryReader { g in      // halos dorés (et vert/rouge selon le gain) derrière
                Circle().fill(or.opacity(0.35)).frame(width: 200).blur(radius: 65).offset(x: -70, y: -90)
                Circle().fill(couleur(s.profit).opacity(0.30)).frame(width: 180).blur(radius: 65).offset(x: g.size.width - 120, y: 20)
            }
            VStack(alignment: .leading, spacing: 10) {
                entete
                ZStack(alignment: .bottomTrailing) {
                    Courbe(points: s.courbe ?? [], hauteur: 38)
                    if let p = pourcent { Text(p).font(.system(size: 10, weight: .bold).monospacedDigit()).foregroundStyle(couleur(s.profit).opacity(0.9)).padding(.bottom, 2) }
                }
                Piste(a: a, s: s, compact: false)
                pied
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
        }
    }

    private var pourcent: String? {
        guard let e = s.equity, e > 0 else { return nil }
        return String(format: "%@%.2f %% du compte", s.profit >= 0 ? "+" : "−", abs(s.profit) / e * 100).replacingOccurrences(of: ".", with: ",")
    }

    private var entete: some View {
        HStack(spacing: 10) {
            Logo(taille: 32)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(s.ferme ? "TRADE FERMÉ" : "TRADE EN DIRECT").font(.system(size: 9.5, weight: .heavy)).tracking(1.5).foregroundStyle(or)
                    if !s.ferme { Circle().fill(vert).frame(width: 5, height: 5).shadow(color: vert, radius: 3) }
                }
                HStack(spacing: 6) {
                    Text(a.nom).font(.system(size: 17, weight: .heavy)).foregroundStyle(.white).lineLimit(1)
                    Text(a.sens == 1 ? "▲ ACHAT" : "▼ VENTE").font(.system(size: 9.5, weight: .heavy))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background((a.sens == 1 ? vert : rouge).opacity(0.18), in: Capsule())
                        .foregroundStyle(a.sens == 1 ? vert : rouge)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 0) {
                Text(Partage.euros(s.profit, signe: true)).font(.system(size: 25, weight: .heavy, design: .rounded))
                    .foregroundStyle(couleur(s.profit)).contentTransition(.numericText(value: s.profit))
                    .shadow(color: couleur(s.profit).opacity(0.5), radius: 8)
                Text(a.nomCompte).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            }
        }
    }

    private var pied: some View {
        HStack(spacing: 10) {
            if let d = s.debut, !s.ferme {
                Label { Text(d, style: .timer).monospacedDigit() } icon: { Image(systemName: "timer") }
            }
            if let t = s.tactique, !t.isEmpty { Label(t, systemImage: s.manuel == true ? "hand.tap.fill" : "cpu") .lineLimit(1) }
            Spacer(minLength: 0)
            if let j = s.jourCompte {
                Text("Auj. " + Partage.euros(j, signe: true)).foregroundStyle(couleur(j)).contentTransition(.numericText(value: j))
            }
        }
        .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
    }
}

/// mini-courbe du gain du trade (s'allonge à chaque mise à jour), remplie en dégradé
struct Courbe: View {
    let points: [Double]
    let hauteur: CGFloat
    var body: some View {
        let pts = points.count >= 2 ? points : [0, points.first ?? 0]
        let mn = min(pts.min() ?? 0, 0), mx = max(pts.max() ?? 0, 0), et = max(mx - mn, 0.01)
        let fin = pts.last ?? 0, c = couleur(fin)
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let xy = { (i: Int, v: Double) in CGPoint(x: w * CGFloat(i) / CGFloat(pts.count - 1), y: h * CGFloat(1 - (v - mn) / et)) }
            let ligne = Path { p in for (i, v) in pts.enumerated() { i == 0 ? p.move(to: xy(i, v)) : p.addLine(to: xy(i, v)) } }
            let zero = h * CGFloat(1 - (0 - mn) / et)
            ZStack {
                Path { p in p.move(to: CGPoint(x: 0, y: zero)); p.addLine(to: CGPoint(x: w, y: zero)) }
                    .stroke(.white.opacity(0.18), style: StrokeStyle(lineWidth: 0.8, dash: [3, 3]))
                Path { p in
                    p.move(to: CGPoint(x: 0, y: zero))
                    for (i, v) in pts.enumerated() { p.addLine(to: xy(i, v)) }
                    p.addLine(to: CGPoint(x: w, y: zero)); p.closeSubpath()
                }.fill(LinearGradient(colors: [c.opacity(0.35), c.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                ligne.stroke(c, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).shadow(color: c.opacity(0.8), radius: 4)
                Circle().fill(c).frame(width: 7, height: 7).shadow(color: c, radius: 5).position(xy(pts.count - 1, fin))
            }
        }.frame(height: hauteur)
    }
}

/// la piste du trade : du stop (rouge) à l'objectif (vert), repère de l'entrée, point lumineux = prix actuel
struct Piste: View {
    let a: TradeAttributs
    let s: TradeAttributs.ContentState
    let compact: Bool
    var texte: Bool = true
    var body: some View {
        VStack(spacing: 5) {
            GeometryReader { g in
                let w = g.size.width
                let k = s.position(s.prix) ?? max(0, min(1, 0.5 + s.avancement(entree: a.entree, sens: a.sens) / 2))
                let e = s.position(a.entree) ?? 0.5
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [rouge.opacity(0.55), .white.opacity(0.15), vert.opacity(0.55)], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 6)
                    // part parcourue depuis l'entrée
                    Capsule().fill(k >= e ? vert : rouge).frame(width: max(3, abs(k - e) * w), height: 6)
                        .offset(x: min(k, e) * w).shadow(color: (k >= e ? vert : rouge).opacity(0.8), radius: 4)
                    Rectangle().fill(.white.opacity(0.9)).frame(width: 2, height: 12).offset(x: e * w - 1)
                    Circle().fill(.white).frame(width: 13, height: 13)
                        .overlay(Circle().stroke(k >= e ? vert : rouge, lineWidth: 3))
                        .shadow(color: (k >= e ? vert : rouge), radius: 6)
                        .offset(x: max(0, min(w - 13, k * w - 6.5)))
                }
            }.frame(height: 14)
            if texte {
                HStack {
                    Text(s.protege ? "🛡️ Stop à l'entrée" : "Stop " + (s.auStop.map { Partage.euros($0, signe: true) } ?? prix(s.sl)))
                        .foregroundStyle(s.protege ? vert : rouge.opacity(0.9))
                    Spacer()
                    Text("Entrée " + prix(a.entree)).foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Text("🏁 " + (s.aObjectif.map { Partage.euros($0, signe: true) } ?? prix(s.tp))).foregroundStyle(vert.opacity(0.95))
                }
                .font(.system(size: compact ? 9.5 : 10.5, weight: .semibold).monospacedDigit())
            }
        }
    }
    private func prix(_ v: Double) -> String { v >= 1000 ? String(format: "%.1f", v) : String(format: "%.2f", v) }
}
