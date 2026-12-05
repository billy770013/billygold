import Foundation
import ActivityKit
import WidgetKit

// MARK: - Widget + activité en direct côté app (16/11/2026)
// - range le jeton de lecture du widget dans l'App Group et rafraîchit le widget ;
// - envoie au serveur les jetons ActivityKit (démarrage à distance + mises à jour) ;
// - quand l'app est ouverte : démarre la bannière d'une position qui n'en a pas, ferme celles des trades finis.

enum Live {
    private static var demarre = false

    private static func requete(_ chemin: String, corps: [String: Any]? = nil) -> URLRequest {
        var req = URLRequest(url: URL(string: Config.base + chemin)!)
        req.timeoutInterval = 15
        req.setValue("Basic " + Data("\(Config.utilisateur):\(Config.motDePasse)".utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        if let corps {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: corps)
        }
        return req
    }

    private static func envoyer(_ corps: [String: Any]) {
        Task { _ = try? await URLSession.shared.data(for: requete("/live/jetons", corps: corps)) }
    }

    private static func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }

    /// À appeler une fois connecté (au lancement de l'app).
    static func demarrer() {
        guard !Config.utilisateur.isEmpty, !demarre else { return }
        demarre = true
        // jeton du widget
        Task {
            if let (data, rep) = try? await URLSession.shared.data(for: requete("/widget/jeton")),
               (rep as? HTTPURLResponse)?.statusCode == 200,
               let j = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["jeton"] as? String {
                Partage.jetonWidget = j
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        // jeton « démarrage à distance » : le serveur peut ouvrir la bannière même app fermée (iOS 17.2+)
        if #available(iOS 17.2, *) {
            Task {
                for await t in Activity<TradeAttributs>.pushToStartTokenUpdates { envoyer(["start": hex(t)]) }
            }
        }
        // jetons de mise à jour de chaque bannière (déjà ouvertes + nouvelles)
        for a in Activity<TradeAttributs>.activities { suivre(a) }
        Task {
            for await a in Activity<TradeAttributs>.activityUpdates { suivre(a) }
        }
    }

    private static var suivies = Set<String>()
    private static func suivre(_ a: Activity<TradeAttributs>) {
        guard !suivies.contains(a.id) else { return }
        suivies.insert(a.id)
        Task {
            for await t in a.pushTokenUpdates {
                envoyer(["activite": ["ticket": a.attributes.ticket, "compte": a.attributes.compte, "jeton": hex(t)]])
            }
        }
    }

    /// Interrupteur « Trades en direct » des Réglages (par iPhone ; activé par défaut)
    static var actif: Bool { UserDefaults.standard.object(forKey: "live_actif") as? Bool ?? true }

    static func changer(_ oui: Bool) {
        UserDefaults.standard.set(oui, forKey: "live_actif")
        envoyer(["actif": oui])            // le serveur arrête (ou reprend) les bannières à distance
        guard !oui else { return }
        for a in Activity<TradeAttributs>.activities {   // on ferme tout de suite celles qui sont affichées
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    private static var dernierRafraichissement = Date.distantPast

    /// Après chaque chargement de l'état d'un compte (app ouverte).
    static func apres(_ e: Etat, compte: CompteBG) {
        if Date().timeIntervalSince(dernierRafraichissement) > 120 {
            dernierRafraichissement = Date()
            WidgetCenter.shared.reloadAllTimelines()
        }
        guard actif, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let positions = e.positions ?? []
        let ouverts = Set(positions.map(\.ticket))
        let actives = Activity<TradeAttributs>.activities
        // bannières des trades fermés sur CE compte : on les termine
        for a in actives where a.attributes.compte == compte.id && !ouverts.contains(a.attributes.ticket) && a.activityState == .active {
            var fin = a.content.state; fin.ferme = true; fin.t = Date().timeIntervalSince1970
            Task { await a.end(ActivityContent(state: fin, staleDate: nil), dismissalPolicy: .after(.now.addingTimeInterval(15 * 60))) }
        }
        // positions sans bannière : on la démarre (le serveur la mettra à jour ensuite)
        for p in positions where !actives.contains(where: { $0.attributes.ticket == p.ticket }) {
            let attr = TradeAttributs(ticket: p.ticket, compte: compte.id, nomCompte: compte.nom, symbole: p.symbole, nom: p.nom,
                                      sens: p.sens, entree: p.entree, taille: p.taille)
            let etat = TradeAttributs.ContentState(profit: p.profit, prix: p.prix ?? p.entree, sl: p.sl, tp: p.tp,
                                                   protege: p.sl > 0 && (p.sl - p.entree) * Double(p.sens) >= -1e-9, ferme: false,
                                                   t: Date().timeIntervalSince1970)
            if (try? Activity.request(attributes: attr, content: ActivityContent(state: etat, staleDate: nil), pushType: .token)) != nil {
                envoyer(["demarre": p.ticket])
            }
        }
    }
}
