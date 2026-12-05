import SwiftUI
import UIKit
import UserNotifications

// AIDE AUX NOUVEAUX (21/11/2026) :
// 1) guide d'arrivée (créer son compte démo MT5 pas à pas + carte « ton robot démarre » avec la vraie erreur MT5),
// 2) « J'ai un problème » : messages avec Billy DANS l'app (+ notification iPhone de l'app BillyGold),
// 3) avertissement sur les risques à accepter avant de payer.
// Serveur : passerelle.py + support.py (routes /aide/*, /avertissement/accepter, /admin/support*).

// MARK: - Réseau

enum AideAPI {
    static func requete(_ chemin: String, corps: [String: Any]? = nil) -> URLRequest {
        var req = URLRequest(url: URL(string: Config.base + chemin)!)
        req.timeoutInterval = 60
        req.setValue("Basic " + Data("\(Config.utilisateur):\(Config.motDePasse)".utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        if let corps {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: corps)
        }
        return req
    }

    static func charger<T: Decodable>(_ chemin: String, _ type: T.Type) async -> T? {
        guard let (data, rep) = try? await URLSession.shared.data(for: requete(chemin)),
              (rep as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    /// POST : renvoie (ok, message du serveur).
    static func poster(_ chemin: String, _ corps: [String: Any]) async -> (Bool, String) {
        guard let (data, _) = try? await URLSession.shared.data(for: requete(chemin, corps: corps)),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return (false, "Pas de connexion internet.") }
        return (j["ok"] as? Bool ?? false, j["message"] as? String ?? "")
    }

    static var versionAppli: String {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?"))"
    }
}

// MARK: - Notifications iPhone (jeton APNs + appui sur une notification)

extension Notification.Name {
    static let ouvrirAide = Notification.Name("bg.ouvrirAide")
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        guard !Config.utilisateur.isEmpty else { return }
        Task { _ = await AideAPI.poster("/aide/jeton", ["jeton": hex]) }
    }

    // notification reçue app ouverte : on l'affiche quand même
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    // appui sur une notification « message » : on ouvre les messages
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if response.notification.request.content.userInfo["aide"] != nil {
            DispatchQueue.main.async { NotificationCenter.default.post(name: .ouvrirAide, object: nil) }
        }
        completionHandler()
    }

    /// Après l'autorisation des notifications : demande le jeton à Apple.
    static func demanderJeton() {
        UNUserNotificationCenter.current().getNotificationSettings { s in
            guard s.authorizationStatus == .authorized || s.authorizationStatus == .provisional else { return }
            DispatchQueue.main.async { UIApplication.shared.registerForRemoteNotifications() }
        }
    }
}

// MARK: - Modèles

struct ErreurMT5: Decodable { let cause: String; let titre: String; let conseil: String; let brut: String? }

struct Arrivee: Decodable {
    struct CompteA: Decodable, Identifiable {
        let id: String; let nom: String; let etat: String; let erreur: ErreurMT5?; let login: String?; let trades: Int?; let positions: Int?
    }
    let avertissement: Bool
    let abonnement: Bool
    let comptes: [CompteA]
    let fini: Bool
}

struct MessageAide: Decodable, Identifiable, Hashable {
    let de: String; let t: Double; let texte: String
    var id: String { "\(t)-\(de)-\(texte.hashValue)" }
}

struct TicketAide: Decodable, Identifiable {
    let id: String
    let ident: String?
    let cree: Double?
    let maj: Double?
    let resolu: Bool?
    let messages: [MessageAide]
    let lu_user: Bool?
    let lu_billy: Bool?
    let photo: PhotoAide?
}

struct PhotoAide: Decodable {
    struct Abo: Decodable { let ouvert: Bool?; let gratuit: Bool?; let statut: String?; let fin: Double?; let resilie: Bool? }
    struct Robot: Decodable, Identifiable {
        let id: String; let nom: String?; let joignable: Bool?; let connecte: Bool?; let login: String?; let serveur: String?
        let equity: Double?; let devise: String?; let positions: Int?; let trades: Int?; let actif: Bool?
        let dernier_trade: Double?; let maj: Double?; let reel: Bool?
        let attente_paiement: Bool?; let erreur: ErreurMT5?; let journal: [String]?
    }
    let t: Double?
    let abonnement: Abo?
    let avertissement: Bool?
    let robots: [Robot]?
    let appli: String?
}

struct ListeTickets: Decodable { let tickets: [TicketAide]; let non_lus: Int? }

enum DateAide {
    static func texte(_ t: Double?) -> String {
        guard let t else { return "" }
        let d = Date(timeIntervalSince1970: t)
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = Calendar.current.isDateInToday(d) ? "HH:mm" : "d MMM HH:mm"
        return f.string(from: d)
    }
}

// MARK: - 1) GUIDE : créer son compte démo MT5

struct GuideMT5: View {
    @Environment(\.dismiss) private var fermer
    @State private var etape = 0

    private struct Etape { let icone: String; let titre: String; let texte: String; let ecran: [String] }
    private let etapes: [Etape] = [
        Etape(icone: "arrow.down.app.fill", titre: "Installe MetaTrader 5",
              texte: "C’est l’app gratuite de MetaQuotes (logo bleu et vert). Le robot BillyGold trade sur un compte MetaTrader 5.",
              ecran: ["App Store", "MetaTrader 5", "MetaQuotes Ltd · Gratuit", "[ Obtenir ]"]),
        Etape(icone: "gearshape.fill", titre: "Ouvre « Nouveau compte »",
              texte: "Dans MetaTrader 5 : touche « Paramètres » (la roue, en bas à droite), puis « Nouveau compte » tout en haut.",
              ecran: ["Paramètres", "➕ Nouveau compte", "Comptes", "Graphiques…"]),
        Etape(icone: "magnifyingglass", titre: "Choisis MetaQuotes Ltd.",
              texte: "Dans la recherche, tape « MetaQuotes » et choisis « MetaQuotes Ltd. ». C’est le serveur de démonstration officiel.",
              ecran: ["🔍 metaquotes", "MetaQuotes Ltd.", "MetaQuotes-Demo"]),
        Etape(icone: "person.text.rectangle.fill", titre: "Ouvre un compte démo",
              texte: "Touche « Ouvrir un compte démo ». Mets ton nom et ton e-mail, laisse le type proposé, choisis un dépôt (ex. 10 000 €), accepte les conditions, puis « Enregistrer ». C’est de l’argent FICTIF.",
              ecran: ["Compte démo", "Nom · E-mail", "Dépôt : 10 000", "☑ J’accepte", "[ Enregistrer ]"]),
        Etape(icone: "camera.viewfinder", titre: "Fais une capture de l’écran final",
              texte: "MT5 affiche ton Login (numéro), ton mot de passe principal et le serveur. Fais une capture d’écran tout de suite : le mot de passe ne sera plus jamais affiché.",
              ecran: ["Login : 10012345678", "Mot de passe : ●●●●●●●", "Investisseur : ●●●●●●●", "Serveur : MetaQuotes-Demo"]),
        Etape(icone: "checkmark.seal.fill", titre: "Reviens ici et tape-les",
              texte: "Numéro = le Login. Mot de passe = le mot de passe PRINCIPAL (pas « investisseur » : avec lui le robot ne peut pas trader). Serveur = exactement comme écrit, ex. MetaQuotes-Demo.",
              ecran: ["Numéro : 10012345678", "Mot de passe : principal", "Serveur : MetaQuotes-Demo"]),
    ]

    var body: some View {
        ZStack {
            FondOr()
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Créer ton compte démo").font(.system(size: 26, weight: .bold)).foregroundStyle(.white)
                    Spacer()
                    Button { fermer() } label: {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .heavy)).foregroundStyle(Theme.encre)
                            .frame(width: 32, height: 32).background(Theme.degradeOr, in: Circle())
                    }.accessibilityLabel("Fermer")
                }.padding(.top, 24)
                Text("6 étapes, environ 3 minutes. Aucun argent réel.").font(.subheadline).foregroundStyle(Theme.doux)

                HStack(spacing: 6) {
                    ForEach(0..<etapes.count, id: \.self) { i in
                        Capsule().fill(i <= etape ? AnyShapeStyle(Theme.degradeOr) : AnyShapeStyle(Color.white.opacity(0.15))).frame(height: 5)
                    }
                }

                TabView(selection: $etape) {
                    ForEach(Array(etapes.enumerated()), id: \.offset) { i, e in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                                HStack(spacing: 12) {
                                    ZStack {
                                        Circle().fill(Theme.degradeOr).frame(width: 46, height: 46)
                                        Image(systemName: e.icone).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.encre)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Étape \(i + 1) sur \(etapes.count)").font(.caption.weight(.bold)).foregroundStyle(Theme.or)
                                        Text(e.titre).font(.title3.weight(.heavy)).foregroundStyle(.white)
                                    }
                                }
                                Text(e.texte).font(.body).foregroundStyle(.white.opacity(0.9)).fixedSize(horizontal: false, vertical: true)
                                ecranFactice(e.ecran)
                                if i == 0 {
                                    Link(destination: URL(string: "https://apps.apple.com/app/metatrader-5/id413251709")!) {
                                        Label("Ouvrir l’App Store", systemImage: "arrow.up.right.square")
                                    }.buttonStyle(BoutonVerre(teinte: Theme.orFonce))
                                }
                            }
                            .carte()
                        }
                        .scrollIndicators(.hidden)
                        .tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                HStack(spacing: 10) {
                    if etape > 0 {
                        Button("Précédent") { withAnimation { etape -= 1 } }.buttonStyle(BoutonVerre())
                    }
                    Button(etape == etapes.count - 1 ? "J’ai mes identifiants" : "Suivant") {
                        if etape == etapes.count - 1 { fermer() } else { withAnimation { etape += 1 } }
                    }
                    .buttonStyle(BoutonVerre(teinte: Theme.orFonce))
                }
            }
            .padding(20)
        }
        .preferredColorScheme(.dark)
    }

    /// Petit écran dessiné qui ressemble à ce que l'utilisateur va voir.
    private func ecranFactice(_ lignes: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lignes.enumerated()), id: \.offset) { i, l in
                Text(l)
                    .font(.system(size: i == 0 ? 15 : 14, weight: i == 0 ? .bold : .medium, design: .rounded))
                    .foregroundStyle(l.hasPrefix("[") ? Color(red: 0.3, green: 0.6, blue: 1) : .white)
                    .padding(.vertical, 9).padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(i == 0 ? Color.white.opacity(0.08) : .clear)
                if i < lignes.count - 1 { Divider().overlay(Color.white.opacity(0.1)) }
            }
        }
        .background(Color(red: 0.08, green: 0.09, blue: 0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.15), lineWidth: 1))
        .accessibilityHidden(true)
    }
}

/// Bouton « Je n'ai pas encore de compte démo » (écran de création + ajout de compte).
struct BoutonGuideMT5: View {
    @State private var ouvert = false
    var body: some View {
        Button { ouvert = true } label: {
            Label("Pas encore de compte démo ? Guide pas à pas", systemImage: "questionmark.circle.fill")
                .font(.footnote.weight(.bold)).foregroundStyle(Theme.or)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $ouvert) { GuideMT5() }
    }
}

// MARK: - Carte « ton robot démarre » (Accueil, tant que tout n'est pas branché)

@MainActor
final class SuiviArrivee: ObservableObject {
    @Published var arrivee: Arrivee?
    func charger() async {
        if let a = await AideAPI.charger("/aide/arrivee", Arrivee.self) { arrivee = a }
    }
}

struct CarteArrivee: View {
    @StateObject private var suivi = SuiviArrivee()
    @State private var aCorriger: Arrivee.CompteA?
    @State private var guide = false
    @State private var aide = false
    @State private var ajout = false
    @EnvironmentObject var session: Session

    var body: some View {
        Group {
            if let a = suivi.arrivee, a.comptes.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles").foregroundStyle(Theme.or)
                        Text("Branche ton compte MT5").font(.headline).foregroundStyle(.white)
                    }
                    Text("Ton compte BillyGold n’a pas encore de compte démo MetaTrader 5 : sans lui, le robot ne peut pas trader.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                    Button { ajout = true } label: { Label("Ajouter mon compte démo", systemImage: "plus.circle.fill") }
                        .buttonStyle(BoutonVerre(teinte: Theme.orFonce))
                    HStack(spacing: 10) {
                        Button { guide = true } label: { Label("Guide MT5", systemImage: "book.fill") }.buttonStyle(BoutonVerre())
                        Button { aide = true } label: { Label("J’ai un problème", systemImage: "lifepreserver.fill") }.buttonStyle(BoutonVerre())
                    }
                }
                .carte()
            } else if let a = suivi.arrivee, !a.fini {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles").foregroundStyle(Theme.or)
                        Text("Ton robot démarre").font(.headline).foregroundStyle(.white)
                    }
                    ligne(true, "Compte BillyGold créé")
                    ligne(a.abonnement, a.abonnement ? "Abonnement actif" : "Abonnement à payer")
                    ForEach(a.comptes) { c in compte(c) }
                    HStack(spacing: 10) {
                        Button { guide = true } label: { Label("Guide MT5", systemImage: "book.fill") }.buttonStyle(BoutonVerre())
                        Button { aide = true } label: { Label("J’ai un problème", systemImage: "lifepreserver.fill") }.buttonStyle(BoutonVerre())
                    }
                }
                .carte()
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .task {
            while !Task.isCancelled {
                await suivi.charger()
                if suivi.arrivee?.fini == true { break }
                try? await Task.sleep(nanoseconds: 15_000_000_000)
            }
        }
        .sheet(item: $aCorriger) { c in CorrigerMT5(compte: c) { Task { await suivi.charger() } } }
        .sheet(isPresented: $guide) { GuideMT5() }
        .sheet(isPresented: $aide) { NavigationStack { AideView() } }
        .sheet(isPresented: $ajout) {
            AjoutCompte { id in
                if let id { UserDefaults.standard.set(id, forKey: "bg_marche") }
                Task { await suivi.charger() }
            }
            .environmentObject(session)
        }
    }

    private func ligne(_ ok: Bool, _ t: String, attente: Bool = false) -> some View {
        Label(t, systemImage: ok ? "checkmark.circle.fill" : attente ? "hourglass" : "circle")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(ok ? Theme.vert : attente ? Theme.or : Theme.doux)
    }

    @ViewBuilder private func compte(_ c: Arrivee.CompteA) -> some View {
        switch c.etat {
        case "connecte":
            ligne(true, "\(c.nom) : MT5 branché (\(c.login ?? ""))")
        case "attente_paiement":
            ligne(false, "\(c.nom) : MT5 \(c.login ?? "") branché dès le paiement", attente: true)
        case "erreur":
            VStack(alignment: .leading, spacing: 8) {
                Label(c.erreur?.titre ?? "Connexion MT5 impossible", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.bold)).foregroundStyle(Theme.rouge)
                Text(c.erreur?.conseil ?? "").font(.footnote).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                if c.erreur?.cause != "robot" {
                    Button { aCorriger = c } label: { Label("Corriger mon compte MT5", systemImage: "pencil") }
                        .buttonStyle(BoutonVerre(teinte: Theme.orFonce))
                }
            }
            .padding(12)
            .background(Theme.rouge.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        default:
            ligne(false, "\(c.nom) : le robot se connecte à MT5 (1 à 3 min)…", attente: true)
        }
    }
}

/// Retaper le numéro, le mot de passe et le serveur MT5 d'un compte.
struct CorrigerMT5: View {
    let compte: Arrivee.CompteA
    var fini: () -> Void
    @Environment(\.dismiss) private var fermer
    @State private var login = ""
    @State private var mdp = ""
    @State private var serveur = "MetaQuotes-Demo"
    @State private var erreur: String?
    @State private var envoi = false

    var body: some View {
        ZStack {
            FondOr()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Corriger « \(compte.nom) »").font(.system(size: 26, weight: .bold)).foregroundStyle(.white).padding(.top, 30)
                    Text("Recopie-les depuis ta capture d’écran de MetaTrader 5. Attention aux 0 et aux O, et aux majuscules du mot de passe.")
                        .font(.footnote).foregroundStyle(Theme.doux)
                    BoutonGuideMT5()
                    VStack(alignment: .leading, spacing: 10) {
                        champ("Numéro de compte (login)", $login, clavier: .numberPad)
                        champ("Mot de passe PRINCIPAL", $mdp, secret: true)
                        champ("Serveur", $serveur)
                    }.carte()
                    if let e = erreur {
                        Label(e, systemImage: "exclamationmark.triangle.fill").font(.footnote.weight(.semibold)).foregroundStyle(Theme.rouge).carte(14)
                    }
                    Button {
                        envoi = true; erreur = nil
                        Task {
                            let (ok, msg) = await AideAPI.poster("/aide/mt5", ["compte": compte.id, "login": login.trimmingCharacters(in: .whitespaces),
                                                                                "password": mdp, "server": serveur.trimmingCharacters(in: .whitespaces)])
                            envoi = false
                            if ok { fini(); fermer() } else { erreur = msg.isEmpty ? "Le serveur a refusé." : msg }
                        }
                    } label: { HStack { if envoi { ProgressView().tint(.white) }; Text("Enregistrer et reconnecter") } }
                    .buttonStyle(BoutonVerre(teinte: Theme.orFonce)).disabled(envoi)
                    Button("Annuler") { fermer() }.buttonStyle(BoutonVerre())
                }
                .padding(20)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { login = compte.login ?? "" }
    }

    private func champ(_ titre: String, _ valeur: Binding<String>, secret: Bool = false, clavier: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titre).font(.caption.weight(.semibold)).foregroundStyle(Theme.doux)
            Group { if secret { SecureField("", text: valeur) } else { TextField("", text: valeur) } }
                .keyboardType(clavier).textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(12).background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .foregroundStyle(.white)
        }
    }
}

// MARK: - 3) AVERTISSEMENT avant de payer

struct AvertissementView: View {
    var accepte: () -> Void
    @Environment(\.dismiss) private var fermer
    @State private var lu = false
    @State private var majeur = false
    @State private var envoi = false
    @State private var erreur: String?

    private let points: [(String, String)] = [
        ("exclamationmark.triangle.fill", "Le trading sur l’or, les indices et les devises (CFD) comporte un risque élevé de perte. Sur un compte réel, tu peux perdre tout l’argent que tu y mets."),
        ("chart.line.downtrend.xyaxis", "Les chiffres affichés viennent de tests sur l’historique et de comptes démo. Ils ne garantissent pas les résultats futurs : le robot peut enchaîner des pertes."),
        ("person.fill.questionmark", "BillyGold est un logiciel. Ce n’est pas un conseil en investissement ni une gestion de ton argent : c’est toi qui choisis ton compte, tes réglages et le risque."),
        ("wifi.exclamationmark", "Des pannes peuvent arriver (serveur, courtier, internet, mise à jour de MetaTrader) : le robot peut s’arrêter, rater un trade ou fermer une position plus tard que prévu."),
        ("creditcard.fill", "L’abonnement paie l’accès au logiciel, pas un gain. Tu peux le résilier à tout moment depuis l’app : l’accès reste ouvert jusqu’à la fin du mois payé."),
    ]

    var body: some View {
        ZStack {
            FondOr()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Avant de t’abonner").font(.system(size: 30, weight: .bold)).foregroundStyle(.white).padding(.top, 30)
                    Text("Lis bien ces 5 points.").font(.subheadline).foregroundStyle(Theme.doux)
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: p.0).font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.or).frame(width: 24)
                                Text(p.1).font(.subheadline).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }.carte()
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $lu) { Text("J’ai lu et je comprends ces risques").font(.subheadline.weight(.semibold)).foregroundStyle(.white) }
                        Toggle(isOn: $majeur) { Text("J’ai 18 ans ou plus").font(.subheadline.weight(.semibold)).foregroundStyle(.white) }
                    }
                    .tint(Theme.or)
                    .carte()
                    if let e = erreur {
                        Label(e, systemImage: "exclamationmark.triangle.fill").font(.footnote.weight(.semibold)).foregroundStyle(Theme.rouge).carte(14)
                    }
                    Button {
                        envoi = true; erreur = nil
                        Task {
                            let (ok, msg) = await AideAPI.poster("/avertissement/accepter", ["version": 1])
                            envoi = false
                            if ok { fermer(); accepte() } else { erreur = msg.isEmpty ? "Pas de connexion internet." : msg }
                        }
                    } label: { HStack { if envoi { ProgressView().tint(.white) }; Text("J’accepte et je continue") } }
                    .buttonStyle(BoutonVerre(teinte: Theme.orFonce))
                    .disabled(!lu || !majeur || envoi)
                    .opacity(lu && majeur ? 1 : 0.5)
                    Button("Annuler") { fermer() }.buttonStyle(BoutonVerre())
                }
                .padding(20)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - 2) « J'AI UN PROBLÈME » : messages avec Billy

@MainActor
final class Messagerie: ObservableObject {
    @Published var tickets: [TicketAide] = []
    @Published var charge = false
    let admin: Bool
    init(admin: Bool) { self.admin = admin }

    func charger() async {
        if let l = await AideAPI.charger(admin ? "/admin/support" : "/aide/messages", ListeTickets.self) { tickets = l.tickets }
        charge = true
    }
    func marquerLu() async { _ = await AideAPI.poster("/aide/lu", ["admin": admin]) }
}

/// Une bulle de conversation.
struct BulleAide: View {
    let m: MessageAide
    let deMoi: Bool
    var body: some View {
        HStack {
            if deMoi { Spacer(minLength: 40) }
            VStack(alignment: deMoi ? .trailing : .leading, spacing: 3) {
                Text(m.texte).font(.subheadline).foregroundStyle(deMoi ? Theme.encre : .white)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(deMoi ? AnyShapeStyle(Theme.degradeOr) : AnyShapeStyle(Color.white.opacity(0.13)),
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .textSelection(.enabled)
                Text((m.de == "billy" ? "Billy · " : "") + DateAide.texte(m.t)).font(.caption2).foregroundStyle(Theme.tresDoux)
            }
            if !deMoi { Spacer(minLength: 40) }
        }
    }
}

/// Zone d'écriture en bas d'une conversation.
struct ZoneEcriture: View {
    @Binding var texte: String
    let envoi: Bool
    let placeholder: String
    var envoyer: () -> Void
    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField(placeholder, text: $texte, axis: .vertical)
                .lineLimit(1...6)
                .padding(12)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .foregroundStyle(.white)
            Button(action: envoyer) {
                Group { if envoi { ProgressView().tint(Theme.encre) } else { Image(systemName: "arrow.up").font(.system(size: 17, weight: .heavy)) } }
                    .foregroundStyle(Theme.encre).frame(width: 44, height: 44).background(Theme.degradeOr, in: Circle())
            }
            .disabled(envoi || texte.trimmingCharacters(in: .whitespacesAndNewlines).count < 3)
            .accessibilityLabel("Envoyer")
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }
}

/// Côté utilisateur : écrire à Billy, voir ses réponses.
struct AideView: View {
    @StateObject private var msg = Messagerie(admin: false)
    @Environment(\.dismiss) private var fermer
    @State private var texte = ""
    @State private var envoi = false
    @State private var erreur: String?
    @State private var choix: String?    // ticket en cours (nil = nouveau)

    private var ticket: TicketAide? { msg.tickets.first { $0.id == choix } ?? msg.tickets.first { $0.resolu != true } }

    var body: some View {
        ZStack {
            FondVivant(intensite: 0.7)
            ScrollViewReader { defil in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("J’ai un problème").font(.system(size: 30, weight: .bold)).foregroundStyle(.white).padding(.top, 8)
                        Text("Explique ce qui ne va pas. Billy reçoit ton message avec l’état de ton robot (MT5, abonnement, erreurs) : pas besoin de captures. Tu verras sa réponse ici et tu auras une notification.")
                            .font(.footnote).foregroundStyle(Theme.doux).fixedSize(horizontal: false, vertical: true)
                        if let t = ticket {
                            if t.resolu == true {
                                Label("Billy a marqué ce problème comme réglé. Réécris si ce n’est pas le cas.", systemImage: "checkmark.seal.fill")
                                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.vert)
                            }
                            ForEach(t.messages) { m in BulleAide(m: m, deMoi: m.de != "billy") }
                        } else if msg.charge {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Exemples").font(.caption.weight(.bold)).foregroundStyle(Theme.or)
                                ForEach(["Mon robot ne se connecte pas à MT5", "J’ai payé mais l’app est toujours bloquée", "Le robot ne prend aucun trade"], id: \.self) { ex in
                                    Button { texte = ex } label: {
                                        Text(ex).font(.subheadline).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(12).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    }.buttonStyle(.plain)
                                }
                            }
                        } else {
                            ProgressView().tint(Theme.or).frame(maxWidth: .infinity)
                        }
                        let anciens = msg.tickets.filter { $0.id != ticket?.id }
                        if !anciens.isEmpty {
                            Etiquette("Anciens messages").padding(.top, 10)
                            ForEach(anciens) { t in
                                Button { choix = t.id } label: {
                                    HStack {
                                        Text(t.messages.first?.texte ?? "").lineLimit(1).foregroundStyle(.white)
                                        Spacer()
                                        Text(DateAide.texte(t.maj)).font(.caption).foregroundStyle(Theme.doux)
                                    }.font(.subheadline).padding(12).verre(16)
                                }.buttonStyle(.plain)
                            }
                        }
                        if let e = erreur { Text(e).font(.footnote.weight(.semibold)).foregroundStyle(Theme.rouge) }
                        Color.clear.frame(height: 1).id("fin")
                    }
                    .padding(18)
                }
                .scrollIndicators(.hidden)
                .onChange(of: msg.tickets.count) { _, _ in withAnimation { defil.scrollTo("fin") } }
            }
        }
        .safeAreaInset(edge: .bottom) {
            ZoneEcriture(texte: $texte, envoi: envoi, placeholder: ticket == nil ? "Décris ton problème…" : "Répondre à Billy…") {
                envoi = true; erreur = nil
                var corps: [String: Any] = ["texte": texte, "appli": AideAPI.versionAppli]
                if let t = ticket { corps["ticket"] = t.id }
                Task {
                    let (ok, m) = await AideAPI.poster("/aide/messages", corps)
                    envoi = false
                    if ok { texte = ""; await msg.charger() } else { erreur = m.isEmpty ? "Pas envoyé." : m }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Fermer") { fermer() }.foregroundStyle(Theme.or)
            }
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .task {
            while !Task.isCancelled {
                await msg.charger()
                await msg.marquerLu()
                try? await Task.sleep(nanoseconds: 10_000_000_000)
            }
        }
    }
}

// MARK: - Côté Billy : tous les messages + l'état du robot de chacun

struct AdminMessages: View {
    @StateObject private var msg = Messagerie(admin: true)
    @State private var voirResolus = false

    var body: some View {
        ZStack {
            FondVivant(intensite: 0.7)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Messages").font(.system(size: 30, weight: .bold)).foregroundStyle(.white).padding(.top, 8)
                    let l = msg.tickets.filter { voirResolus || $0.resolu != true }
                    Toggle(isOn: $voirResolus) { Text("Voir aussi les problèmes réglés").font(.footnote.weight(.semibold)).foregroundStyle(Theme.doux) }
                        .tint(Theme.or)
                    if msg.charge && l.isEmpty {
                        Label("Aucun message en attente.", systemImage: "tray").foregroundStyle(Theme.doux).carte()
                    }
                    ForEach(l) { t in
                        NavigationLink { ConversationAdmin(ticketId: t.id, msg: msg) } label: { ligne(t) }.buttonStyle(Incline())
                    }
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
        }
        .preferredColorScheme(.dark)
        .task {
            while !Task.isCancelled {
                await msg.charger()
                try? await Task.sleep(nanoseconds: 15_000_000_000)
            }
        }
    }

    private func ligne(_ t: TicketAide) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Theme.degradeOr).frame(width: 42, height: 42)
                Text(String((t.ident ?? "?").prefix(1)).uppercased()).font(.system(size: 19, weight: .black, design: .rounded)).foregroundStyle(Theme.encre)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(t.ident ?? "?").font(.headline).foregroundStyle(.white)
                    if t.lu_billy == false { Circle().fill(Theme.rouge).frame(width: 9, height: 9) }
                    if t.resolu == true { Text("réglé").font(.caption2.weight(.heavy)).foregroundStyle(Theme.vert) }
                }
                Text(t.messages.last?.texte ?? "").font(.caption).foregroundStyle(Theme.doux).lineLimit(2)
            }
            Spacer()
            Text(DateAide.texte(t.maj)).font(.caption2).foregroundStyle(Theme.tresDoux)
        }
        .padding(14).verre(20)
    }
}

struct ConversationAdmin: View {
    let ticketId: String
    @ObservedObject var msg: Messagerie
    @State private var texte = ""
    @State private var envoi = false
    @State private var journal = false

    private var t: TicketAide? { msg.tickets.first { $0.id == ticketId } }

    var body: some View {
        ZStack {
            FondVivant(intensite: 0.7)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let t {
                        Text(t.ident ?? "").font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
                        if let p = t.photo { photo(p) }
                        ForEach(t.messages) { m in BulleAide(m: m, deMoi: m.de == "billy") }
                        Button {
                            Task { _ = await AideAPI.poster("/admin/support/statut", ["ticket": t.id, "resolu": t.resolu != true]); await msg.charger() }
                        } label: { Label(t.resolu == true ? "Rouvrir" : "Marquer comme réglé", systemImage: t.resolu == true ? "arrow.uturn.backward" : "checkmark.seal") }
                        .buttonStyle(BoutonVerre())
                    }
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .bottom) {
            ZoneEcriture(texte: $texte, envoi: envoi, placeholder: "Répondre…") {
                envoi = true
                Task {
                    let (ok, _) = await AideAPI.poster("/admin/support/repondre", ["ticket": ticketId, "texte": texte])
                    envoi = false
                    if ok { texte = ""; await msg.charger() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { await msg.marquerLu() }
    }

    /// Ce que l'app de l'utilisateur a envoyé avec son message : abonnement, chaque robot, fin du journal.
    private func photo(_ p: PhotoAide) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("État au moment du message · \(DateAide.texte(p.t)) · app \(p.appli ?? "?")").font(.caption.weight(.bold)).foregroundStyle(Theme.or)
            let a = p.abonnement
            Label(a?.gratuit == true ? "Offert" : a?.ouvert == true ? "Abonné (\(a?.statut ?? ""))" : "Pas abonné (\(a?.statut ?? "jamais payé"))",
                  systemImage: "creditcard.fill").foregroundStyle(a?.ouvert == true ? Theme.vert : Theme.rouge)
            Label(p.avertissement == true ? "Avertissement accepté" : "Avertissement pas encore accepté", systemImage: "doc.text")
                .foregroundStyle(Theme.doux)
            ForEach(p.robots ?? []) { r in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(r.nom ?? r.id) · MT5 \(r.login ?? "") \(r.serveur ?? "")").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                    Text(r.attente_paiement == true ? "En attente du paiement"
                         : r.joignable != true ? "Robot arrêté / injoignable"
                         : r.connecte == true ? "Connecté · \(Int(r.equity ?? 0)) \(r.devise ?? "") · \(r.positions ?? 0) position(s) · \(r.trades ?? 0) trades"
                         : "PAS connecté")
                        .foregroundStyle(r.connecte == true ? Theme.vert : Theme.rouge)
                    if let e = r.erreur { Text("\(e.titre) (\(e.brut ?? ""))").foregroundStyle(Theme.rouge) }
                    if let j = r.journal, !j.isEmpty {
                        Button(journal ? "Cacher le journal" : "Voir le journal du robot") { withAnimation { journal.toggle() } }
                            .font(.caption.weight(.bold)).foregroundStyle(Theme.or)
                        if journal {
                            Text(j.joined(separator: "\n")).font(.system(size: 10, design: .monospaced)).foregroundStyle(Theme.doux).textSelection(.enabled)
                        }
                    }
                }
                .padding(10).background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .font(.footnote.weight(.semibold))
        .carte(14)
    }
}
