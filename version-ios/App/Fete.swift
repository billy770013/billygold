import SwiftUI
import UIKit

/// Pluie de pièces d'or + carte « +xx € » quand un trade du robot se ferme en gain.
struct Fete: View {
    @EnvironmentObject var moteur: Moteur
    @State private var visible = false
    @State private var tombe = false
    @State private var montant = 0.0
    @State private var detail = ""
    @State private var pieces: [Piece] = []

    struct Piece: Identifiable {
        let id = UUID()
        let x: CGFloat, taille: CGFloat, delai: Double, duree: Double, tours: Double
    }

    var body: some View {
        GeometryReader { g in
            ZStack {
                if visible {
                    ForEach(pieces) { p in
                        Image(systemName: "dollarsign.circle.fill")
                            .font(.system(size: p.taille))
                            .foregroundStyle(Theme.degradeOr)
                            .shadow(color: Theme.or.opacity(0.6), radius: 6)
                            .rotation3DEffect(.degrees(tombe ? p.tours * 360 : 0), axis: (x: 0, y: 1, z: 0))
                            .position(x: p.x * g.size.width, y: tombe ? g.size.height + 60 : -60)
                            .animation(.easeIn(duration: p.duree).delay(p.delai), value: tombe)
                    }
                    VStack(spacing: 6) {
                        Text("Trade gagnant").font(.subheadline.weight(.bold)).foregroundStyle(Color(red: 0.24, green: 0.15, blue: 0))
                        Text(Format.argent(montant, moteur.etat?.devise, signe: true, decimales: 2))
                            .font(.system(size: 40, weight: .heavy)).monospacedDigit().foregroundStyle(Color(red: 0.24, green: 0.15, blue: 0))
                        if !detail.isEmpty {
                            Text(detail).font(.caption.weight(.semibold)).foregroundStyle(Color(red: 0.24, green: 0.15, blue: 0).opacity(0.75))
                        }
                    }
                    .padding(.horizontal, 30).padding(.vertical, 22)
                    .background(Theme.degradeOr, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .shadow(color: Theme.or.opacity(0.7), radius: 30)
                    .scaleEffect(tombe ? 1 : 0.3)
                    .opacity(tombe ? 1 : 0)
                    .animation(.spring(response: 0.45, dampingFraction: 0.6), value: tombe)
                    .position(x: g.size.width / 2, y: g.size.height * 0.42)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onChange(of: moteur.etat?.trades?.first?.t) { _, _ in verifier() }
        .onAppear { verifier() }
    }

    private func verifier() {
        guard let trades = moteur.etat?.trades, let dernier = trades.map(\.t).max() else { return }
        let cle = "fete_dernier_t"
        let vu = UserDefaults.standard.integer(forKey: cle)
        UserDefaults.standard.set(max(vu, dernier), forKey: cle)
        guard vu > 0 else { return }  // premier lancement : on ne fête pas l'historique
        let nouveaux = trades.filter { $0.t > vu }
        let total = nouveaux.reduce(0) { $0 + $1.pnl }
        guard !nouveaux.isEmpty, total > 0, !visible else { return }
        montant = total
        let tacs = Array(Set(nouveaux.compactMap(\.tactique))).sorted()
        detail = tacs.isEmpty ? "Or" : "Or · " + tacs.joined(separator: " · ")
        lancer()
    }

    private func lancer() {
        pieces = (0..<34).map { _ in
            Piece(x: .random(in: 0.04...0.96), taille: .random(in: 22...40), delai: .random(in: 0...0.9),
                  duree: .random(in: 1.4...2.4), tours: .random(in: 1...4))
        }
        tombe = false
        visible = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { tombe = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.8) {
            withAnimation(.easeOut(duration: 0.4)) { visible = false }
            tombe = false
        }
    }
}
