import SwiftUI

/// Bandeau « Nouvelle version » en motion design (16/11/2026) : une pièce d'or frappée.
/// Arrivée en chute avec rebond + flou qui se dissipe, coulée d'or qui tourne sur le bord, reflet qui balaie la carte,
/// pièce qui respire avec sa flèche qui rebondit, étincelles qui montent, bouton « Installer » qui brille.
struct BandeauMaj: View {
    let date: String
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var calme
    @State private var arrive = false
    @State private var appuye = false
    @State private var lance = false

    private let orClair = Color(red: 1.0, green: 0.88, blue: 0.55)
    private let orVif = Color(red: 1.0, green: 0.76, blue: 0.24)
    private let orFonce = Color(red: 0.72, green: 0.43, blue: 0.06)
    private let encre = Color(red: 0.13, green: 0.08, blue: 0.01)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: calme)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            carte(t)
        }
        .scaleEffect(arrive ? (appuye ? 0.97 : 1) : 0.92)
        .offset(y: arrive ? 0 : -46)
        .opacity(arrive ? 1 : 0)
        .blur(radius: arrive ? 0 : 10)
        .onAppear {
            withAnimation(calme ? .easeOut(duration: 0.2) : .spring(response: 0.62, dampingFraction: 0.62).delay(0.15)) { arrive = true }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: lance)
        .onTapGesture { installer() }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Nouvelle version de BillyGold disponible")
        .accessibilityHint("Touche pour l'installer")
        .accessibilityAddTraits(.isButton)
    }

    private func installer() {
        guard !lance else { return }
        withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { appuye = true }
        lance = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { appuye = false }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { action() }
    }

    // MARK: carte
    private func carte(_ t: Double) -> some View {
        let forme = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return HStack(spacing: 14) {
            piece(t)
            VStack(alignment: .leading, spacing: 3) {
                Text("NOUVELLE VERSION")
                    .font(.system(size: 11, weight: .heavy)).tracking(1.6)
                    .foregroundStyle(orVif)
                Text(lance ? "Ouverture de l'installation…" : "BillyGold est prêt à évoluer")
                    .font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    .contentTransition(.opacity)
                Text(date.isEmpty ? "Touche pour l'installer" : "Publiée \(date)")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            boutonInstaller(t)
        }
        .padding(.vertical, 14).padding(.leading, 14).padding(.trailing, 12)
        .background {
            ZStack {
                // fond nuit chaude + halo doré qui respire derrière la pièce
                forme.fill(LinearGradient(colors: [Color(red: 0.10, green: 0.07, blue: 0.02), Color(red: 0.05, green: 0.035, blue: 0.01)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                RadialGradient(colors: [orVif.opacity(0.32 + 0.10 * sin(t * 1.6)), .clear], center: .init(x: 0.12, y: 0.5),
                               startRadius: 2, endRadius: 150)
                    .clipShape(forme)
                etincelles(t).clipShape(forme)
                reflet(t).clipShape(forme)
            }
        }
        .overlay {
            // coulée d'or qui tourne sur le bord
            forme.strokeBorder(
                AngularGradient(colors: [orFonce.opacity(0.2), orClair, orVif, orFonce.opacity(0.2), orFonce.opacity(0.2), orClair.opacity(0.7), orFonce.opacity(0.2)],
                                center: .center, angle: .degrees(calme ? 0 : t * 60)),
                lineWidth: 1.6)
        }
        .shadow(color: orVif.opacity(0.28 + 0.08 * sin(t * 1.6)), radius: 18, y: 6)
        .contentShape(forme)
    }

    // MARK: pièce d'or frappée (anneaux + flèche qui rebondit)
    private func piece(_ t: Double) -> some View {
        let respire = calme ? 1 : 1 + 0.035 * sin(t * 2.2)
        let tourne = calme ? 0 : sin(t * 0.9) * 14
        return ZStack {
            Circle().fill(RadialGradient(colors: [orClair, orVif, orFonce], center: .init(x: 0.35, y: 0.3), startRadius: 1, endRadius: 30))
            Circle().strokeBorder(orFonce.opacity(0.9), lineWidth: 2.2).padding(3)
            Circle().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.8).padding(6)
            // onde qui part de la pièce
            Circle().stroke(orVif.opacity(calme ? 0 : 0.6 * (1 - onde(t))), lineWidth: 1.4)
                .scaleEffect(1 + 0.55 * onde(t))
            Image(systemName: lance ? "checkmark" : "arrow.down")
                .font(.system(size: 20, weight: .black))
                .foregroundStyle(encre)
                .offset(y: calme || lance ? 0 : -2.5 * abs(sin(t * 3.2)))
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(width: 50, height: 50)
        .scaleEffect(respire)
        .rotation3DEffect(.degrees(tourne), axis: (x: 0, y: 1, z: 0))
    }

    private func onde(_ t: Double) -> Double { (t.truncatingRemainder(dividingBy: 2.4)) / 2.4 }

    // MARK: bouton « Installer »
    private func boutonInstaller(_ t: Double) -> some View {
        Text(lance ? "…" : "Installer")
            .font(.system(size: 14, weight: .heavy))
            .foregroundStyle(encre)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background {
                Capsule().fill(LinearGradient(colors: [orClair, orVif, orFonce], startPoint: .top, endPoint: .bottom))
                    .overlay {
                        // brillance qui traverse le bouton
                        GeometryReader { g in
                            let x = calme ? -1.0 : ((t * 0.55).truncatingRemainder(dividingBy: 1.6) - 0.3)
                            LinearGradient(colors: [.clear, .white.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: g.size.width * 0.45)
                                .rotationEffect(.degrees(20))
                                .offset(x: g.size.width * x)
                        }
                        .clipShape(Capsule())
                    }
                    .overlay(Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 0.8))
            }
            .shadow(color: orVif.opacity(0.5), radius: 8, y: 2)
    }

    // MARK: reflet qui balaie toute la carte toutes les ~3 s
    private func reflet(_ t: Double) -> some View {
        GeometryReader { g in
            let cycle = (t.truncatingRemainder(dividingBy: 3.2)) / 3.2
            let x = calme ? -2.0 : cycle * 2.4 - 0.7
            LinearGradient(colors: [.clear, orClair.opacity(0.16), .white.opacity(0.22), orClair.opacity(0.16), .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: g.size.width * 0.35)
                .rotationEffect(.degrees(18))
                .offset(x: g.size.width * x, y: 0)
                .blendMode(.plusLighter)
        }
        .allowsHitTesting(false)
    }

    // MARK: étincelles dorées qui montent depuis la pièce
    private func etincelles(_ t: Double) -> some View {
        Canvas { ctx, taille in
            guard !calme else { return }
            for i in 0..<14 {
                let graine = Double(i) * 1.618
                let vie = 2.2 + (graine.truncatingRemainder(dividingBy: 1.3))
                let k = ((t + graine * 0.7).truncatingRemainder(dividingBy: vie)) / vie     // 0 -> 1
                let x = 39 + sin(graine * 3 + k * 4) * (10 + 22 * k) + Double(i % 3) * 8
                let y = taille.height * (0.78 - 0.85 * k)
                let r = 1.6 * (1 - k) + 0.5
                let a = sin(k * .pi) * 0.9
                let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                ctx.fill(Path(ellipseIn: rect.insetBy(dx: -r * 1.6, dy: -r * 1.6)), with: .color(orVif.opacity(a * 0.25)))
                ctx.fill(Path(ellipseIn: rect), with: .color(orClair.opacity(a)))
            }
        }
        .allowsHitTesting(false)
    }
}
