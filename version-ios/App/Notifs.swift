import Foundation
import UserNotifications
import BackgroundTasks

/// Notifications de l'app : à chaque nouveau trade ouvert ou fermé (avec le montant),
/// détecté quand l'app est ouverte ou quand iOS la rafraîchit en arrière-plan.
enum Notifs {
    static let tache = "com.exemple.billygold.rafraichir"
    private static let clePos = "bg.notif.positions"
    private static let cleTrades = "bg.notif.trades"

    static func demanderAutorisation() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in if ok { AppDelegate.demanderJeton() } }
    }

    /// Compare l'état reçu avec ce qui a déjà été notifié et envoie les nouveautés.
    static func verifier(_ e: Etat) {
        let d = UserDefaults.standard
        let pos = (e.positions ?? []).map { String($0.ticket) }
        let trades = (e.trades ?? []).compactMap { $0.ticket.map(String.init) }
        guard let vuesPos = d.stringArray(forKey: clePos), let vuesTrades = d.stringArray(forKey: cleTrades) else {
            // premier lancement : on mémorise sans notifier l'existant
            d.set(pos, forKey: clePos); d.set(trades, forKey: cleTrades); return
        }
        for p in e.positions ?? [] where !vuesPos.contains(String(p.ticket)) {
            envoyer(titre: "\(p.sens == 1 ? "🟢 ACHAT" : "🔴 VENTE") \(p.nom) · \(String(format: "%.2f", p.taille)) lot",
                    texte: "Entrée \(Format.prix(p.entree)) · stop \(Format.prix(p.sl)) · objectif \(Format.prix(p.tp))",
                    id: "pos-\(p.ticket)")
        }
        for t in e.trades ?? [] {
            guard let k = t.ticket.map(String.init), !vuesTrades.contains(k) else { continue }
            let montant = Format.argent(t.pnl, e.devise, signe: true, decimales: 2)
            envoyer(titre: "\(t.pnl >= 0 ? "✅" : "❌") \(montant) · \(t.nom ?? "Or")",
                    texte: "\(t.sens) \(Format.prix(t.entree)) → \(Format.prix(t.sortie)) · \(t.raison)",
                    id: "trade-\(k)")
        }
        d.set(Array((vuesPos + pos).suffix(500)), forKey: clePos)
        d.set(Array((vuesTrades + trades).suffix(2000)), forKey: cleTrades)
    }

    private static func envoyer(titre: String, texte: String, id: String) {
        let c = UNMutableNotificationContent()
        c.title = titre; c.body = texte; c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }

    // MARK: rafraîchissement en arrière-plan (iOS choisit le moment, environ toutes les 15 min ou plus)

    static func enregistrer() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: tache, using: nil) { t in
            guard let t = t as? BGAppRefreshTask else { return }
            planifier()
            let travail = Task {
                if let e = await chargerEtat() { verifier(e) }
                t.setTaskCompleted(success: true)
            }
            t.expirationHandler = { travail.cancel() }
        }
    }

    static func planifier() {
        let r = BGAppRefreshTaskRequest(identifier: tache)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(r)
    }

    static func chargerEtat() async -> Etat? {
        guard let url = URL(string: Config.base + "/api/etat?t=\(Int(Date().timeIntervalSince1970))") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        let auth = Data("\(Config.utilisateur):\(Config.motDePasse)".utf8).base64EncodedString()
        req.setValue("Basic " + auth, forHTTPHeaderField: "Authorization")
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return nil }
        return try? JSONDecoder().decode(Etat.self, from: data)
    }
}
