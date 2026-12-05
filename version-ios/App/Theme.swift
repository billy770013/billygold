import SwiftUI

/// Même langage visuel que BillyCam (verre liquide + lueur animée), en version or.
enum Theme {
    static let nuit = Color(red: 0.06, green: 0.04, blue: 0.015)
    static let or = Color(red: 1.0, green: 0.78, blue: 0.29)
    static let orFonce = Color(red: 0.86, green: 0.55, blue: 0.10)
    static let vert = Color(red: 0.19, green: 0.82, blue: 0.35)
    static let rouge = Color(red: 1.0, green: 0.27, blue: 0.23)
    static let orange = Color(red: 1.0, green: 0.62, blue: 0.04)
    static let doux = Color.white.opacity(0.62)
    static let tresDoux = Color.white.opacity(0.58)
    /// texte sombre posé sur l'or
    static let encre = Color(red: 0.22, green: 0.13, blue: 0.0)
    static var degradeOr: LinearGradient {
        LinearGradient(colors: [Color(red: 1, green: 0.86, blue: 0.45), orFonce], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Fond or animé façon verre liquide (même ambiance que BillyCam, teinte or).
struct FondOr: View {
    // BillyGold 2 : le fond vivant remplace l'ancien
    var body: some View { FondVivant() }
}
struct FondOrAncien: View {
    @State private var bouge = false
    var body: some View {
        ZStack {
            Theme.nuit
            RadialGradient(stops: [
                .init(color: Color(red: 1, green: 0.86, blue: 0.48), location: 0),
                .init(color: Color(red: 0.98, green: 0.66, blue: 0.16), location: 0.16),
                .init(color: Color(red: 0.80, green: 0.42, blue: 0.06), location: 0.32),
                .init(color: Color(red: 0.48, green: 0.24, blue: 0.04), location: 0.52),
                .init(color: Color(red: 0.22, green: 0.11, blue: 0.03), location: 0.72),
                .init(color: Theme.nuit, location: 1),
            ], center: UnitPoint(x: 0.5, y: 1.1), startRadius: 0, endRadius: 900)
            Circle().fill(Color(red: 1, green: 0.62, blue: 0.12)).frame(width: 420).blur(radius: 95).opacity(0.45)
                .offset(x: bouge ? -60 : -160, y: bouge ? 120 : 220)
            Circle().fill(Color(red: 0.75, green: 0.42, blue: 0.05)).frame(width: 360).blur(radius: 95).opacity(0.45)
                .offset(x: bouge ? 170 : 120, y: bouge ? -300 : -240)
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(.easeInOut(duration: 20).repeatForever(autoreverses: true)) { bouge = true } }
    }
}

/// Carte en verre : vrai Liquid Glass sur iOS 26, matériau flou avant.
/// 15/11 : même rendu sur TOUS les iPhone (le verre d'Apple devenait noir chez Billy avec « Réduire la transparence » /
/// verre « Teinté ») -> verre dessiné par l'app : voile clair translucide + reflet + liseré, le fond or se voit à travers.
struct Verre: ViewModifier {
    var rayon: CGFloat = 26
    func body(content: Content) -> some View {
        let forme = RoundedRectangle(cornerRadius: rayon, style: .continuous)
        content
            .background {
                forme.fill(LinearGradient(colors: [Color(red: 0.16, green: 0.10, blue: 0.03).opacity(0.82), Color(red: 0.07, green: 0.045, blue: 0.015).opacity(0.88)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                forme.fill(LinearGradient(colors: [Theme.or.opacity(0.10), .clear], startPoint: .top, endPoint: .center))
            }
            .overlay {
                forme.stroke(LinearGradient(colors: [Theme.or.opacity(0.55), Theme.or.opacity(0.08), Theme.or.opacity(0.28)],
                                            startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
    }
}

extension View {
    func verre(_ rayon: CGFloat = 26) -> some View { modifier(Verre(rayon: rayon)) }
    /// Carte standard : marge intérieure + verre.
    func carte(_ padding: CGFloat = 18) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading).verre()
    }
}

/// Bouton pilule en verre avec effet ressort (comme BillyCam).
struct BoutonVerre: ButtonStyle {
    var teinte: Color? = nil
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(teinte?.opacity(0.85) ?? .white.opacity(0.14), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.22), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

struct Pastille: View {
    let couleur: Color
    var pulse = false
    @State private var on = false
    var body: some View {
        Circle().fill(couleur).frame(width: 9, height: 9)
            .shadow(color: pulse ? couleur : .clear, radius: 6)
            .opacity(pulse && on ? 0.35 : 1)
            .onAppear { if pulse { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { on = true } } }
    }
}

struct Etiquette: View {
    let texte: String
    init(_ t: String) { texte = t }
    var body: some View {
        Text(texte.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(Theme.doux)
    }
}

/// Puce de sélection en verre (pour les choix 30 min / 1 h / 4 h, risque…).
struct Puce: View {
    let texte: String
    let choisi: Bool
    var body: some View {
        Text(texte)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(choisi ? Color(red: 0.2, green: 0.12, blue: 0) : .white)
            .padding(.vertical, 10).frame(maxWidth: .infinity)
            .background(choisi ? AnyShapeStyle(Theme.degradeOr) : AnyShapeStyle(Color.white.opacity(0.10)), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(choisi ? 0 : 0.18), lineWidth: 1))
    }
}

/// Courbe de la valeur du compte.
struct Courbe: View {
    let points: [Double]
    var body: some View {
        GeometryReader { g in
            let mn = points.min() ?? 0, mx = points.max() ?? 1
            let r = max(mx - mn, 0.01)
            let monte = (points.last ?? 0) >= (points.first ?? 0)
            let couleur = monte ? Theme.vert : Theme.rouge
            let pts: [CGPoint] = points.enumerated().map { i, v in
                CGPoint(x: g.size.width * CGFloat(i) / CGFloat(max(points.count - 1, 1)),
                        y: g.size.height - (CGFloat((v - mn) / r) * (g.size.height - 8)) - 4)
            }
            ZStack {
                Path { p in
                    guard let f = pts.first, let l = pts.last else { return }
                    p.move(to: CGPoint(x: f.x, y: g.size.height))
                    pts.forEach { p.addLine(to: $0) }
                    p.addLine(to: CGPoint(x: l.x, y: g.size.height))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [couleur.opacity(0.35), couleur.opacity(0)], startPoint: .top, endPoint: .bottom))
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: f); pts.dropFirst().forEach { p.addLine(to: $0) }
                }
                .stroke(couleur, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

/// Compte à rebours jusqu'à la prochaine analyse du robot (fin de bougie), mis à jour chaque seconde.
struct CompteARebours: View {
    let cible: Int?
    var compact = false
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let reste = Double(cible ?? 0) - ctx.date.timeIntervalSince1970
            if compact {
                Text(cible == nil ? "—" : (reste > 0 ? CompteARebours.duree(reste) : "en cours"))
                    .font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.or)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "timer").font(.title3).foregroundStyle(Theme.or)
                    VStack(alignment: .leading, spacing: 2) {
                        if let c = cible, reste > 0 {
                            Text("Prochaine analyse dans \(CompteARebours.duree(reste))")
                                .font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(.white)
                            Text("à \(Format.heure(c, "HH:mm")) · le robot n'entre que si le signal est confirmé")
                                .font(.caption).foregroundStyle(Theme.doux)
                        } else if cible != nil {
                            Text("Analyse en cours…").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                            Text("Le marché vient de clôturer une bougie (ou il est fermé).").font(.caption).foregroundStyle(Theme.doux)
                        } else {
                            Text("Calcul de la prochaine analyse…").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.doux)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
    static func duree(_ s: Double) -> String {
        let t = Int(s)
        let h = t / 3600, m = (t % 3600) / 60, sec = t % 60
        return h > 0 ? String(format: "%d h %02d min %02d s", h, m, sec) : String(format: "%d min %02d s", m, sec)
    }
}
