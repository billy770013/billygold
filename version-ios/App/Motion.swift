import SwiftUI

// MARK: - BillyGold 2 : système de motion design (20/11/2026)
// Mêmes couleurs que BillyGold (nuit + or), nouvelle organisation et animations partout.
// « Réduire les animations » d'iOS est respecté : tout devient fixe.

/// Fond vivant : dégradé or du bas, deux nappes de lumière qui dérivent, poussière d'or qui monte.
struct FondVivant: View {
    @Environment(\.accessibilityReduceMotion) private var calme
    var intensite: Double = 1
    /// fixe = pas d'animation (pages poussées, feuilles) : un seul fond animé à l'écran
    var fixe = false
    @State private var economie = ProcessInfo.processInfo.isLowPowerModeEnabled
    var body: some View {
        ZStack {
            Theme.nuit
            RadialGradient(stops: [
                .init(color: Color(red: 1, green: 0.80, blue: 0.40).opacity(0.85), location: 0),
                .init(color: Color(red: 0.86, green: 0.50, blue: 0.10).opacity(0.75), location: 0.22),
                .init(color: Color(red: 0.42, green: 0.21, blue: 0.04).opacity(0.7), location: 0.48),
                .init(color: Theme.nuit, location: 1),
            ], center: UnitPoint(x: 0.5, y: 1.25), startRadius: 0, endRadius: 820)
            if calme || fixe || economie {
                Circle().fill(Theme.orFonce).frame(width: 380).blur(radius: 110).opacity(0.35).offset(x: -120, y: -260)
            } else {
                // 15 images/s suffisent pour une dérive lente (batterie)
                TimelineView(.animation(minimumInterval: 1 / 15)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    ZStack {
                        Circle().fill(Color(red: 1, green: 0.66, blue: 0.16)).frame(width: 400).blur(radius: 110).opacity(0.38 * intensite)
                            .offset(x: -130 + 70 * sin(t / 9), y: -280 + 60 * cos(t / 11))
                        Circle().fill(Color(red: 0.70, green: 0.38, blue: 0.05)).frame(width: 360).blur(radius: 100).opacity(0.40 * intensite)
                            .offset(x: 150 + 50 * cos(t / 13), y: 160 + 80 * sin(t / 10))
                        PoussiereOr(t: t).opacity(intensite)
                    }
                }
            }
            // vignette : les bords restent sombres, le contenu ressort
            RadialGradient(colors: [.clear, .black.opacity(0.55)], center: .center, startRadius: 240, endRadius: 700)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            economie = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}

/// Particules d'or qui montent lentement et scintillent (dessinées en une passe Canvas).
struct PoussiereOr: View {
    let t: Double
    private static let graines: [(x: Double, v: Double, taille: Double, phase: Double)] = (0..<46).map { i in
        var g = SystemRandomNumberGenerator()
        _ = i
        return (Double.random(in: 0...1, using: &g), Double.random(in: 0.010...0.035, using: &g),
                Double.random(in: 1.0...3.2, using: &g), Double.random(in: 0...6.28, using: &g))
    }
    var body: some View {
        Canvas { c, taille in
            for p in Self.graines {
                let y = 1 - ((t * p.v + p.phase).truncatingRemainder(dividingBy: 1.2)) / 1.2
                let x = p.x + 0.03 * sin(t / 3 + p.phase)
                let eclat = 0.35 + 0.65 * (0.5 + 0.5 * sin(t * 2.2 + p.phase * 3))
                let r = CGRect(x: x * taille.width, y: y * taille.height, width: p.taille, height: p.taille)
                c.fill(Path(ellipseIn: r), with: .color(Color(red: 1, green: 0.85, blue: 0.5).opacity(0.55 * eclat)))
                if p.taille > 2.6 {
                    c.fill(Path(ellipseIn: r.insetBy(dx: -3, dy: -3)), with: .color(Theme.or.opacity(0.10 * eclat)))
                }
            }
        }
        .blendMode(.plusLighter)
    }
}

// MARK: - Entrées

/// Apparition en cascade : chaque bloc monte, se dé-floute et apparaît, avec un retard selon son rang.
struct Apparition: ViewModifier {
    let rang: Int
    @State private var vu = false
    @Environment(\.accessibilityReduceMotion) private var calme
    func body(content: Content) -> some View {
        content
            .opacity(vu ? 1 : 0)
            .offset(y: vu || calme ? 0 : 28)
            .scaleEffect(vu || calme ? 1 : 0.97)
            .blur(radius: vu || calme ? 0 : 6)
            .onAppear {
                withAnimation(calme ? .easeOut(duration: 0.2) : .spring(response: 0.6, dampingFraction: 0.82).delay(Double(min(rang, 10)) * 0.06)) { vu = true }
            }
    }
}

/// Défilement : les cartes rétrécissent et s'estompent légèrement en sortant de l'écran.
struct EffetDefilement: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calme
    func body(content: Content) -> some View {
        if calme { content } else { anime(content) }
    }
    private func anime(_ content: Content) -> some View {
        content.scrollTransition(.interactive, axis: .vertical) { v, phase in
            v.scaleEffect(phase.isIdentity ? 1 : 0.94)
             .opacity(phase.isIdentity ? 1 : 0.55)
             .blur(radius: phase.isIdentity ? 0 : 1.5)
        }
    }
}

extension View {
    func apparition(_ rang: Int = 0) -> some View { modifier(Apparition(rang: rang)) }
    func effetDefilement() -> some View { modifier(EffetDefilement()) }
    func brillance(actif: Bool = true) -> some View { modifier(Brillance(actif: actif)) }
}

// MARK: - Or qui brille

/// Reflet qui traverse le contenu en boucle (titres, montants, boutons dorés).
struct Brillance: ViewModifier {
    var actif = true
    @Environment(\.accessibilityReduceMotion) private var calme
    func body(content: Content) -> some View {
        if !actif || calme { content } else {
            content.overlay {
                TimelineView(.animation(minimumInterval: 1 / 20)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.6) / 3.6
                    GeometryReader { g in
                        LinearGradient(colors: [.clear, .white.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: g.size.width * 0.35)
                            .rotationEffect(.degrees(18))
                            .offset(x: -g.size.width * 0.5 + (g.size.width * 2) * t)
                    }
                    .blendMode(.plusLighter)
                }
                .mask(content)
                .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - Chiffres

/// Montant qui roule chiffre par chiffre quand il change (compteur de coffre).
struct Montant: View {
    let valeur: Double
    let devise: String?
    var signe = false
    var decimales = 2
    var taille: CGFloat = 44
    var couleur: Color = .white
    var body: some View {
        Text(Format.argent(valeur, devise, signe: signe, decimales: decimales))
            .font(.system(size: taille, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(couleur)
            .contentTransition(.numericText(value: valeur))
            .animation(.spring(response: 0.6, dampingFraction: 0.8), value: valeur)
            .lineLimit(1).minimumScaleFactor(0.5)
    }
}

/// Couleur d'un résultat (gain vert, perte rouge, zéro neutre).
func couleurPnl(_ v: Double) -> Color { v > 0.004 ? Theme.vert : (v < -0.004 ? Theme.rouge : Theme.doux) }

// MARK: - Orbe du robot

/// Cœur du robot : une sphère dorée qui respire, entourée d'anneaux qui tournent et d'ondes qui partent.
/// vert = actif, orange = en pause, rouge = injoignable.
struct OrbeRobot: View {
    let couleur: Color
    var actif = true
    var taille: CGFloat = 120
    @Environment(\.accessibilityReduceMotion) private var calme
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: calme)) { ctx in
            let t = calme ? 0 : ctx.date.timeIntervalSinceReferenceDate
            let souffle = actif ? 1 + 0.045 * sin(t * 2.1) : 1
            ZStack {
                // ondes
                if actif && !calme {
                    ForEach(0..<3) { i in
                        let p = ((t / 2.6) + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                        Circle().stroke(couleur.opacity(0.55 * (1 - p)), lineWidth: 1.5)
                            .frame(width: taille * (0.75 + 0.7 * p), height: taille * (0.75 + 0.7 * p))
                    }
                }
                // anneau extérieur qui tourne
                Circle()
                    .trim(from: 0, to: 0.72)
                    .stroke(AngularGradient(colors: [Theme.or.opacity(0), Theme.or, Color(red: 1, green: 0.95, blue: 0.75)], center: .center),
                            style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: taille * 0.98, height: taille * 0.98)
                    .rotationEffect(.radians(t * 0.9))
                Circle()
                    .trim(from: 0, to: 0.4)
                    .stroke(couleur.opacity(0.9), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 5]))
                    .frame(width: taille * 0.84, height: taille * 0.84)
                    .rotationEffect(.radians(-t * 1.4))
                // sphère
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 1, green: 0.95, blue: 0.75), Theme.or, Theme.orFonce, Color(red: 0.35, green: 0.18, blue: 0.02)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 2, endRadius: taille * 0.42))
                    .frame(width: taille * 0.62, height: taille * 0.62)
                    .overlay(Circle().fill(couleur.opacity(0.28)).blendMode(.overlay))
                    .shadow(color: Theme.or.opacity(0.75), radius: 18)
                    .shadow(color: couleur.opacity(0.6), radius: 30)
                    .scaleEffect(souffle)
                Image(systemName: "cpu.fill")
                    .font(.system(size: taille * 0.2, weight: .bold))
                    .foregroundStyle(Color(red: 0.3, green: 0.17, blue: 0).opacity(0.85))
                    .scaleEffect(souffle)
            }
            .frame(width: taille * 1.45, height: taille * 1.45)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Courbe qui se dessine

struct CourbeVivante: View {
    let points: [Double]
    var couleurForcee: Color? = nil
    @State private var trace: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var calme
    var body: some View {
        GeometryReader { g in
            let mn = points.min() ?? 0, mx = points.max() ?? 1
            let r = max(mx - mn, 0.01)
            let monte = (points.last ?? 0) >= (points.first ?? 0)
            let couleur = couleurForcee ?? (monte ? Theme.vert : Theme.rouge)
            let pts: [CGPoint] = points.enumerated().map { i, v in
                CGPoint(x: g.size.width * CGFloat(i) / CGFloat(max(points.count - 1, 1)),
                        y: g.size.height - (CGFloat((v - mn) / r) * (g.size.height - 14)) - 7)
            }
            let ligne = Path { p in
                guard let f = pts.first else { return }
                p.move(to: f)
                for (a, b) in zip(pts, pts.dropFirst()) {
                    let m = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                    p.addQuadCurve(to: m, control: a)
                }
                if let l = pts.last { p.addLine(to: l) }
            }
            ZStack {
                Path { p in
                    guard let f = pts.first, let l = pts.last else { return }
                    p.addPath(ligne)
                    p.addLine(to: CGPoint(x: l.x, y: g.size.height))
                    p.addLine(to: CGPoint(x: f.x, y: g.size.height))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [couleur.opacity(0.38), couleur.opacity(0)], startPoint: .top, endPoint: .bottom))
                .mask(Rectangle().frame(width: g.size.width * trace).frame(maxWidth: .infinity, alignment: .leading))
                ligne.trim(from: 0, to: trace)
                    .stroke(couleur, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                    .shadow(color: couleur.opacity(0.8), radius: 6)
                if let l = pts.last, trace >= 0.999 {
                    PointPulse(couleur: couleur).position(l)
                }
            }
        }
        .onAppear { withAnimation(calme ? .none : .easeInOut(duration: 1.4)) { trace = 1 } }
        .onChange(of: points.count) { _, _ in
            if !calme { trace = 0; withAnimation(.easeInOut(duration: 1.0)) { trace = 1 } }
        }
    }
}

struct PointPulse: View {
    let couleur: Color
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var calme
    var body: some View {
        ZStack {
            Circle().fill(couleur.opacity(0.35)).frame(width: on ? 26 : 8, height: on ? 26 : 8).opacity(on ? 0 : 1)
            Circle().fill(couleur).frame(width: 8, height: 8).shadow(color: couleur, radius: 6)
        }
        .onAppear { if !calme { withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { on = true } } }
    }
}

// MARK: - Jauges

/// Arc de progression animé (perte du jour vs perte max, taux de réussite…).
struct Arc: View {
    let valeur: Double   // 0…1
    let couleur: Color
    var epaisseur: CGFloat = 10
    @State private var v: Double = 0
    var body: some View {
        ZStack {
            Circle().trim(from: 0.12, to: 0.88).stroke(.white.opacity(0.09), style: StrokeStyle(lineWidth: epaisseur, lineCap: .round))
            Circle().trim(from: 0.12, to: 0.12 + 0.76 * min(max(v, 0), 1))
                .stroke(LinearGradient(colors: [couleur.opacity(0.7), couleur], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: epaisseur, lineCap: .round))
                .shadow(color: couleur.opacity(0.7), radius: 6)
        }
        .rotationEffect(.degrees(90))
        .onAppear { withAnimation(.spring(response: 1.1, dampingFraction: 0.8).delay(0.2)) { v = valeur } }
        .onChange(of: valeur) { _, n in withAnimation(.spring(response: 0.8, dampingFraction: 0.8)) { v = n } }
    }
}

/// Barre stop → prix → objectif d'une position, avec le curseur du prix qui glisse.
struct RailPosition: View {
    let p: PositionM
    @State private var x: CGFloat = 0.5
    var body: some View {
        let prix = p.prix ?? p.entree
        let bas = min(p.sl > 0 ? p.sl : prix, p.tp > 0 ? p.tp : prix, prix, p.entree)
        let haut = max(p.sl > 0 ? p.sl : prix, p.tp > 0 ? p.tp : prix, prix, p.entree)
        let span = max(haut - bas, 0.0001)
        // 0 = stop, 1 = objectif (quel que soit le sens)
        let pos: (Double) -> CGFloat = { v in
            let r = CGFloat((v - bas) / span)
            return p.sens == 1 ? r : 1 - r
        }
        let cible = p.sl > 0 && p.tp > 0 ? pos(prix) : 0.5
        let entree = p.sl > 0 && p.tp > 0 ? pos(p.entree) : 0.5
        return VStack(spacing: 6) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [Theme.rouge.opacity(0.55), .white.opacity(0.10), Theme.vert.opacity(0.55)], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 6)
                    Rectangle().fill(.white.opacity(0.7)).frame(width: 2, height: 14).offset(x: g.size.width * entree - 1)
                    Circle().fill(.white).frame(width: 14, height: 14)
                        .shadow(color: (cible >= entree ? Theme.vert : Theme.rouge).opacity(0.9), radius: 8)
                        .offset(x: g.size.width * x - 7)
                }
                .frame(height: 16)
            }
            .frame(height: 16)
            HStack {
                Text("Stop \(Format.prix(p.sl))").foregroundStyle(Theme.rouge.opacity(0.9))
                Spacer()
                Text("Entrée \(Format.prix(p.entree))").foregroundStyle(Theme.doux)
                Spacer()
                Text("Objectif \(p.tp > 0 ? Format.prix(p.tp) : "—")").foregroundStyle(Theme.vert.opacity(0.9))
            }
            .font(.caption2.weight(.semibold)).monospacedDigit()
        }
        .onAppear { withAnimation(.spring(response: 1, dampingFraction: 0.75).delay(0.25)) { x = min(max(cible, 0), 1) } }
        .onChange(of: cible) { _, n in withAnimation(.spring(response: 0.7, dampingFraction: 0.8)) { x = min(max(n, 0), 1) } }
    }
}

// MARK: - Boutons

/// Bouton plein en or massif : pression = enfoncement + éclat.
struct BoutonOr: ButtonStyle {
    var danger = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .heavy, design: .rounded))
            .foregroundStyle(danger ? .white : Theme.encre)
            .padding(.horizontal, 18).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background {
                Capsule().fill(danger ? AnyShapeStyle(LinearGradient(colors: [Color(red: 0.85, green: 0.16, blue: 0.14), Color(red: 0.62, green: 0.06, blue: 0.08)], startPoint: .top, endPoint: .bottom))
                                      : AnyShapeStyle(Theme.degradeOr))
                Capsule().fill(LinearGradient(colors: [.white.opacity(0.45), .clear], startPoint: .top, endPoint: .center)).padding(2)
            }
            .shadow(color: (danger ? Theme.rouge : Theme.or).opacity(configuration.isPressed ? 0.9 : 0.45), radius: configuration.isPressed ? 18 : 10, y: 4)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

/// Carte qui s'incline en 3D sous le doigt.
struct Incline: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.965 : 1)
            .rotation3DEffect(.degrees(configuration.isPressed ? 4 : 0), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
            .brightness(configuration.isPressed ? 0.04 : 0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Titres de section

struct TitreSection: View {
    let titre: String
    var icone: String? = nil
    var action: (String, () -> Void)? = nil
    var body: some View {
        HStack(spacing: 8) {
            if let icone {
                Image(systemName: icone).font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.or)
                    .frame(width: 26, height: 26).background(Theme.or.opacity(0.14), in: Circle())
            }
            Text(titre).font(.system(size: 19, weight: .bold, design: .rounded)).foregroundStyle(.white)
            Spacer()
            if let action {
                Button(action.0, action: action.1).font(.footnote.weight(.bold)).foregroundStyle(Theme.or)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
        }
        .padding(.top, 10)
    }
}

/// Bandeau de message (réponse du robot) qui tombe du haut et part tout seul.
struct Toast: View {
    let texte: String
    var icone = "paperplane.fill"
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icone).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.encre)
                .frame(width: 30, height: 30).background(Theme.degradeOr, in: Circle())
            Text(texte).font(.footnote.weight(.semibold)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.or.opacity(0.45), lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
    }
}
