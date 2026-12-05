import SwiftUI

// MARK: - Admin : détail des comptes des utilisateurs + actions à distance (16/11/2026)
// « Je veux voir leurs positions et pouvoir encaisser la moitié pour eux quand ils dorment. » — Billy

struct AdminPosition: Decodable, Identifiable {
    let ticket: Int
    let symbole: String?
    let nom: String?
    let sens: Int?
    let taille: Double?
    let entree: Double?
    let prix: Double?
    let sl: Double?
    let tp: Double?
    let profit: Double?
    let ouvert: Double?
    let echeance: String?
    let tactique: String?
    let manuel: Bool?
    let au_stop: Double?
    let a_objectif: Double?
    let protege: Bool?
    var id: Int { ticket }
    var achat: Bool { sens == 1 }
}

struct AdminTradeCourt: Decodable, Identifiable {
    let t: Double?
    let symbole: String?
    let nom: String?
    let sens: String?
    let pnl: Double?
    let raison: String?
    let lot: Double?
    var id: String { "\(t ?? 0)-\(symbole ?? "")-\(pnl ?? 0)" }
}

struct AdminReglages: Decodable {
    let actif: Bool?
    let securiser: Bool?
    let securiser_euros: Double?
    let risque_pct: Double?
    let perte_max_jour_pct: Double?
    let pause_annonces: Bool?
    let echeance: String?
    let mode: String?
}

struct AdminStats: Decodable {
    let nb: Int?; let taux: Double?; let total: Double?; let aujourdhui: Double?; let semaine: Double?; let facteur_profit: Double?
}

/// Une position avec son propriétaire (pour la vue « nuit » qui mélange tous les comptes).
struct PositionDe: Identifiable {
    let ident: String
    let qui: String
    let compte: AdminCompte
    let p: AdminPosition
    var id: String { "\(compte.id)-\(p.ticket)" }
}

extension Admin {
    func commande(_ ident: String, _ compte: String, _ quoi: String, ticket: Int? = nil) async {
        var c: [String: Any] = ["ident": ident, "compte": compte, "commande": quoi]
        if let ticket { c["ticket"] = ticket }
        await envoyer("/admin/commande", c)
    }
    func reglage(_ ident: String, _ compte: String, _ valeurs: [String: Any]) async {
        await envoyer("/admin/reglage", ["ident": ident, "compte": compte, "valeurs": valeurs])
    }
    func securiserTous() async { await envoyer("/admin/securiser-tous", [:]) }

    private func envoyer(_ chemin: String, _ corps: [String: Any]) async {
        var r = URLRequest(url: URL(string: Config.base + chemin)!)
        r.timeoutInterval = 60
        r.httpMethod = "POST"
        r.setValue("Basic " + Data("\(Config.utilisateur):\(Config.motDePasse)".utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: corps)
        if let (d, _) = try? await URLSession.shared.data(for: r),
           let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            message = j["message"] as? String
        } else { message = "Pas de réponse du serveur." }
        await charger()
    }

    /// Toutes les positions de tout le monde, celles à risque d'abord.
    var toutesPositions: [PositionDe] {
        (tableau?.utilisateurs ?? []).flatMap { u in
            u.comptes.flatMap { c in (c.detail_positions ?? []).map { PositionDe(ident: u.ident, qui: u.affiche, compte: c, p: $0) } }
        }
        .sorted { a, b in
            if (a.p.protege == true) != (b.p.protege == true) { return a.p.protege != true }
            return (a.p.profit ?? 0) > (b.p.profit ?? 0)
        }
    }
}

enum FormatPos {
    static func prix(_ v: Double?) -> String {
        guard let v else { return "—" }
        return v >= 1000 ? String(format: "%.2f", v) : v >= 10 ? String(format: "%.3f", v) : String(format: "%.5f", v)
    }
    static func duree(_ t: Double?) -> String {
        guard let t, t > 0 else { return "" }
        let s = Date().timeIntervalSince1970 - t
        if s < 3600 { return "depuis \(Int(s / 60)) min" }
        if s < 86400 { return "depuis \(Int(s / 3600)) h \(Int(s.truncatingRemainder(dividingBy: 3600) / 60))" }
        return "depuis \(Int(s / 86400)) j"
    }
}

// MARK: Vue « nuit » : en haut de l'admin

struct VeilleNuit: View {
    @EnvironmentObject var admin: Admin
    @State private var confirmer = false
    @State private var enCours = false

    var body: some View {
        let toutes = admin.toutesPositions
        let aRisque = toutes.filter { $0.p.protege != true }
        let enGainARisque = aRisque.filter { ($0.p.profit ?? 0) > 0 }
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: aRisque.isEmpty ? "shield.lefthalf.filled.badge.checkmark" : "moon.stars.fill")
                    .font(.title2).foregroundStyle(aRisque.isEmpty ? Theme.vert : Theme.or)
                VStack(alignment: .leading, spacing: 2) {
                    Text(aRisque.isEmpty ? "Tout est protégé" : "\(aRisque.count) position(s) pas encore protégée(s)")
                        .font(.headline).foregroundStyle(.white)
                    Text("\(toutes.count) position(s) ouvertes chez tout le monde · règle auto : moitié + stop à l’entrée dès +100 €")
                        .font(.caption).foregroundStyle(Theme.doux)
                }
            }
            Button { confirmer = true } label: {
                Label(enCours ? "Sécurisation…" : "Sécuriser tout le monde maintenant", systemImage: "shield.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(BoutonVerre(teinte: Theme.vert))
            .disabled(enCours || enGainARisque.isEmpty)
            ForEach(aRisque.prefix(8)) { x in
                CartePositionAdmin(ident: x.ident, compte: x.compte, p: x.p, proprietaire: x.qui)
            }
        }
        .carte()
        .confirmationDialog("Sécuriser tous les comptes ? Chaque position en gain : la moitié est encaissée, puis le stop remonte à l’entrée.",
                            isPresented: $confirmer, titleVisibility: .visible) {
            Button("Oui, sécuriser \(enGainARisque.count) position(s)") {
                Task { enCours = true; await admin.securiserTous(); enCours = false }
            }
        }
    }
}

// MARK: Une position, avec ses boutons

struct CartePositionAdmin: View {
    @EnvironmentObject var admin: Admin
    let ident: String
    let compte: AdminCompte
    let p: AdminPosition
    var proprietaire: String? = nil
    @State private var confirmerFermer = false
    @State private var occupe = false

    var body: some View {
        let gain = p.profit ?? 0
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(p.achat ? "ACHAT" : "VENTE").font(.system(size: 10, weight: .heavy)).padding(.horizontal, 6).padding(.vertical, 2)
                    .background((p.achat ? Theme.vert : Theme.rouge).opacity(0.25), in: Capsule()).foregroundStyle(p.achat ? Theme.vert : Theme.rouge)
                Text("\(p.nom ?? p.symbole ?? "") · \(String(format: "%.2f", p.taille ?? 0)) lot").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                Spacer()
                Text(FormatAdmin.argent(gain, compte.devise, signe: true)).font(.headline.weight(.heavy)).monospacedDigit()
                    .foregroundStyle(gain >= 0 ? Theme.vert : Theme.rouge)
            }
            if let proprietaire {
                Text("\(proprietaire) · \(compte.nom)").font(.caption.weight(.semibold)).foregroundStyle(Theme.or)
            }
            Text("Entrée \(FormatPos.prix(p.entree)) → \(FormatPos.prix(p.prix)) · stop \(FormatPos.prix(p.sl)) · objectif \(FormatPos.prix(p.tp))")
                .font(.caption).monospacedDigit().foregroundStyle(Theme.doux)
            HStack(spacing: 6) {
                if p.protege == true {
                    Label("Protégée", systemImage: "checkmark.shield.fill").font(.caption2.weight(.bold)).foregroundStyle(Theme.vert)
                } else {
                    Label("Pas protégée", systemImage: "exclamationmark.shield.fill").font(.caption2.weight(.bold)).foregroundStyle(Theme.orange)
                }
                if let s = p.au_stop { Text("au stop \(FormatAdmin.argent(s, compte.devise, signe: true))").font(.caption2).foregroundStyle(Theme.tresDoux) }
                if let o = p.a_objectif { Text("· objectif \(FormatAdmin.argent(o, compte.devise, signe: true))").font(.caption2).foregroundStyle(Theme.tresDoux) }
                Spacer()
                Text([p.echeance, p.tactique, FormatPos.duree(p.ouvert)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption2).foregroundStyle(Theme.tresDoux).lineLimit(1)
            }
            HStack(spacing: 8) {
                bouton("½", "Encaisser ½", "scissors", Theme.or) { await admin.commande(ident, compte.id, "moitie", ticket: p.ticket) }
                if p.protege != true && gain > 0 {
                    bouton("Stop", "Stop à l’entrée", "arrow.up.to.line", Theme.vert) { await admin.commande(ident, compte.id, "stop_entree", ticket: p.ticket) }
                }
                Button { confirmerFermer = true } label: { Label("Fermer", systemImage: "xmark.circle.fill").font(.caption.weight(.bold)) }
                    .buttonStyle(BoutonVerre(teinte: Theme.rouge)).disabled(occupe)
            }
        }
        .padding(12)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(p.protege == true ? Theme.vert.opacity(0.35) : Theme.orange.opacity(0.35), lineWidth: 1))
        .confirmationDialog("Fermer cette position en entier (\(FormatAdmin.argent(gain, compte.devise, signe: true))) ?", isPresented: $confirmerFermer, titleVisibility: .visible) {
            Button("Fermer la position", role: .destructive) { Task { occupe = true; await admin.commande(ident, compte.id, "fermer", ticket: p.ticket); occupe = false } }
        }
    }

    private func bouton(_ court: String, _ texte: String, _ icone: String, _ teinte: Color, _ action: @escaping () async -> Void) -> some View {
        Button { Task { occupe = true; await action(); occupe = false } } label: {
            Label(texte, systemImage: icone).font(.caption.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .buttonStyle(BoutonVerre(teinte: teinte)).disabled(occupe)
        .accessibilityLabel(texte)
    }
}

// MARK: Le détail complet d'un compte dans la fiche utilisateur

struct DetailCompteAdmin: View {
    @EnvironmentObject var admin: Admin
    let ident: String
    let c: AdminCompte
    @State private var confirmer: String?
    @State private var seuil: Double = 100

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let s = c.stats, (s.nb ?? 0) > 0 {
                HStack(spacing: 8) {
                    mini("Aujourd’hui", FormatAdmin.argent(s.aujourdhui, c.devise, signe: true), (s.aujourdhui ?? 0) >= 0 ? Theme.vert : Theme.rouge)
                    mini("Semaine", FormatAdmin.argent(s.semaine, c.devise, signe: true), (s.semaine ?? 0) >= 0 ? Theme.vert : Theme.rouge)
                    mini("Réussite", s.taux.map { String(format: "%.0f %%", $0) } ?? "—", .white)
                }
            }
            HStack(spacing: 8) {
                if let ml = c.marge_libre { mini("Marge libre", FormatAdmin.argent(ml, c.devise), .white) }
                if let dd = c.drawdown { mini("Recul max", String(format: "%.1f %%", dd), dd > 5 ? Theme.rouge : .white) }
                mini("Positions", "\((c.detail_positions ?? []).count)", .white)
            }

            if let pos = c.detail_positions, !pos.isEmpty {
                Text("POSITIONS OUVERTES").font(.caption2.weight(.heavy)).tracking(1).foregroundStyle(Theme.or)
                ForEach(pos) { p in CartePositionAdmin(ident: ident, compte: c, p: p) }
                HStack(spacing: 8) {
                    Button { Task { await admin.commande(ident, c.id, "securiser_maintenant") } } label: {
                        Label("Sécuriser ce compte", systemImage: "shield.fill").font(.caption.weight(.bold))
                    }.buttonStyle(BoutonVerre(teinte: Theme.vert))
                    Button { confirmer = "fermer_tout" } label: { Label("Tout fermer", systemImage: "xmark.octagon.fill").font(.caption.weight(.bold)) }
                        .buttonStyle(BoutonVerre(teinte: Theme.rouge))
                }
            }

            if let r = c.reglages {
                Text("RÉGLAGES DE SON ROBOT").font(.caption2.weight(.heavy)).tracking(1).foregroundStyle(Theme.or).padding(.top, 4)
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: Binding(get: { r.securiser ?? true }, set: { v in Task { await admin.reglage(ident, c.id, ["securiser": v]) } })) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Sécuriser automatiquement").foregroundStyle(.white)
                            Text("Moitié + stop à l’entrée (à +1,5 ATR ou au seuil en €)").font(.caption).foregroundStyle(Theme.doux)
                        }
                    }.tint(Theme.vert)
                    Stepper(value: $seuil, in: 0...2000, step: 25) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(seuil == 0 ? "Seuil en € : coupé" : "Seuil : dès +\(Int(seuil)) €").foregroundStyle(.white)
                            Text("La règle des \(Int(r.securiser_euros ?? 100)) € en ce moment").font(.caption).foregroundStyle(Theme.doux)
                        }
                    } onEditingChanged: { fini in
                        if !fini { return }
                        Task { await admin.reglage(ident, c.id, ["securiser_euros": seuil]) }
                    }
                    Picker("Risque par trade", selection: Binding(get: { r.risque_pct ?? 1 }, set: { v in Task { await admin.reglage(ident, c.id, ["risque_pct": v]) } })) {
                        Text("0,5 %").tag(0.5); Text("1 %").tag(1.0); Text("2 %").tag(2.0)
                    }.pickerStyle(.segmented)
                    Picker("Perte max du jour", selection: Binding(get: { r.perte_max_jour_pct ?? 3 }, set: { v in Task { await admin.reglage(ident, c.id, ["perte_max_jour_pct": v]) } })) {
                        Text("2 %/jour").tag(2.0); Text("3 %/jour").tag(3.0); Text("5 %/jour").tag(5.0)
                    }.pickerStyle(.segmented)
                    Toggle(isOn: Binding(get: { r.pause_annonces ?? true }, set: { v in Task { await admin.reglage(ident, c.id, ["pause_annonces": v]) } })) {
                        Text("Pause pendant les annonces").foregroundStyle(.white)
                    }.tint(Theme.vert)
                    Button { confirmer = "tout_couper" } label: { Label("Tout fermer et couper le robot", systemImage: "power").font(.caption.weight(.bold)) }
                        .buttonStyle(BoutonVerre(teinte: Theme.rouge))
                }
                .font(.subheadline)
                .onAppear { seuil = r.securiser_euros ?? 100 }
            }

            if let tr = c.derniers_trades, !tr.isEmpty {
                Text("DERNIERS TRADES").font(.caption2.weight(.heavy)).tracking(1).foregroundStyle(Theme.or).padding(.top, 4)
                ForEach(tr.prefix(8)) { t in
                    HStack {
                        Text(FormatAdmin.date(t.t)).font(.caption2).foregroundStyle(Theme.tresDoux).frame(width: 78, alignment: .leading)
                        Text("\(t.nom ?? t.symbole ?? "") · \(t.raison ?? "")").font(.caption).foregroundStyle(Theme.doux).lineLimit(1)
                        Spacer()
                        Text(FormatAdmin.argent(t.pnl, c.devise, signe: true)).font(.caption.weight(.bold)).monospacedDigit()
                            .foregroundStyle((t.pnl ?? 0) >= 0 ? Theme.vert : Theme.rouge)
                    }
                }
            }
        }
        .confirmationDialog(confirmer == "tout_couper" ? "Tout fermer ET couper son robot ?" : "Fermer toutes ses positions ?",
                            isPresented: Binding(get: { confirmer != nil }, set: { if !$0 { confirmer = nil } }), titleVisibility: .visible) {
            Button(confirmer == "tout_couper" ? "Tout fermer et couper" : "Tout fermer", role: .destructive) {
                let q = confirmer ?? ""; Task { await admin.commande(ident, c.id, q) }
            }
        }
    }

    private func mini(_ titre: String, _ valeur: String, _ couleur: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titre).font(.caption2).foregroundStyle(Theme.tresDoux)
            Text(valeur).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(couleur).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8).background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
