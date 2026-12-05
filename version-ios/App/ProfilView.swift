import SwiftUI

/// Profil (ouvert par l'avatar) : qui est connecté, l'abonnement, et toutes les rubriques de réglages.
struct ProfilView: View {
    @EnvironmentObject var moteur: Moteur
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var fermer

    private struct Rubrique: Identifiable {
        let id: String; let titre: String; let icone: String; let couleurs: [Color]; let etat: String
    }

    private var rubriques: [Rubrique] {
        let r = moteur.reglages
        var l = [
            Rubrique(id: "Robot", titre: "Robot", icone: "cpu.fill", couleurs: [Color(red: 1, green: 0.86, blue: 0.45), Theme.orFonce],
                     etat: r.actif ? "Actif · \(r.mode == "equipe" ? "équipe" : "simple")" : "En pause"),
            Rubrique(id: "Risque", titre: "Risque", icone: "shield.lefthalf.filled", couleurs: [Color(red: 0.45, green: 0.62, blue: 1), Color(red: 0.2, green: 0.36, blue: 0.95)],
                     etat: "\(Format.pct(r.risque_pct, decimales: 1)) par trade · max \(Format.pct(r.perte_max_jour_pct, decimales: 0))/jour"),
            Rubrique(id: "Filtres", titre: "Filtres", icone: "line.3.horizontal.decrease.circle.fill", couleurs: [Color(red: 0.75, green: 0.5, blue: 1), Color(red: 0.5, green: 0.25, blue: 0.95)],
                     etat: [r.pause_annonces ? "pause annonces" : nil, r.horaires.actif ? "\(r.horaires.debut) h → \(r.horaires.fin) h" : nil].compactMap { $0 }.joined(separator: " · ").ifVide("Aucun filtre")),
            Rubrique(id: "Notifications", titre: "Alertes", icone: "bell.badge.fill", couleurs: [Color(red: 1, green: 0.55, blue: 0.4), Color(red: 0.95, green: 0.3, blue: 0.25)],
                     etat: r.alertes ? "Activées" : "Coupées"),
            Rubrique(id: "Urgence", titre: "Urgence", icone: "exclamationmark.octagon.fill", couleurs: [Color(red: 1, green: 0.4, blue: 0.4), Color(red: 0.8, green: 0.1, blue: 0.15)],
                     etat: "Tout fermer · tout couper"),
            Rubrique(id: "Mon compte", titre: "Mon compte", icone: "person.crop.circle.fill", couleurs: [Color(red: 0.55, green: 0.85, blue: 0.45), Color(red: 0.2, green: 0.65, blue: 0.3)],
                     etat: "\(session.comptes.count) compte(s) MT5 · déconnexion"),
        ]
        if session.estBilly {
            l.append(Rubrique(id: "Messages", titre: "Messages", icone: "bubble.left.and.bubble.right.fill",
                              couleurs: [Color(red: 0.4, green: 0.8, blue: 1), Color(red: 0.15, green: 0.5, blue: 0.95)],
                              etat: session.adminMessages > 0 ? "\(session.adminMessages) nouveau(x) message(s)" : "Messages des utilisateurs"))
        } else {
            l.append(Rubrique(id: "Aide", titre: "J’ai un problème", icone: "lifepreserver.fill",
                              couleurs: [Color(red: 0.4, green: 0.8, blue: 1), Color(red: 0.15, green: 0.5, blue: 0.95)],
                              etat: session.aideNonLus > 0 ? "Billy t’a répondu" : "Écrire à Billy"))
        }
        if session.estBilly {
            l.append(Rubrique(id: "Admin", titre: "Admin", icone: "crown.fill", couleurs: [Color(red: 1, green: 0.8, blue: 0.3), Color(red: 0.9, green: 0.45, blue: 0.1)],
                              etat: "Tous les utilisateurs et robots"))
        }
        return l
    }

    var body: some View {
        NavigationStack {
            ZStack {
                FondVivant(intensite: 0.8)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        carteProfil.apparition(0)
                        Etiquette("Réglages").padding(.top, 8).padding(.leading, 4).apparition(1)
                        ForEach(Array(rubriques.enumerated()), id: \.element.id) { i, r in
                            NavigationLink(value: r.id) { ligne(r) }
                                .buttonStyle(Incline())
                                .apparition(2 + i)
                        }
                        Text("BillyGold 2. Le passé ne garantit pas l'avenir ; le trading comporte des risques de perte.")
                            .font(.caption2).foregroundStyle(Theme.tresDoux).padding(.top, 8)
                    }
                    .padding(18)
                }
                .scrollIndicators(.hidden)
            }
            .navigationDestination(for: String.self) { id in
                if id == "Admin" { AdminView() }
                else if id == "Messages" { AdminMessages().onDisappear { Task { await session.rafraichir() } } }
                else if id == "Aide" { AideView().onDisappear { Task { await session.rafraichir() } } }
                else { ReglagesView(rubrique: id) }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { fermer() } label: {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .heavy)).foregroundStyle(Theme.encre)
                            .frame(width: 32, height: 32).background(Theme.degradeOr, in: Circle())
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Fermer")
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .tint(Theme.or)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
    }

    private var carteProfil: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle().fill(Theme.degradeOr).frame(width: 86, height: 86)
                    .shadow(color: Theme.or.opacity(0.7), radius: 20)
                Text(String(session.identifiant.prefix(1)).uppercased())
                    .font(.system(size: 40, weight: .black, design: .rounded)).foregroundStyle(Theme.encre)
            }
            .brillance()
            Text(session.identifiant).font(.title2.weight(.heavy)).foregroundStyle(.white)
            HStack(spacing: 8) {
                Text("\(moteur.compte.emoji) \(moteur.compte.nom) · compte \(moteur.motCompte)")
                    .font(.footnote.weight(.semibold)).foregroundStyle(moteur.estReel ? Theme.rouge : Theme.doux)
                if let a = session.abonnement {
                    Text(a.gratuit == true ? "Offert" : (a.actif == true ? "Abonné" : "Inactif"))
                        .font(.caption.weight(.heavy)).foregroundStyle(Theme.encre)
                        .padding(.horizontal, 10).padding(.vertical, 5).background(Theme.degradeOr, in: Capsule())
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .verre(30)
    }

    private func ligne(_ r: Rubrique) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LinearGradient(colors: r.couleurs, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: r.couleurs.last!.opacity(0.55), radius: 10, y: 4)
                Image(systemName: r.icone).font(.system(size: 19, weight: .semibold)).foregroundStyle(.white)
            }
            .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(r.titre).font(.headline).foregroundStyle(.white)
                Text(r.etat).font(.caption.weight(.semibold))
                    .foregroundStyle((r.id == "Messages" && session.adminMessages > 0) || (r.id == "Aide" && session.aideNonLus > 0) ? Theme.or : Theme.doux).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.or)
        }
        .padding(14)
        .verre(22)
    }
}

private extension String {
    func ifVide(_ autre: String) -> String { isEmpty ? autre : self }
}
