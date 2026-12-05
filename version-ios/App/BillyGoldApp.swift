import SwiftUI

// BillyGold 2 (20/11/2026) : nouvelle organisation complète.
// 4 espaces (Accueil · Marché · Robot · Bilan) + bouton d'actions au centre + profil/réglages dans l'avatar.

@main
struct BillyGoldApp: App {
    @StateObject private var moteur = Moteur()
    @StateObject private var maj = MiseAJour()
    @StateObject private var session = Session()
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegue   // 21/11 : notifications « messages »
    @Environment(\.scenePhase) private var phase
    @State private var lance = true
    init() { Notifs.enregistrer() }
    var body: some Scene {
        WindowGroup {
            ZStack {
                if !session.connecte {
                    EcranConnexion().environmentObject(session)
                        .transition(.opacity.combined(with: .scale(scale: 1.04)))
                } else if session.bloque {
                    EcranAbonnement().environmentObject(session)
                } else {
                    Racine()
                        .environmentObject(moteur)
                        .environmentObject(maj)
                        .environmentObject(session)
                        .onChange(of: phase) { _, p in
                            if p == .background { Notifs.planifier() }
                            if p == .active { maj.verifier() }
                        }
                        .task {
                            Notifs.demanderAutorisation()
                            AppDelegate.demanderJeton()
                            Live.demarrer()
                            Notifs.planifier()
                            maj.verifier()
                            var tours = 0
                            while !Task.isCancelled {
                                tours += 1
                                if tours % 15 == 0 { maj.verifier() }
                                await moteur.charger()
                                try? await Task.sleep(nanoseconds: 20_000_000_000)
                            }
                        }
                        .onAppear { moteur.changerCompte(); Task { await session.rafraichir() } }
                        .onReceive(NotificationCenter.default.publisher(for: .abonnementFini)) { _ in Task { await session.rafraichir() } }
                }
                if lance {
                    Lancement { lance = false }.zIndex(10)
                }
            }
            .animation(.spring(response: 0.6, dampingFraction: 0.85), value: session.connecte)
            .tint(Theme.or)
            .preferredColorScheme(.dark)
        }
    }
}

// MARK: - Les 4 espaces

enum Espace: String, CaseIterable, Identifiable {
    case accueil, marche, robot, bilan
    var id: String { rawValue }
    var titre: String { ["accueil": "Accueil", "marche": "Marché", "robot": "Robot", "bilan": "Bilan"][rawValue]! }
    var icone: String {
        switch self {
        case .accueil: return "house.fill"
        case .marche: return "chart.xyaxis.line"
        case .robot: return "cpu.fill"
        case .bilan: return "chart.bar.xaxis"
        }
    }
}

/// Navigation entre espaces depuis n'importe quel écran (ex. « Tout voir » de l'accueil → Bilan).
final class Navigation: ObservableObject {
    @Published var espace: Espace = .accueil
    @Published var profil = false
    @Published var actions = false
    func aller(_ e: Espace) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { espace = e }
    }
}

struct Racine: View {
    @EnvironmentObject var moteur: Moteur
    @EnvironmentObject var session: Session
    @StateObject private var nav = Navigation()
    @State private var toast: String?
    @State private var precedent: Espace = .accueil
    @State private var aideOuverte = false
    @Environment(\.accessibilityReduceMotion) private var calme

    var body: some View {
        ZStack(alignment: .bottom) {
            FondVivant()
            Group {
                switch nav.espace {
                case .accueil: AccueilView()
                case .marche: MarcheEspace()
                case .robot: RobotEspace()
                case .bilan: BilanView()
                }
            }
            .id(nav.espace)
            .transition(transitionEspace)

            // voile quand le menu d'actions est ouvert
            if nav.actions {
                Color.black.opacity(0.55).ignoresSafeArea()
                    .onTapGesture { withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { nav.actions = false } }
                    .accessibilityLabel("Fermer le menu d'actions")
                    .accessibilityAddTraits(.isButton)
                    .transition(.opacity)
            }
            MenuActions().padding(.bottom, 110)
            BarreEspaces().padding(.horizontal, 14).padding(.bottom, 6)
        }
        .overlay(alignment: .top) {
            if let t = toast {
                Toast(texte: t)
                    .padding(.horizontal, 14).padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.9)))
                    .onTapGesture { withAnimation { toast = nil; moteur.message = nil } }
            }
        }
        .overlay { Fete() }
        .sheet(isPresented: $nav.profil) { ProfilView().environmentObject(moteur).environmentObject(session) }
        .sheet(isPresented: $aideOuverte) {
            NavigationStack { if session.estBilly { AdminMessages() } else { AideView() } }
                .onDisappear { Task { await session.rafraichir() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .ouvrirAide)) { _ in nav.profil = false; aideOuverte = true }
        .environmentObject(nav)
        .onChange(of: moteur.message) { _, m in
            guard let m else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { toast = m }
            Task {
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                if toast == m { withAnimation(.easeOut(duration: 0.3)) { toast = nil; moteur.message = nil } }
            }
        }
        .onChange(of: nav.espace) { a, _ in precedent = a }
        .sensoryFeedback(.selection, trigger: nav.espace)
    }

    /// on glisse vers la gauche quand on va vers un espace plus à droite, et inversement
    private var transitionEspace: AnyTransition {
        if calme { return .opacity }
        let ordre = Espace.allCases
        let droite = (ordre.firstIndex(of: nav.espace) ?? 0) >= (ordre.firstIndex(of: precedent) ?? 0)
        return .asymmetric(
            insertion: .offset(x: droite ? 60 : -60).combined(with: .opacity).combined(with: .scale(scale: 0.98)),
            removal: .opacity.combined(with: .scale(scale: 0.96))
        )
    }
}

// MARK: - Barre flottante

struct BarreEspaces: View {
    @EnvironmentObject var nav: Navigation
    @Namespace private var ns
    var body: some View {
        HStack(spacing: 0) {
            onglet(.accueil); onglet(.marche)
            BoutonCentral()
            onglet(.robot); onglet(.bilan)
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
        .background {
            Capsule().fill(Color(red: 0.09, green: 0.06, blue: 0.02).opacity(0.92))
            Capsule().fill(.ultraThinMaterial).opacity(0.5)
        }
        .overlay(Capsule().stroke(LinearGradient(colors: [Theme.or.opacity(0.6), Theme.or.opacity(0.1), Theme.or.opacity(0.35)], startPoint: .leading, endPoint: .trailing), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
    }

    private func onglet(_ e: Espace) -> some View {
        let choisi = nav.espace == e
        return Button { nav.aller(e) } label: {
            VStack(spacing: 4) {
                Image(systemName: e.icone)
                    .font(.system(size: 19, weight: .semibold))
                    .symbolEffect(.bounce, value: choisi)
                    .foregroundStyle(choisi ? Theme.encre : Theme.doux)
                    .frame(width: 46, height: 34)
                    .background {
                        if choisi {
                            Capsule().fill(Theme.degradeOr)
                                .shadow(color: Theme.or.opacity(0.7), radius: 10)
                                .matchedGeometryEffect(id: "pilule", in: ns)
                        }
                    }
                Text(e.titre).font(.caption2.weight(.bold))
                    .foregroundStyle(choisi ? Theme.or : Theme.tresDoux)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(e.titre)
        .accessibilityAddTraits(choisi ? .isSelected : [])
    }
}

/// Bouton or au centre : ouvre l'éventail des actions rapides.
struct BoutonCentral: View {
    @EnvironmentObject var nav: Navigation
    @Environment(\.accessibilityReduceMotion) private var calme
    var body: some View {
        Button {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) { nav.actions.toggle() }
        } label: {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: calme || nav.actions)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                ZStack {
                    Circle().fill(Theme.degradeOr)
                    Circle().fill(LinearGradient(colors: [.white.opacity(0.5), .clear], startPoint: .top, endPoint: .center)).padding(3)
                    Circle().stroke(AngularGradient(colors: [.white.opacity(0), .white.opacity(0.9), .white.opacity(0)], center: .center), lineWidth: 2)
                        .rotationEffect(.radians(calme ? 0 : t * 1.6))
                    Image(systemName: "plus").font(.system(size: 24, weight: .heavy)).foregroundStyle(Theme.encre)
                        .rotationEffect(.degrees(nav.actions ? 135 : 0))
                }
                .frame(width: 58, height: 58)
                .shadow(color: Theme.or.opacity(0.75), radius: nav.actions ? 22 : 12)
                .scaleEffect(nav.actions ? 1.08 : 1)
            }
        }
        .buttonStyle(.plain)
        .offset(y: -14)
        .padding(.horizontal, 6)
        .sensoryFeedback(.impact(weight: .medium), trigger: nav.actions)
        .accessibilityLabel("Actions rapides")
        .accessibilityValue(nav.actions ? "ouvert" : "fermé")
    }
}

/// Menu d'actions rapides : les cartes jaillissent du bouton central une par une.
/// Actions sûres en haut, « zone dangereuse » séparée en bas (avec rappel du compte RÉEL).
struct MenuActions: View {
    @EnvironmentObject var nav: Navigation
    @EnvironmentObject var moteur: Moteur
    @State private var confirmer: String?

    private struct Action: Identifiable { let id: String; let titre: String; let detail: String; let icone: String; let couleur: Color; let encre: Bool }
    private var sures: [Action] {
        [
            Action(id: "pause", titre: moteur.reglages.actif ? "Mettre le robot en pause" : "Relancer le robot",
                   detail: moteur.reglages.actif ? "Plus de nouvelle position (celles ouvertes restent)" : "Il reprend ses analyses",
                   icone: moteur.reglages.actif ? "pause.fill" : "play.fill", couleur: moteur.reglages.actif ? Theme.orange : Theme.vert, encre: true),
            Action(id: "robot", titre: "Ouvrir le robot", detail: "Tactiques, conditions et lancer un trade à la main",
                   icone: "cpu.fill", couleur: Theme.or, encre: true),
        ]
    }
    private var dangereuses: [Action] {
        [
            Action(id: "fermer_tout", titre: "Tout fermer", detail: "Ferme toutes les positions, le robot continue",
                   icone: "xmark.octagon.fill", couleur: Color(red: 0.85, green: 0.16, blue: 0.14), encre: false),
            Action(id: "tout_couper", titre: "Tout couper", detail: "Ferme tout ET met le robot en pause",
                   icone: "power", couleur: Color(red: 0.6, green: 0.06, blue: 0.08), encre: false),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(sures.enumerated()), id: \.element.id) { i, a in ligne(a, rang: 3 - i) }
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text(moteur.estReel ? "ZONE DANGEREUSE · COMPTE RÉEL" : "ZONE DANGEREUSE").tracking(0.8)
            }
            .font(.caption.weight(.heavy)).foregroundStyle(Theme.rouge)
            .padding(.top, 6).padding(.leading, 6)
            .opacity(nav.actions ? 1 : 0)
            .animation(.easeOut(duration: 0.25).delay(nav.actions ? 0.12 : 0), value: nav.actions)
            .accessibilityHidden(!nav.actions)
            ForEach(Array(dangereuses.enumerated()), id: \.element.id) { i, a in ligne(a, rang: 1 - i) }
        }
        .padding(.horizontal, 18)
        .allowsHitTesting(nav.actions)
        .confirmationDialog(titreConfirmation, isPresented: Binding(get: { confirmer != nil }, set: { if !$0 { confirmer = nil } }), titleVisibility: .visible) {
            Button(confirmer == "tout_couper" ? "Tout fermer et couper le robot" : "Fermer toutes les positions", role: .destructive) {
                if let c = confirmer { Task { await moteur.commande(c) } }
            }
        } message: {
            let n = moteur.etat?.positions?.count ?? 0
            Text("\(n) position(s) ouverte(s) seront fermées au prix du marché sur ton compte \(moteur.motCompte)."
                 + (confirmer == "tout_couper" ? " Puis le robot se met en pause." : " Le robot continue."))
        }
    }

    /// rang : 0 = la plus proche du bouton (sort en premier)
    private func ligne(_ a: Action, rang: Int) -> some View {
        Button { appui(a.id) } label: {
            HStack(spacing: 14) {
                Image(systemName: a.icone).font(.system(size: 20, weight: .bold))
                    .foregroundStyle(a.encre ? Theme.encre : .white)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(a.couleur.gradient))
                    .shadow(color: a.couleur.opacity(0.7), radius: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.titre).font(.headline).foregroundStyle(.white)
                    Text(a.detail).font(.caption).foregroundStyle(Theme.doux).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(minHeight: 64)
            .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(a.couleur.opacity(0.55), lineWidth: 1))
        }
        .buttonStyle(Incline())
        .offset(y: nav.actions ? 0 : CGFloat(40 + rang * 30))
        .scaleEffect(nav.actions ? 1 : 0.6, anchor: .bottom)
        .opacity(nav.actions ? 1 : 0)
        .animation(.spring(response: 0.5, dampingFraction: 0.74).delay(nav.actions ? Double(rang) * 0.05 : 0), value: nav.actions)
        .accessibilityHidden(!nav.actions)
    }

    private var titreConfirmation: String {
        let base = confirmer == "tout_couper" ? "Tout couper ?" : "Tout fermer ?"
        return moteur.estReel ? "⚠️ COMPTE RÉEL · " + base : base
    }

    private func appui(_ id: String) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { nav.actions = false }
        switch id {
        case "pause":
            var r = moteur.reglages; r.actif.toggle()
            moteur.message = r.actif ? "Robot relancé : il reprend les analyses." : "Robot en pause : aucune nouvelle position (celles ouvertes restent)."
            Task { await moteur.enregistrer(r) }
        case "robot":
            nav.aller(.robot)
        default:
            confirmer = id
        }
    }
}

// MARK: - En-tête des espaces

/// Grand en-tête : compte affiché (menu), titre animé, état du robot, avatar → profil.
struct EnTeteEspace: View {
    @EnvironmentObject var moteur: Moteur
    @EnvironmentObject var session: Session
    @EnvironmentObject var nav: Navigation
    let titre: String
    var sousTitre: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                MenuComptes()
                Spacer()
                EtatRobotPuce()
                Button { nav.profil = true } label: {
                    ZStack {
                        Circle().fill(Theme.degradeOr)
                        Text(String(session.identifiant.prefix(1)).uppercased())
                            .font(.system(size: 17, weight: .black, design: .rounded)).foregroundStyle(Theme.encre)
                    }
                    .frame(width: 44, height: 44)
                    .shadow(color: Theme.or.opacity(0.6), radius: 8)
                }
                .buttonStyle(Incline())
                .accessibilityLabel("Profil et réglages")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(titre)
                    .font(.system(size: 38, weight: .black, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [.white, Color(red: 1, green: 0.9, blue: 0.65)], startPoint: .top, endPoint: .bottom))
                    .brillance()
                if let sousTitre {
                    Text(sousTitre).font(.subheadline.weight(.medium)).foregroundStyle(Theme.doux)
                }
            }
            if moteur.estReel {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text("COMPTE RÉEL · argent réel").tracking(0.8)
                }
                .font(.system(size: 12, weight: .heavy)).foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Theme.rouge.gradient, in: Capsule())
                .shadow(color: Theme.rouge.opacity(0.6), radius: 10)
            }
        }
        .apparition(0)
    }
}

/// Pastille d'état du robot (vert actif, orange pause, rouge injoignable) qui respire.
struct EtatRobotPuce: View {
    @EnvironmentObject var moteur: Moteur
    var body: some View {
        let ok = moteur.etat?.connecte == true
        let c: Color = moteur.etat == nil ? Theme.doux : (!ok ? Theme.rouge : (moteur.reglages.actif ? Theme.vert : Theme.orange))
        let t = moteur.etat == nil ? "Connexion…" : (!ok ? "Injoignable" : (moteur.reglages.actif ? "Actif" : "En pause"))
        return HStack(spacing: 6) {
            Pastille(couleur: c, pulse: ok)
            Text(t).font(.caption.weight(.bold)).foregroundStyle(.white)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(c.opacity(0.16), in: Capsule())
        .overlay(Capsule().stroke(c.opacity(0.5), lineWidth: 1))
        .contentTransition(.opacity)
        .animation(.easeInOut, value: t)
    }
}

/// Menu déroulant du compte affiché (or, BTC, comptes ajoutés…).
struct MenuComptes: View {
    @EnvironmentObject var moteur: Moteur
    @EnvironmentObject var session: Session
    var body: some View {
        Menu {
            ForEach(session.comptes) { c in
                Button { withAnimation(.spring) { moteur.changerMarche(c.id) } } label: {
                    Label("\(c.emoji) \(c.nom)", systemImage: c.id == moteur.marche ? "checkmark.circle.fill" : "circle")
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(moteur.compte.emoji).font(.system(size: 18))
                    .frame(width: 32, height: 32).background(Theme.or.opacity(0.16), in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(moteur.compte.nom).font(.subheadline.weight(.heavy)).foregroundStyle(.white).lineLimit(1)
                    Text("compte \(moteur.motCompte)").font(.system(size: 10, weight: .semibold)).foregroundStyle(moteur.estReel ? Theme.rouge : Theme.doux)
                }
                if session.comptes.count > 1 {
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.or)
                }
            }
            .padding(.leading, 4).padding(.trailing, 12).padding(.vertical, 4)
            .background(.white.opacity(0.06), in: Capsule())
            .overlay(Capsule().stroke(Theme.or.opacity(0.3), lineWidth: 1))
        }
        .disabled(session.comptes.count < 2)
        .sensoryFeedback(.selection, trigger: moteur.marche)
    }
}

/// Écran d'un espace : en-tête + contenu défilant + place pour la barre flottante.
struct EcranEspace<Content: View>: View {
    @EnvironmentObject var moteur: Moteur
    let titre: String
    var sousTitre: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                EnTeteEspace(titre: titre, sousTitre: sousTitre)
                content
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 130)
            .environment(\.dansEspace, true)
        }
        .scrollIndicators(.hidden)
        .refreshable { await moteur.charger() }
    }
}

// MARK: - Compatibilité avec les écrans détaillés (calendrier, graphique, réglages, admin)

private struct DansEspaceCle: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// vrai quand l'écran est intégré dans un espace (il ne dessine alors ni son fond ni son titre)
    var dansEspace: Bool {
        get { self[DansEspaceCle.self] }
        set { self[DansEspaceCle.self] = newValue }
    }
}

/// En-tête des pages détaillées (poussées depuis le profil) ; caché dans un espace.
struct EnTete: View {
    @Environment(\.dansEspace) private var dansEspace
    let titre: String
    var body: some View {
        if !dansEspace {
            Text(titre)
                .font(.system(size: 32, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .brillance()
                .apparition(0)
        }
    }
}

/// Sélecteur de compte (gardé pour les écrans détaillés : le menu de l'en-tête le remplace).
struct ChoixMarche: View {
    var body: some View { EmptyView() }
}

/// Fond + défilement des pages détaillées ; dans un espace, juste le contenu.
struct Page<Content: View>: View {
    @Environment(\.dansEspace) private var dansEspace
    @ViewBuilder var content: Content
    var body: some View {
        if dansEspace {
            VStack(alignment: .leading, spacing: 14) { content }
        } else {
            ZStack {
                FondVivant(intensite: 0.7, fixe: true)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) { content }
                        .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
            }
        }
    }
}
