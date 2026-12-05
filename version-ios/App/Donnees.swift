import Foundation
import SwiftUI

// MARK: - Modèles (format de /billygold/api/etat)

struct Signal: Decodable { let sens: String; let conf: Double }

struct PositionM: Decodable, Identifiable {
    let symbole: String
    let nom: String
    let ticket: Int
    let sens: Int
    let entree: Double
    let sl: Double
    let tp: Double
    let taille: Double
    let profit: Double
    let ouvert: Int
    let prix: Double?
    let echeance: String?
    let tactique: String?
    let manuel: Bool?
    let au_stop: Double?
    let a_objectif: Double?
    var id: Int { ticket }
}

struct Trade: Decodable, Identifiable {
    let t: Int
    let t_entree: Int?
    let symbole: String?
    let nom: String?
    let sens: String
    let entree: Double
    let sortie: Double
    let pnl: Double
    let raison: String
    let lot: Double?
    let ticket: Int?
    let tactique: String?
    let manuel: Bool?
    var id: String { "\(ticket ?? 0)-\(t)" }
}

struct StatsV: Decodable { let rend: Double; let dd: Double; let n: Int; let pf: Double? }

struct Condition: Decodable, Hashable { let texte: String; let ok: Bool; let detail: String? }

struct Conditions: Decodable {
    let achat: [Condition]
    let vente: [Condition]
    let robot: [Condition]?
    let si_maintenant: String?
    let equipe: [MembreEquipe]?
}

struct StatsM: Decodable { let rend: Double; let dd: Double; let n: Int; let reus: Double?; let pf: Double? }

struct MembreEquipe: Decodable, Identifiable {
    let id: String
    let nom: String
    let description: String?
    let sl: Double?
    let tp: Double?
    let test: StatsM?
    let risque_pct: Double?
    let achat: [Condition]
    let vente: [Condition]
    let si_maintenant: String?
    let position: Int?
    /// sens que le bouton « Lancer maintenant » peut envoyer ("ACHAT", "VENTE") ; absent = robot pas à jour, pas de bouton
    let lancer: [String]?
}

struct EntreeJournal: Decodable, Identifiable {
    let t: Int
    let symbole: String
    let nom: String?
    let echeance: String?
    let prix: Double?
    let decision: String?
    let titre: String?
    let raison: String?
    let manque: [String]?
    let tactique: String?
    var id: String { "\(symbole)-\(t)-\(tactique ?? "")-\(decision ?? "")" }
}

struct Marche: Decodable {
    let nom: String
    let actif: Bool
    let demande: Bool?
    let valide: Bool
    let echeance: String?
    let verification: StatsV?
    let echeances_validees: [String]?
    let signal: Signal?
    let prix: Double?
    let blocage: String?
    let prochaine_analyse: Int?
    let conditions: Conditions?
    let mode: String?
}

struct JourPnl: Decodable { let jour: String; let pnl: Double }
struct StatMarche: Decodable { let nb: Int; let pnl: Double; let gagnants: Int }

struct StatsT: Decodable {
    let nb: Int
    let gagnants: Int?
    let taux: Double?
    let total: Double?
    let gain_moyen: Double?
    let perte_moyenne: Double?
    let facteur_profit: Double?
    let meilleur_trade: Double?
    let pire_trade: Double?
    let meilleur_jour: JourPnl?
    let pire_jour: JourPnl?
    let par_marche: [String: StatMarche]?
    let aujourdhui: Double?
    let semaine: Double?
}

struct Annonce: Decodable, Identifiable {
    let t: Int
    let pays: String
    let titre: String
    let prevision: String?
    var id: String { "\(t)-\(pays)-\(titre)" }
}

struct Statut: Decodable { let bloque_jour: Bool?; let hors_horaires: Bool?; let equity_debut_jour: Double? }

struct Horaires: Codable, Equatable { var actif: Bool; var debut: Int; var fin: Int }

struct Reglages: Codable, Equatable {
    var echeance = "H4"
    var actif = true
    var risque_pct = 1.0
    var perte_max_jour_pct = 3.0
    var pause_annonces = true
    var annonces_minutes = 30
    var horaires = Horaires(actif: false, debut: 8, fin: 22)
    var marches: [String: Bool] = ["XAUUSD": true]
    var alertes = true
    var resumes = true
    var mode = "equipe"
    var securiser = true

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        echeance = (try? c.decode(String.self, forKey: .echeance)) ?? "H4"
        actif = (try? c.decode(Bool.self, forKey: .actif)) ?? true
        risque_pct = (try? c.decode(Double.self, forKey: .risque_pct)) ?? 1
        perte_max_jour_pct = (try? c.decode(Double.self, forKey: .perte_max_jour_pct)) ?? 3
        pause_annonces = (try? c.decode(Bool.self, forKey: .pause_annonces)) ?? true
        annonces_minutes = (try? c.decode(Int.self, forKey: .annonces_minutes)) ?? 30
        horaires = (try? c.decode(Horaires.self, forKey: .horaires)) ?? Horaires(actif: false, debut: 8, fin: 22)
        marches = (try? c.decode([String: Bool].self, forKey: .marches)) ?? ["XAUUSD": true]
        alertes = (try? c.decode(Bool.self, forKey: .alertes)) ?? true
        resumes = (try? c.decode(Bool.self, forKey: .resumes)) ?? true
        mode = (try? c.decode(String.self, forKey: .mode)) ?? "equipe"
        securiser = (try? c.decode(Bool.self, forKey: .securiser)) ?? true
    }
}

struct Etat: Decodable {
    let compte: Int?
    let devise: String?
    let depart: Double?
    let solde: Double?
    let equity: Double?
    let marge_libre: Double?
    let positions: [PositionM]?
    let trades: [Trade]?
    let courbe: [[Double]]?
    let drawdown: Double?
    let maj: Int?
    let spot: Double?
    let signal: Signal?
    let connecte: Bool?
    let reglages: Reglages?
    let marches: [String: Marche]?
    let stats: StatsT?
    let annonces: [Annonce]?
    let statut: Statut?
    let prochaine_analyse: Int?
    let journal: [EntreeJournal]?
    let mt5: EtatMT5?
}

/// Compte démo MT5 d'un utilisateur (absent pour Billy).
struct EtatMT5: Decodable {
    let login: String?
    let serveur: String?
    let connecte: Bool?
    let refus_reel: Bool?
    let connexion_ko: Bool?
    let reel: Bool?
    let limites: LimitesReel?
}
struct LimitesReel: Decodable { let perte_max_trade: Double?; let perte_max_jour: Double?; let lot_max: Double?; let part_max_pct: Double? }

struct Bougie: Decodable { let t: Int; let open: Double; let high: Double; let low: Double; let close: Double }

struct DonneesGraphique: Decodable {
    let symbole: String?
    let echeance: String?
    let bougies: [Bougie]
    let ema_f: [Double]?
    let ema_l: [Double]?
    let trades: [Trade]?
    let positions: [PositionM]?
    let decalage: Int?
}

// MARK: - Accès au serveur

@MainActor
final class Moteur: ObservableObject {
    @Published var etat: Etat?
    @Published var erreur: String?
    @Published var reglages = Reglages()
    @Published var envoi = false
    @Published var message: String?
    @Published var confirmation: Date?
    /// « or » ou « btc » : chaque marché a son propre compte démo et son propre robot
    @Published var marche: String = UserDefaults.standard.string(forKey: "bg_marche") ?? "or"

    /// marche = id du compte choisi ; son marché réel (« or » / « btc ») vient de la liste des comptes
    var compte: CompteBG { CompteBG.tous.first { $0.id == marche } ?? CompteBG.tous[0] }
    var estBTC: Bool { compte.marche == "btc" }
    /// Compte RÉEL (argent réel) : affiché en rouge partout
    var estReel: Bool { etat?.mt5?.reel == true }
    var motCompte: String { estReel ? "RÉEL" : "démo" }
    var symbolePrincipal: String { estBTC ? "BTCUSD" : "XAUUSD" }

    /// Après une connexion / déconnexion : on repart de zéro (pas les chiffres de l'utilisateur d'avant).
    func changerCompte() {
        let m = UserDefaults.standard.string(forKey: "bg_marche") ?? ""
        marche = CompteBG.tous.contains { $0.id == m } ? m : CompteBG.tous[0].id
        etat = nil; erreur = nil; reglages = Reglages()
    }

    func changerMarche(_ m: String) {
        guard m != marche else { return }
        marche = m
        UserDefaults.standard.set(m, forKey: "bg_marche")
        etat = nil; erreur = nil
        Task { await charger() }
    }

    private func requete(_ chemin: String, _ requeteur: String = "") -> URLRequest {
        let sep = chemin.contains("?") ? "&" : "?"
        var req = URLRequest(url: URL(string: Config.base + chemin + "\(sep)compte=\(compte.id)&marche=\(compte.marche)&t=\(Int(Date().timeIntervalSince1970))")!)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 20
        let auth = Data("\(Config.utilisateur):\(Config.motDePasse)".utf8).base64EncodedString()
        req.setValue("Basic " + auth, forHTTPHeaderField: "Authorization")
        return req
    }

    func charger() async {
        do {
            let demande = marche
            let (data, rep) = try await URLSession.shared.data(for: requete("/api/etat"))
            guard demande == marche else { return }   // l'utilisateur a changé d'onglet entre-temps
            if (rep as? HTTPURLResponse)?.statusCode == 402 {   // abonnement fini : la page d'abonnement s'affiche
                NotificationCenter.default.post(name: .abonnementFini, object: nil); return
            }
            guard (rep as? HTTPURLResponse)?.statusCode == 200 else {
                let m = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["message"] as? String   // 21/11 : message clair du serveur
                erreur = m ?? "Serveur indisponible (\((rep as? HTTPURLResponse)?.statusCode ?? 0))."; return
            }
            let e = try JSONDecoder().decode(Etat.self, from: data)
            etat = e
            Notifs.verifier(e)
            Live.apres(e, compte: compte)   // 16/11 : widget + bannière du trade en direct
            if let r = e.reglages, !envoi { reglages = r }
            erreur = nil
        } catch {
            erreur = "Connexion impossible. Vérifie ta connexion internet."
        }
    }

    /// unite : "M15", "H1", "H4", "D1" ou "W1" = long historique (bougie en cours comprise)
    func graphique(_ symbole: String, unite: String? = nil) async -> DonneesGraphique? {
        let chemin = "/api/bougies?symbole=\(symbole)" + (unite.map { "&unite=\($0)" } ?? "")
        guard let (data, _) = try? await URLSession.shared.data(for: requete(chemin)) else { return nil }
        return try? JSONDecoder().decode(DonneesGraphique.self, from: data)
    }

    func enregistrer(_ r: Reglages) async {
        reglages = r
        envoi = true
        defer { envoi = false }
        var req = requete("/api/reglages")
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONEncoder().encode(r)
        if let (data, _) = try? await URLSession.shared.data(for: req),
           let nouv = try? JSONDecoder().decode(Reglages.self, from: data) {
            reglages = nouv
            confirmation = Date()
        }
        envoi = false
        // le robot se réveille dès qu'un réglage change : on recharge tout de suite puis une fois appliqué
        await charger()
        for attente in [2, 4] {
            try? await Task.sleep(nanoseconds: UInt64(attente) * 1_000_000_000)
            await charger()
        }
    }

    /// Compte RÉEL : pertes max réglées par l'utilisateur (en argent du compte).
    func enregistrerPlafonds(trade: Double, jour: Double, lot: Double, part: Double = 10) async {
        envoi = true
        var req = requete("/api/reglages")
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["plafonds": ["perte_max_trade": trade, "perte_max_jour": jour, "lot_max": lot, "part_max_pct": part]])
        if (try? await URLSession.shared.data(for: req)) != nil { confirmation = Date() }
        envoi = false
        await charger()
    }

    func commande(_ action: String, ticket: Int? = nil) async {
        var req = requete("/api/commande")
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var corps: [String: Any] = ["action": action]
        if let ticket { corps["ticket"] = ticket }
        req.httpBody = try? JSONSerialization.data(withJSONObject: corps)
        if let (data, _) = try? await URLSession.shared.data(for: req),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            message = obj["message"] as? String
        }
        // le serveur ne répond qu'une fois la commande exécutée par le robot : on recharge tout de suite
        await charger()
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        await charger()
    }

    /// Bouton « Lancer un trade maintenant » sous une tactique : le robot ouvre tout de suite un trade pour cette
    /// tactique (même stop, même objectif, même taille), sans attendre la fin de la bougie.
    /// Renvoie (lancé ou non, phrase du robot).
    func lancer(tactique: String, symbole: String, sens: String) async -> (Bool, String) {
        var req = requete("/api/commande")
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let corps: [String: Any] = ["action": "lancer", "tactique": tactique, "symbole": symbole, "sens": sens]
        req.httpBody = try? JSONSerialization.data(withJSONObject: corps)
        var fait = false
        var texte = "Pas de réponse du serveur. Regarde tes positions avant de recommencer."
        if let (data, _) = try? await URLSession.shared.data(for: req),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            fait = obj["fait"] as? Bool ?? false
            texte = obj["message"] as? String ?? texte
        }
        await charger()
        return (fait, texte)
    }
}

// MARK: - Mise en forme

enum Format {
    static func symbole(_ devise: String?) -> String {
        switch devise ?? "EUR" { case "USD": return "$"; case "EUR": return "€"; default: return devise ?? "€" }
    }
    static func argent(_ v: Double, _ devise: String?, signe: Bool = false, decimales: Int = 0) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal; f.locale = Locale(identifier: "fr_FR")
        f.minimumFractionDigits = decimales; f.maximumFractionDigits = decimales
        let s = f.string(from: NSNumber(value: abs(v))) ?? "0"
        let pre = signe ? (v >= 0 ? "+" : "−") : (v < 0 ? "−" : "")
        return pre + s + " " + symbole(devise)
    }
    /// écart de prix (distance jusqu'au stop / à l'objectif) : 2 décimales sur l'or et les indices, 5 sur les devises
    static func ecart(_ v: Double, ref: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal; f.locale = Locale(identifier: "fr_FR")
        let d = ref < 10 ? 5 : 2
        f.minimumFractionDigits = d; f.maximumFractionDigits = d
        return f.string(from: NSNumber(value: v)) ?? String(v)
    }
    static func prix(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal; f.locale = Locale(identifier: "fr_FR")
        let d = v < 10 ? 5 : (v < 300 ? 3 : 2)
        f.minimumFractionDigits = d; f.maximumFractionDigits = d
        return f.string(from: NSNumber(value: v)) ?? "0"
    }
    static func pct(_ v: Double, decimales: Int = 1, signe: Bool = false) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal; f.locale = Locale(identifier: "fr_FR")
        f.minimumFractionDigits = decimales; f.maximumFractionDigits = decimales
        let s = f.string(from: NSNumber(value: abs(v))) ?? "0"
        return (signe ? (v >= 0 ? "+" : "−") : (v < 0 ? "−" : "")) + s + " %"
    }
    static func heure(_ t: Int, _ format: String = "dd/MM HH:mm") -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = format
        f.timeZone = TimeZone(identifier: "Europe/Paris")
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(t)))
    }
    static func echeance(_ e: String?) -> String {
        ["M30": "30 min", "H1": "1 heure", "H4": "4 heures", "D1": "1 jour"][e ?? ""] ?? (e ?? "—")
    }
    static func echeanceCourte(_ e: String?) -> String {
        ["M30": "30 min", "H1": "1 h", "H4": "4 h", "D1": "1 jour"][e ?? ""] ?? (e ?? "—")
    }
    static func drapeau(_ pays: String) -> String {
        ["USD": "🇺🇸", "EUR": "🇪🇺", "GBP": "🇬🇧", "JPY": "🇯🇵", "AUD": "🇦🇺", "CHF": "🇨🇭", "CAD": "🇨🇦", "NZD": "🇳🇿", "CNY": "🇨🇳"][pays] ?? "🌐"
    }
    static let ordreMarches = ["BTCUSD", "XAUUSD", "XAGUSD", "US30", "US500", "USTEC", "DE40", "EURUSD", "USDCHF", "USDJPY", "AUDUSD"]
}


extension Notification.Name { static let abonnementFini = Notification.Name("bg_abonnement_fini") }
