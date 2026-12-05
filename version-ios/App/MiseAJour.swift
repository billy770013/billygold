import SwiftUI

/// Vérifie s'il existe une nouvelle version publiée par BillyBuild et propose de l'installer.
@MainActor
final class MiseAJour: ObservableObject {
    @Published var dispo = false
    @Published var date = ""
    private var stampDispo = ""
    /// numéro de build de CETTE app (gravé à la compilation) : fiable quel que soit le mode d'installation.
    private var monBuild: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "" }

    func verifier() {
        guard let url = URL(string: Config.majURL + "/derniere.json?t=\(Int(Date().timeIntervalSince1970))") else { return }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        Task {
            guard let (data, _) = try? await URLSession.shared.data(for: req),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let stamp = obj["stamp"] as? String else { return }
            let buildEnLigne = (obj["build"] as? String) ?? ""
            // nouvelle version seulement si le build publié est DIFFÉRENT du mien (les builds augmentent dans le temps)
            if !buildEnLigne.isEmpty && !monBuild.isEmpty && buildEnLigne > monBuild {
                stampDispo = stamp
                date = (obj["date"] as? String) ?? ""
                dispo = true
            } else {
                dispo = false   // je suis à jour : pas de bandeau
            }
        }
    }

    func lancer() {
        let lien = "itms-services://?action=download-manifest&url=\(Config.majURL)/\(stampDispo)/manifest.plist"
        if let u = URL(string: lien) { UIApplication.shared.open(u) }
        dispo = false
    }
}
