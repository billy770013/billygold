import SwiftUI
import Security

/// Connexion multi-utilisateurs (15/11/2026) : chacun son identifiant, son compte démo MT5 et son robot.
/// Identifiant + mot de passe gardés dans le trousseau de l'iPhone (lisibles aussi par le rafraîchissement en arrière-plan).
enum Trousseau {
    private static let service = "com.exemple.billygold.connexion"
    static func lire(_ cle: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: cle, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var res: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &res) == errSecSuccess, let d = res as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func ecrire(_ cle: String, _ valeur: String) {
        effacer(cle)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: cle,
                                kSecValueData as String: Data(valeur.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        SecItemAdd(q as CFDictionary, nil)
    }
    static func effacer(_ cle: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: cle]
        SecItemDelete(q as CFDictionary)
    }
}

extension Config {
    static var utilisateur: String { Trousseau.lire("identifiant") ?? "" }
    static var motDePasse: String { Trousseau.lire("motDePasse") ?? "" }
}

/// Un compte démo branché à BillyGold (chacun a son robot). Billy : « or » et « btc » + ceux qu'il ajoute.
struct CompteBG: Codable, Identifiable, Equatable {
    let id: String
    let nom: String
    let marche: String
    let retirable: Bool?
    var emoji: String { marche == "btc" ? "₿" : "🥇" }

    static var tous: [CompteBG] {
        guard let d = UserDefaults.standard.data(forKey: "bg_comptes"), let l = try? JSONDecoder().decode([CompteBG].self, from: d), !l.isEmpty else {
            return [CompteBG(id: "or", nom: "Or", marche: "or", retirable: false)]
        }
        return l
    }
    static func enregistrer(_ l: [CompteBG]) { UserDefaults.standard.set(try? JSONEncoder().encode(l), forKey: "bg_comptes") }
}

@MainActor
final class Session: ObservableObject {
    @Published var connecte = !Config.utilisateur.isEmpty && !Config.motDePasse.isEmpty
    @Published var identifiant = Config.utilisateur

    @Published var comptes = CompteBG.tous
    @Published var abonnement: Abonnement?
    /// Accès : gratuit (Billy, Dylan) ou abonnement payé. nil = pas encore su -> on laisse passer (le serveur bloque de toute façon).
    var bloque: Bool { abonnement?.actif == false }

    struct Abonnement: Decodable {
        let actif: Bool
        let gratuit: Bool?
        let statut: String?
        let fin: Double?
        let resilie: Bool?
        let prix: Double?
        let paiement_pret: Bool?
    }
    @Published var reelAutorise = UserDefaults.standard.bool(forKey: "bg_reel")
    @Published var estBilly = UserDefaults.standard.bool(forKey: "bg_billy")
    private struct Moi: Decodable { let identifiant: String; let btc: Bool; let comptes: [CompteBG]?; let abonnement: Abonnement?; let reel_autorise: Bool?; let billy: Bool?
        let avertissement_ok: Bool?; let aide_non_lus: Int?; let admin_messages: Int? }
    /// 21/11 : avertissement sur les risques accepté ? messages de Billy pas lus ? (Billy : messages des utilisateurs pas lus)
    @Published var avertissementOk = true
    @Published var aideNonLus = 0
    @Published var adminMessages = 0
    private struct Reponse: Decodable { let ok: Bool?; let message: String? }

    /// Vérifie identifiant + mot de passe auprès du serveur. Renvoie un message d'erreur, ou nil si c'est bon.
    func connecter(_ ident: String, _ mdp: String) async -> String? {
        let ident = ident.trimmingCharacters(in: .whitespaces).lowercased()
        guard !ident.isEmpty, !mdp.isEmpty else { return "Mets ton identifiant et ton mot de passe." }
        var req = URLRequest(url: URL(string: Config.base + "/moi")!)
        req.timeoutInterval = 20
        req.setValue("Basic " + Data("\(ident):\(mdp)".utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        do {
            let (data, rep) = try await URLSession.shared.data(for: req)
            let code = (rep as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 { return "Identifiant ou mot de passe faux." }
            guard code == 200, let moi = try? JSONDecoder().decode(Moi.self, from: data) else { return "Serveur indisponible (\(code))." }
            Trousseau.ecrire("identifiant", moi.identifiant)
            Trousseau.ecrire("motDePasse", mdp)
            if let l = moi.comptes, !l.isEmpty { CompteBG.enregistrer(l); comptes = l }
            abonnement = moi.abonnement
            avertissementOk = moi.avertissement_ok ?? true
            aideNonLus = moi.aide_non_lus ?? 0
            adminMessages = moi.admin_messages ?? 0
            reelAutorise = moi.reel_autorise ?? false; UserDefaults.standard.set(reelAutorise, forKey: "bg_reel")
            estBilly = moi.billy ?? false; UserDefaults.standard.set(estBilly, forKey: "bg_billy")
            if !comptes.contains(where: { $0.id == UserDefaults.standard.string(forKey: "bg_marche") }) {
                UserDefaults.standard.set(comptes.first?.id ?? "or", forKey: "bg_marche")
            }
            identifiant = moi.identifiant
            connecte = true
            return nil
        } catch {
            return "Pas de connexion internet."
        }
    }

    /// Nouveau compte : code d'invitation (donné par Billy) + identifiant + mot de passe + compte démo MT5.
    func creer(ident: String, mdp: String, login: String, mdpMT5: String, serveur: String) async -> String? {
        var req = URLRequest(url: URL(string: Config.base + "/creer")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 90
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "identifiant": ident.trimmingCharacters(in: .whitespaces).lowercased(), "motDePasse": mdp,
            "login": login.trimmingCharacters(in: .whitespaces), "password": mdpMT5,
            "server": serveur.trimmingCharacters(in: .whitespaces)])
        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            let r = try? JSONDecoder().decode(Reponse.self, from: data)
            guard r?.ok == true else { return r?.message ?? "Le serveur a refusé." }
            return await connecter(ident, mdp)
        } catch {
            return "Pas de connexion internet."
        }
    }

    func deconnecter() {
        Trousseau.effacer("identifiant"); Trousseau.effacer("motDePasse")
        UserDefaults.standard.removeObject(forKey: "bg_comptes"); UserDefaults.standard.removeObject(forKey: "bg_marche")
        comptes = CompteBG.tous; identifiant = ""; connecte = false; abonnement = nil
        estBilly = false; UserDefaults.standard.set(false, forKey: "bg_billy")
    }

    /// Ouvre la page de paiement Stripe (abonnement mensuel) ou la page pour gérer / résilier.
    func ouvrirPaiement(gerer: Bool = false) async -> String? {
        let (ok, msg, _, url) = await posterURL(gerer ? "/abonnement/gerer" : "/abonnement/payer")
        guard ok, let u = url.flatMap(URL.init(string:)) else { return msg.isEmpty ? "Le paiement ne répond pas." : msg }
        await UIApplication.shared.open(u)
        return nil
    }
    private func posterURL(_ chemin: String) async -> (Bool, String, String?, String?) {
        var req = URLRequest(url: URL(string: Config.base + chemin)!)
        req.httpMethod = "POST"; req.timeoutInterval = 40
        req.setValue("Basic " + Data("\(Config.utilisateur):\(Config.motDePasse)".utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return (false, "Pas de connexion internet.", nil, nil) }
        return (j["ok"] as? Bool ?? false, j["message"] as? String ?? "", nil, j["url"] as? String)
    }

    /// Relit la liste des comptes (au démarrage, après un ajout / un retrait).
    func rafraichir() async { if connecte { _ = await connecter(Config.utilisateur, Config.motDePasse) } }

    private func poster(_ chemin: String, _ corps: [String: Any]) async -> (Bool, String, String?) {
        var req = URLRequest(url: URL(string: Config.base + chemin)!)
        req.httpMethod = "POST"; req.timeoutInterval = 90
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Basic " + Data("\(Config.utilisateur):\(Config.motDePasse)".utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        req.httpBody = try? JSONSerialization.data(withJSONObject: corps)
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return (false, "Pas de connexion internet.", nil) }
        return (j["ok"] as? Bool ?? false, j["message"] as? String ?? "", j["id"] as? String)
    }

    /// Ajoute un compte démo MT5 (un robot de plus). Renvoie (erreur, id du nouveau compte).
    func ajouterCompte(nom: String, login: String, mdp: String, serveur: String) async -> (String?, String?) {
        let (ok, msg, id) = await poster("/comptes/ajouter", ["nom": nom, "login": login.trimmingCharacters(in: .whitespaces),
                                                               "password": mdp, "server": serveur.trimmingCharacters(in: .whitespaces)])
        if ok { await rafraichir() }
        return (ok ? nil : (msg.isEmpty ? "Le serveur a refusé." : msg), id)
    }

    func retirerCompte(_ id: String) async -> String? {
        let (ok, msg, _) = await poster("/comptes/retirer", ["id": id])
        if ok { await rafraichir() }
        return ok ? nil : msg
    }
}

/// Écran de connexion / création de compte.
struct EcranConnexion: View {
    @EnvironmentObject var session: Session
    @State private var creation = false
    @State private var ident = ""
    @State private var mdp = ""
    @State private var login = ""
    @State private var mdpMT5 = ""
    @State private var serveur = "MetaQuotes-Demo"
    @State private var erreur: String?
    @State private var envoi = false

    var body: some View {
        ZStack {
            FondOr()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Image(uiImage: Logo.image ?? UIImage()).resizable().frame(width: 76, height: 76)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .shadow(color: Theme.or.opacity(0.5), radius: 14)
                        .padding(.top, 40)
                    Text("BillyGold").font(.system(size: 36, weight: .bold)).foregroundStyle(.white)
                    Text(creation ? "Ton robot de l’or sur ton compte démo (argent fictif)." : "Connecte-toi pour voir ton robot.")
                        .font(.subheadline).foregroundStyle(Theme.doux)

                    HStack(spacing: 4) {
                        onglet("Se connecter", !creation) { creation = false }
                        onglet("Créer mon compte", creation) { creation = true }
                    }
                    .padding(4).background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .leading, spacing: 10) {
                        champ("Identifiant", $ident)
                        champ("Mot de passe", $mdp, secret: true)
                    }.carte()

                    if creation {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Ton compte démo MetaTrader 5", systemImage: "chart.line.uptrend.xyaxis")
                                .font(.headline).foregroundStyle(Theme.or)
                            Text("Mets ici le numéro (Login), le mot de passe PRINCIPAL et le serveur de ton compte démo MetaTrader 5. Le robot refuse tout compte réel.")
                                .font(.footnote).foregroundStyle(Theme.doux)
                            BoutonGuideMT5()
                            champ("Numéro de compte (login)", $login, clavier: .numberPad)
                            champ("Mot de passe MT5", $mdpMT5, secret: true)
                            champ("Serveur", $serveur)
                        }.carte()
                    }

                    if let e = erreur {
                        Label(e, systemImage: "exclamationmark.triangle.fill").font(.footnote.weight(.semibold)).foregroundStyle(Theme.rouge).carte(14)
                    }
                    Button {
                        envoi = true; erreur = nil
                        Task {
                            erreur = creation
                                ? await session.creer(ident: ident, mdp: mdp, login: login, mdpMT5: mdpMT5, serveur: serveur)
                                : await session.connecter(ident, mdp)
                            envoi = false
                        }
                    } label: {
                        HStack { if envoi { ProgressView().tint(.white) }; Text(creation ? "Créer mon compte" : "Se connecter") }
                    }
                    .buttonStyle(BoutonVerre(teinte: Theme.orFonce))
                    .disabled(envoi)
                }
                .padding(20)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func onglet(_ t: String, _ choisi: Bool, _ action: @escaping () -> Void) -> some View {
        Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { erreur = nil; action() } } label: {
            Text(t).font(.system(size: 15, weight: .heavy))
                .foregroundStyle(choisi ? Color(red: 0.24, green: 0.15, blue: 0) : .white)
                .frame(maxWidth: .infinity).padding(.vertical, 10)
                .background(choisi ? AnyShapeStyle(Theme.degradeOr) : AnyShapeStyle(Color.clear), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func champ(_ titre: String, _ valeur: Binding<String>, secret: Bool = false, clavier: UIKeyboardType = .default, majuscules: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titre).font(.caption.weight(.semibold)).foregroundStyle(Theme.doux)
            Group {
                if secret { SecureField("", text: valeur) } else { TextField("", text: valeur) }
            }
            .keyboardType(clavier)
            .textInputAutocapitalization(majuscules ? .characters : .never)
            .autocorrectionDisabled()
            .padding(12)
            .background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .foregroundStyle(.white)
        }
    }
}


/// Page d'abonnement : s'affiche tant que l'abonnement n'est pas payé (Billy et Dylan ne la voient jamais).
struct EcranAbonnement: View {
    @EnvironmentObject var session: Session
    @Environment(\.scenePhase) private var phase
    @State private var erreur: String?
    @State private var envoi = false
    @State private var avertissement = false
    @State private var aide = false

    private func payer() {
        envoi = true; erreur = nil
        Task { erreur = await session.ouvrirPaiement(); envoi = false }
    }

    var body: some View {
        ZStack {
            FondOr()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Image(uiImage: Logo.image ?? UIImage()).resizable().frame(width: 76, height: 76)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .shadow(color: Theme.or.opacity(0.5), radius: 14).padding(.top, 40)
                    Text("Abonnement BillyGold").font(.system(size: 32, weight: .bold)).foregroundStyle(.white)
                    Text("Salut \(session.identifiant) 👋 Ton compte est créé. Abonne-toi pour lancer ton robot.")
                        .font(.subheadline).foregroundStyle(Theme.doux)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(Int(session.abonnement?.prix ?? 20)) €").font(.system(size: 44, weight: .heavy)).foregroundStyle(Theme.or)
                            Text("/ mois").font(.headline).foregroundStyle(Theme.doux)
                        }
                        ForEach(["Ton robot de l’or 24 h/24 sur ton compte démo", "Équipe de 3 tactiques testées sur des années d’historique",
                                 "Cockpit, graphique, calendrier des gains, historique", "Plusieurs comptes démo, notifications des trades",
                                 "Sans engagement : tu arrêtes quand tu veux"], id: \.self) { t in
                            Label(t, systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(.white)
                                .symbolRenderingMode(.palette).foregroundStyle(Theme.vert, .white)
                        }
                    }.carte()
                    if let e = erreur {
                        Label(e, systemImage: "exclamationmark.triangle.fill").font(.footnote.weight(.semibold)).foregroundStyle(Theme.rouge).carte(14)
                    }
                    Button {
                        if session.avertissementOk { payer() } else { avertissement = true }   // 21/11 : risques acceptés avant de payer
                    } label: { HStack { if envoi { ProgressView().tint(.white) }; Text("S’abonner — \(Int(session.abonnement?.prix ?? 20)) €/mois") } }
                    .buttonStyle(BoutonVerre(teinte: Theme.orFonce)).disabled(envoi)
                    Button { Task { await session.rafraichir() } } label: { Text("J’ai payé, vérifier") }.buttonStyle(BoutonVerre())
                    Text("Paiement sécurisé par Stripe (carte, Apple Pay). Compte démo : aucun argent réel n’est tradé.")
                        .font(.caption).foregroundStyle(Theme.tresDoux)
                    Button { aide = true } label: { Label("J’ai un problème", systemImage: "lifepreserver.fill") }.buttonStyle(BoutonVerre())
                    Button("Se déconnecter") { session.deconnecter() }.font(.footnote).foregroundStyle(Theme.doux).padding(.top, 8)
                }.padding(20)
            }
        }
        .sheet(isPresented: $avertissement) { AvertissementView { session.avertissementOk = true; payer() } }
        .sheet(isPresented: $aide) { NavigationStack { AideView() } }
        .preferredColorScheme(.dark)
        .onChange(of: phase) { _, p in if p == .active { Task { await session.rafraichir() } } }   // retour de Stripe
        .task { while !Task.isCancelled { try? await Task.sleep(nanoseconds: 5_000_000_000); await session.rafraichir() } }
    }
}

/// Logo BillyGold (lingot d'or, 15/11) : fichier logo.png copié tel quel dans l'app (BillyBuild ne compile pas les catalogues d'images).
enum Logo {
    static let image: UIImage? = Bundle.main.url(forResource: "logo", withExtension: "png")
        .flatMap { try? Data(contentsOf: $0) }.flatMap(UIImage.init)
}
