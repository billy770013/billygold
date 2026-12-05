import Foundation
import ActivityKit

// MARK: - Partagé entre l'app et le widget (16/11/2026)

import Security

enum Partage {
    /// Groupe de trousseau partagé entre l'app et le widget.
    /// (Pas d'App Group : xtool ne sait pas en créer.)
    ///
    /// À REMPLACER par le tien, sous la forme :
    ///     <IDENTIFIANT D'ÉQUIPE APPLE>.<préfixe>.<ton identifiant d'app>
    /// Ton identifiant d'équipe est sur developer.apple.com, en haut à droite.
    static let groupeTrousseau = "TONEQUIPE.TONPREFIXE.com.exemple.billygold"
    static let base = Config.base

    private static func lire(_ cle: String) -> Data? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "billygold.partage",
                                kSecAttrAccount as String: cle, kSecAttrAccessGroup as String: groupeTrousseau,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var r: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess ? r as? Data : nil
    }
    private static func ecrire(_ cle: String, _ v: Data?) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "billygold.partage",
                                   kSecAttrAccount as String: cle, kSecAttrAccessGroup as String: groupeTrousseau]
        SecItemDelete(base as CFDictionary)
        guard let v else { return }
        var a = base; a[kSecValueData as String] = v
        a[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock   // lisible écran verrouillé (widget)
        SecItemAdd(a as CFDictionary, nil)
    }

    /// jeton de LECTURE du widget (donné par le serveur à l'app, rangé dans le trousseau partagé)
    static var jetonWidget: String? {
        get { lire("jeton_widget").flatMap { String(data: $0, encoding: .utf8) } }
        set { ecrire("jeton_widget", newValue.map { Data($0.utf8) }) }
    }
    /// dernier résumé connu (le widget l'affiche si internet ne répond pas)
    static var dernierResume: ResumeWidget? {
        get { lire("resume_widget").flatMap { try? JSONDecoder().decode(ResumeWidget.self, from: $0) } }
        set { ecrire("resume_widget", newValue.flatMap { try? JSONEncoder().encode($0) }) }
    }

    static func chargerResume() async -> ResumeWidget? {
        guard let j = jetonWidget, let url = URL(string: base + "/widget/etat?jeton=" + j) else { return dernierResume }
        var req = URLRequest(url: url); req.timeoutInterval = 12; req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, rep) = try? await URLSession.shared.data(for: req), (rep as? HTTPURLResponse)?.statusCode == 200,
              let r = try? JSONDecoder().decode(ResumeWidget.self, from: data) else { return dernierResume }
        dernierResume = r
        return r
    }

    static func euros(_ v: Double, signe: Bool = false) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale(identifier: "fr_FR")
        f.maximumFractionDigits = abs(v) >= 1000 ? 0 : 2; f.minimumFractionDigits = abs(v) >= 1000 ? 0 : 2
        let t = (f.string(from: NSNumber(value: abs(v))) ?? "0") + " €"
        return signe ? (v >= 0 ? "+" : "−") + t : (v < 0 ? "−" + t : t)
    }
}

struct PositionWidget: Codable, Hashable {
    let nom: String
    let sens: Int
    let profit: Double
}
struct CompteWidget: Codable, Hashable, Identifiable {
    let id: String
    let nom: String
    let equity: Double
    let depart: Double
    let jour: Double
    let devise: String
    let connecte: Bool?
    let positions: [PositionWidget]
}
struct ResumeWidget: Codable, Hashable {
    let t: Double
    let comptes: [CompteWidget]
    let total: Double
    let jour: Double
}

/// Une bannière « trade en direct » (écran verrouillé + Dynamic Island).
/// ⚠️ Les noms des champs doivent rester ceux envoyés par le serveur (live.py : _attributs / _etat_contenu).
struct TradeAttributs: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var profit: Double
        var prix: Double
        var sl: Double
        var tp: Double
        var protege: Bool
        var ferme: Bool
        var t: Double
        // v2 (16/11 soir) — optionnels : les anciennes mises à jour n'ont pas ces champs
        var ouvert: Double? = nil       // heure d'ouverture (chrono qui tourne tout seul)
        var tactique: String? = nil
        var manuel: Bool? = nil
        var auStop: Double? = nil       // ce que rapporte / coûte le stop s'il est touché
        var aObjectif: Double? = nil    // ce que rapporte l'objectif
        var jourCompte: Double? = nil   // gain du jour du compte
        var equity: Double? = nil
        var devise: String? = nil
        var courbe: [Double]? = nil     // profit du trade au fil des mises à jour
    }
    var ticket: Int
    var compte: String
    var nomCompte: String
    var symbole: String
    var nom: String
    var sens: Int
    var entree: Double
    var taille: Double
}

extension TradeAttributs.ContentState {
    /// avancement du prix entre l'entrée (0) et l'objectif (1) ; négatif = vers le stop
    func avancement(entree: Double, sens: Int) -> Double {
        guard tp != entree, prix > 0 else { return 0 }
        return max(-1, min(1, (prix - entree) / (tp - entree)))
    }
}
