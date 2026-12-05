import SwiftUI

// MARK: - Tableau de bord ADMIN (Billy seulement, 15/11/2026)

struct AdminCompte: Decodable, Identifiable {
    let id: String
    let nom: String
    let joignable: Bool
    let connecte: Bool?
    let reel: Bool?
    let login: String?
    let serveur: String?
    let equity: Double?
    let depart: Double?
    let devise: String?
    let jour: Double?
    let positions: Int?
    let trades: Int?
    let actif: Bool?
    let refus_reel: Bool?
    let connexion_ko: Bool?
    let dernier_trade: Double?
    // 16/11 : détail pour l'admin
    let detail_positions: [AdminPosition]?
    let derniers_trades: [AdminTradeCourt]?
    let reglages: AdminReglages?
    let stats: AdminStats?
    let marge_libre: Double?
    let drawdown: Double?
    // 16/11 : ce que trade ce robot
    let marches_actifs: [AdminMarche]?
    let marches_noms: [String: String]?
}

struct AdminMarche: Decodable, Hashable { let symbole: String; let nom: String; let echeance: String? }

struct AdminAbonnement: Decodable { let statut: String?; let fin: Double?; let resilie: Bool? }

struct AdminUtilisateur: Decodable, Identifiable {
    let ident: String
    let nom: String?
    let cree: Double?
    let statut: String
    let gratuit: Bool
    let bloque: Bool
    let reel: Bool
    let abonnement: AdminAbonnement?
    let comptes: [AdminCompte]
    let apps: [String]?
    let billy: Bool
    var id: String { ident }
    var affiche: String { (nom ?? "").isEmpty ? ident : "\(nom!) (\(ident))" }
}

struct AdminServeur: Decodable {
    let ram_pct: Int; let ram_go: Double; let disque_pct: Int; let disque_libre_go: Double
    let charge: Double; let uptime_j: Double; let services: [String: Bool]; let stripe: Bool; let prix: Double; let robots_max: Int
}

struct AdminTotaux: Decodable {
    let utilisateurs: Int; let abonnes: Int; let revenu_mois: Double; let robots: Int; let robots_connectes: Int
    let positions: Int; let comptes_reels: Int; let jour_eur: Double
}

struct AdminIphone: Decodable, Identifiable {
    let nom: String?; let produit: String?; let quand: Double?; let ok: Bool?; let udid: String
    var id: String { udid }
}

struct AdminTableau: Decodable {
    let serveur: AdminServeur
    let utilisateurs: [AdminUtilisateur]
    let iphones: [AdminIphone]
    let totaux: AdminTotaux
}

@MainActor
final class Admin: ObservableObject {
    @Published var tableau: AdminTableau?
    @Published var erreur: String?
    @Published var message: String?

    private func requete(_ chemin: String, corps: [String: Any]? = nil) -> URLRequest {
        var r = URLRequest(url: URL(string: Config.base + chemin)!)
        r.timeoutInterval = 30
        r.cachePolicy = .reloadIgnoringLocalCacheData
        r.setValue("Basic " + Data("\(Config.utilisateur):\(Config.motDePasse)".utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        if let corps {
            r.httpMethod = "POST"
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try? JSONSerialization.data(withJSONObject: corps)
        }
        return r
    }

    func charger() async {
        do {
            let (d, _) = try await URLSession.shared.data(for: requete("/admin/tableau"))
            tableau = try JSONDecoder().decode(AdminTableau.self, from: d)
            erreur = nil
        } catch { erreur = "Tableau admin indisponible." }
    }

    func action(_ ident: String, _ quoi: String, oui: Bool? = nil, extra: [String: Any] = [:]) async {
        var c: [String: Any] = ["ident": ident, "action": quoi]
        if let oui { c["oui"] = oui }
        c.merge(extra) { $1 }
        if let (d, _) = try? await URLSession.shared.data(for: requete("/admin/action", corps: c)),
           let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            message = j["message"] as? String
        } else { message = "Pas de réponse du serveur." }
        await charger()
    }

    func journal(_ compte: String) async -> [String] {
        guard let (d, _) = try? await URLSession.shared.data(for: requete("/admin/journal?compte=\(compte)")),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return ["Journal indisponible."] }
        return j["lignes"] as? [String] ?? []
    }
}

enum FormatAdmin {
    static func argent(_ v: Double?, _ dev: String? = "EUR", signe: Bool = false) -> String {
        guard let v else { return "—" }
        let f = NumberFormatter(); f.numberStyle = .decimal; f.maximumFractionDigits = abs(v) < 1000 ? 2 : 0; f.minimumFractionDigits = 0
        f.locale = Locale(identifier: "fr_FR")
        return (signe && v > 0 ? "+" : "") + (f.string(from: NSNumber(value: v)) ?? "\(v)") + (dev == "USD" ? " $" : " €")
    }
    static func date(_ t: Double?) -> String {
        guard let t, t > 0 else { return "—" }
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = "dd/MM à HH:mm"
        return f.string(from: Date(timeIntervalSince1970: t))
    }
    static func statut(_ u: AdminUtilisateur) -> (String, Color) {
        switch u.statut {
        case "gratuit": return ("GRATUIT", Theme.or)
        case "abonne": return (u.abonnement?.resilie == true ? "ABONNÉ · RÉSILIÉ" : "ABONNÉ", Theme.vert)
        case "bloque": return ("BLOQUÉ", Theme.rouge)
        case "expire": return ("EXPIRÉ", Theme.orange)
        default: return ("PAS PAYÉ", Theme.tresDoux)
        }
    }
}

struct AdminView: View {
    @StateObject private var admin = Admin()
    @State private var choisi: AdminUtilisateur?

    var body: some View {
        Page {
            EnTeteAdmin()
            if let m = admin.message {
                Label(m, systemImage: "info.circle.fill").font(.footnote.weight(.semibold)).foregroundStyle(Theme.or).carte(14)
                    .textSelection(.enabled).onTapGesture { admin.message = nil }
            }
            if let e = admin.erreur { Label(e, systemImage: "wifi.exclamationmark").font(.footnote.weight(.semibold)).foregroundStyle(Theme.rouge).carte(14) }
            if let t = admin.tableau {
                VeilleNuit().environmentObject(admin)
                totaux(t.totaux, t.serveur)
                groupe("Utilisateurs (\(t.utilisateurs.count))", "person.3.fill")
                ForEach(t.utilisateurs) { u in
                    Button { choisi = u } label: { carteUtilisateur(u) }.buttonStyle(.plain)
                }
                groupe("Serveur", "server.rack")
                serveur(t.serveur)
                groupe("iPhone enregistrés (\(t.iphones.count))", "iphone")
                VStack(alignment: .leading, spacing: 8) {
                    if t.iphones.isEmpty { Text("Aucun iPhone ajouté par la page d’inscription.").font(.footnote).foregroundStyle(Theme.doux) }
                    ForEach(t.iphones) { i in
                        HStack {
                            Image(systemName: i.ok == true ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").foregroundStyle(i.ok == true ? Theme.vert : Theme.orange)
                            Text("\(i.produit ?? "iPhone") · …\(i.udid)").font(.footnote).foregroundStyle(.white)
                            Spacer()
                            Text(FormatAdmin.date(i.quand)).font(.caption).foregroundStyle(Theme.doux)
                        }
                    }
                }.carte()
            } else if admin.erreur == nil {
                ProgressView().tint(Theme.or).frame(maxWidth: .infinity).padding(40)
            }
        }
        .refreshable { await admin.charger() }
        .task { while !Task.isCancelled { await admin.charger(); try? await Task.sleep(nanoseconds: 15_000_000_000) } }
        .sheet(item: $choisi) { u in FicheUtilisateur(ident: u.ident).environmentObject(admin) }
    }

    private func groupe(_ t: String, _ icone: String) -> some View {
        Label(t.uppercased(), systemImage: icone).font(.caption.weight(.heavy)).tracking(1.2).foregroundStyle(Theme.or)
            .padding(.horizontal, 4).padding(.top, 10)
    }

    private func totaux(_ t: AdminTotaux, _ s: AdminServeur) -> some View {
        let col = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: col, spacing: 10) {
            tuile("Utilisateurs", "\(t.utilisateurs)", "\(t.abonnes) abonné(s) payant(s)")
            tuile("Revenu / mois", FormatAdmin.argent(t.revenu_mois), s.stripe ? "Stripe branché" : "Stripe pas branché", couleur: s.stripe ? Theme.vert : Theme.orange)
            tuile("Robots", "\(t.robots_connectes)/\(t.robots)", "connectés · max \(s.robots_max)")
            tuile("Aujourd’hui", FormatAdmin.argent(t.jour_eur, signe: true), "tous les comptes €", couleur: t.jour_eur >= 0 ? Theme.vert : Theme.rouge)
            tuile("Positions", "\(t.positions)", "ouvertes en ce moment")
            tuile("Comptes réels", "\(t.comptes_reels)", "argent réel", couleur: t.comptes_reels > 0 ? Theme.rouge : .white)
        }
    }

    private func serveur(_ s: AdminServeur) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            jauge("Mémoire", s.ram_pct, "\(s.ram_pct) % de \(String(format: "%.1f", s.ram_go)) Go")
            jauge("Disque", s.disque_pct, "\(String(format: "%.1f", s.disque_libre_go)) Go libres")
            HStack { Text("Charge").foregroundStyle(Theme.doux); Spacer(); Text(String(format: "%.2f", s.charge)).foregroundStyle(.white) }.font(.subheadline)
            HStack { Text("Allumé depuis").foregroundStyle(Theme.doux); Spacer(); Text("\(String(format: "%.0f", s.uptime_j)) jours").foregroundStyle(.white) }.font(.subheadline)
            ForEach(s.services.sorted { $0.key < $1.key }, id: \.key) { k, ok in
                HStack {
                    Circle().fill(ok ? Theme.vert : Theme.rouge).frame(width: 8, height: 8)
                    Text(k).font(.subheadline).foregroundStyle(.white)
                    Spacer()
                    Text(ok ? "en marche" : "ARRÊTÉ").font(.caption.weight(.bold)).foregroundStyle(ok ? Theme.vert : Theme.rouge)
                }
            }
            HStack {
                Circle().fill(s.stripe ? Theme.vert : Theme.orange).frame(width: 8, height: 8)
                Text("Paiement Stripe").font(.subheadline).foregroundStyle(.white)
                Spacer()
                Text(s.stripe ? "branché · \(Int(s.prix)) €/mois" : "pas encore branché").font(.caption.weight(.bold)).foregroundStyle(s.stripe ? Theme.vert : Theme.orange)
            }
        }.carte()
    }

    private func jauge(_ titre: String, _ pct: Int, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(titre).foregroundStyle(Theme.doux); Spacer(); Text(detail).foregroundStyle(.white) }.font(.subheadline)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule().fill(pct > 90 ? Theme.rouge : pct > 75 ? Theme.orange : Theme.vert).frame(width: g.size.width * CGFloat(min(pct, 100)) / 100)
                }
            }.frame(height: 7)
        }
    }

    private func tuile(_ titre: String, _ valeur: String, _ sous: String, couleur: Color = .white) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titre).font(.caption.weight(.semibold)).foregroundStyle(Theme.doux)
            Text(valeur).font(.system(size: 24, weight: .heavy)).monospacedDigit().foregroundStyle(couleur).lineLimit(1).minimumScaleFactor(0.6)
            Text(sous).font(.caption2).foregroundStyle(Theme.tresDoux).lineLimit(1)
        }.carte(14)
    }

    private func carteUtilisateur(_ u: AdminUtilisateur) -> some View {
        let (badge, coul) = FormatAdmin.statut(u)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: u.billy ? "crown.fill" : "person.crop.circle.fill").font(.title2).foregroundStyle(u.billy ? Theme.or : .white)
                VStack(alignment: .leading, spacing: 2) {
                    Text(u.affiche).font(.headline).foregroundStyle(.white)
                    Text("inscrit le \(FormatAdmin.date(u.cree))").font(.caption2).foregroundStyle(Theme.tresDoux)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(badge).font(.system(size: 10, weight: .heavy)).padding(.horizontal, 7).padding(.vertical, 3)
                        .background(coul.opacity(0.25), in: Capsule()).foregroundStyle(coul)
                    if u.reel { Text("RÉEL OK").font(.system(size: 10, weight: .heavy)).padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Theme.rouge.opacity(0.25), in: Capsule()).foregroundStyle(Theme.rouge) }
                }
            }
            ForEach(u.comptes) { c in
                VStack(alignment: .leading, spacing: 4) {
                    ligneCompte(c)
                    if c.joignable, let m = c.marches_actifs {
                        Text((c.depart.map { FormatAdmin.argent($0, c.devise) + " · " } ?? "") + (m.isEmpty ? "aucun marché" : m.map(\.nom).joined(separator: " + ")))
                            .font(.caption2.weight(.semibold)).foregroundStyle(Theme.or).padding(.leading, 18)
                    }
                }
            }
        }.carte()
    }
}

/// Une ligne de compte (robot) : connecté, démo/réel, solde, gain du jour, positions.
func ligneCompte(_ c: AdminCompte) -> some View {
    HStack(spacing: 8) {
        Circle().fill(!c.joignable ? Theme.tresDoux : c.connecte == true ? Theme.vert : Theme.rouge).frame(width: 8, height: 8)
        VStack(alignment: .leading, spacing: 1) {
            Text("\(c.nom)\(c.reel == true ? " · RÉEL" : " · démo")").font(.subheadline.weight(.semibold)).foregroundStyle(c.reel == true ? Theme.rouge : .white)
            Text(!c.joignable ? "robot arrêté" : c.refus_reel == true ? "refusé : compte réel non autorisé" : c.connexion_ko == true ? "connexion MT5 impossible"
                 : "\(c.login ?? "") · \(c.positions ?? 0) position(s)\(c.actif == false ? " · EN PAUSE" : "")")
                .font(.caption2).foregroundStyle(c.connexion_ko == true || c.refus_reel == true ? Theme.rouge : Theme.doux)
        }
        Spacer()
        VStack(alignment: .trailing, spacing: 1) {
            Text(FormatAdmin.argent(c.equity, c.devise)).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(.white)
            Text(FormatAdmin.argent(c.jour, c.devise, signe: true) + " auj.").font(.caption2).monospacedDigit()
                .foregroundStyle((c.jour ?? 0) >= 0 ? Theme.vert : Theme.rouge)
        }
    }
    .padding(10).background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
}

/// Ce que trade le compte : départ (taille du compte) + marchés activés, et les positions restées sur un marché coupé.
func marchesCompte(_ c: AdminCompte) -> some View {
    let actifs = c.marches_actifs ?? []
    let syms = Set(actifs.map(\.symbole))
    let restes = Array(Set((c.detail_positions ?? []).compactMap(\.symbole).filter { !syms.contains($0) })).sorted()
    return VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 6) {
            if let d = c.depart, d > 0 {
                Text("Compte de \(FormatAdmin.argent(d, c.devise))").font(.caption2.weight(.bold)).foregroundStyle(Theme.doux)
            }
            Text(actifs.isEmpty ? "Aucun marché activé" : "Trade :").font(.caption2.weight(.bold)).foregroundStyle(actifs.isEmpty ? Theme.rouge : Theme.doux)
        }
        if !actifs.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(actifs, id: \.self) { m in
                        Text(m.nom + (m.echeance.map { " · \($0)" } ?? "")).font(.caption.weight(.semibold)).foregroundStyle(.black)
                            .padding(.horizontal, 9).padding(.vertical, 4).background(Theme.or, in: Capsule())
                    }
                }
            }
        }
        if !restes.isEmpty {
            Text("Encore ouvert sur un marché coupé : " + restes.map { c.marches_noms?[$0] ?? $0 }.joined(separator: ", "))
                .font(.caption2).foregroundStyle(Theme.doux)
        }
    }
}

struct EnTeteAdmin: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "crown.fill").font(.system(size: 20, weight: .black)).foregroundStyle(Color(red: 0.24, green: 0.15, blue: 0))
                .frame(width: 46, height: 46).background(Theme.degradeOr, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Admin").font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
                Text("Tous les utilisateurs et tous les robots").font(.caption).foregroundStyle(Theme.doux)
            }
        }
    }
}

// MARK: - Fiche d'un utilisateur : tout savoir + actions

struct FicheUtilisateur: View {
    @EnvironmentObject var admin: Admin
    @Environment(\.dismiss) private var fermer
    let ident: String
    @State private var confirmerSuppression = false
    @State private var journal: (String, [String])?
    @State private var nouveauNom = ""
    @State private var renommer = false

    private var u: AdminUtilisateur? { admin.tableau?.utilisateurs.first { $0.ident == ident } }

    var body: some View {
        ZStack {
            FondOr()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let u {
                        let (badge, coul) = FormatAdmin.statut(u)
                        HStack {
                            Text(u.affiche).font(.system(size: 26, weight: .bold)).foregroundStyle(.white)
                            Spacer()
                            Button("Fermer") { fermer() }.foregroundStyle(Theme.or)
                        }.padding(.top, 20)
                        if let m = admin.message {
                            Label(m, systemImage: "info.circle.fill").font(.footnote.weight(.semibold)).foregroundStyle(Theme.or).carte(12).textSelection(.enabled)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            HStack { Text("Statut").foregroundStyle(Theme.doux); Spacer(); Text(badge).bold().foregroundStyle(coul) }
                            HStack { Text("Inscrit le").foregroundStyle(Theme.doux); Spacer(); Text(FormatAdmin.date(u.cree)).foregroundStyle(.white) }
                            if let a = u.abonnement, a.statut != nil {
                                HStack { Text("Stripe").foregroundStyle(Theme.doux); Spacer(); Text(a.statut ?? "").foregroundStyle(.white) }
                                HStack { Text("Payé jusqu’au").foregroundStyle(Theme.doux); Spacer(); Text(FormatAdmin.date(a.fin)).foregroundStyle(.white) }
                            }
                            HStack { Text("Apps BillyBuild").foregroundStyle(Theme.doux); Spacer(); Text((u.apps ?? []).joined(separator: ", ").ifEmpty("aucune")).foregroundStyle(.white).lineLimit(1) }
                        }.font(.subheadline).carte()

                        Text("COMPTES ET ROBOTS").font(.caption.weight(.heavy)).tracking(1.2).foregroundStyle(Theme.or)
                        ForEach(u.comptes) { c in
                            VStack(alignment: .leading, spacing: 8) {
                                ligneCompte(c)
                                if c.joignable { marchesCompte(c) }
                                HStack(spacing: 8) {
                                    Button { Task { journal = (c.nom, await admin.journal(c.id)) } } label: { Label("Journal", systemImage: "doc.text") }
                                        .buttonStyle(BoutonVerre())
                                    if c.joignable {
                                        Button { Task { await admin.action(u.ident, "robot", oui: c.actif == false, extra: ["compte": c.id]) } } label: {
                                            Label(c.actif == false ? "Relancer" : "Pause", systemImage: c.actif == false ? "play.fill" : "pause.fill")
                                        }.buttonStyle(BoutonVerre(teinte: c.actif == false ? Theme.vert : nil))
                                    }
                                }
                                if let d = c.depart, let e = c.equity, d > 0 {
                                    Text("Depuis le début : \(FormatAdmin.argent(e - d, c.devise, signe: true)) (\(String(format: "%+.1f", (e - d) / d * 100)) %) · \(c.trades ?? 0) trades · dernier \(FormatAdmin.date(c.dernier_trade))")
                                        .font(.caption).foregroundStyle(Theme.doux)
                                }
                                if c.joignable { DetailCompteAdmin(ident: u.ident, c: c) }
                            }.carte(12)
                        }

                        if !u.billy {
                            Text("ACTIONS").font(.caption.weight(.heavy)).tracking(1.2).foregroundStyle(Theme.or)
                            VStack(alignment: .leading, spacing: 12) {
                                Toggle(isOn: Binding(get: { u.gratuit }, set: { v in Task { await admin.action(u.ident, "gratuit", oui: v) } })) {
                                    VStack(alignment: .leading) { Text("Gratuit").foregroundStyle(.white); Text("Pas besoin d’abonnement").font(.caption).foregroundStyle(Theme.doux) }
                                }.tint(Theme.vert)
                                Toggle(isOn: Binding(get: { u.reel }, set: { v in Task { await admin.action(u.ident, "reel", oui: v) } })) {
                                    VStack(alignment: .leading) { Text("Comptes réels autorisés").foregroundStyle(.white); Text("Argent réel, avec ses plafonds").font(.caption).foregroundStyle(Theme.doux) }
                                }.tint(Theme.rouge)
                                Toggle(isOn: Binding(get: { u.bloque }, set: { v in Task { await admin.action(u.ident, "bloquer", oui: v) } })) {
                                    VStack(alignment: .leading) { Text("Bloquer").foregroundStyle(.white); Text("App verrouillée + robots arrêtés").font(.caption).foregroundStyle(Theme.doux) }
                                }.tint(Theme.rouge)
                                Button { Task { await admin.action(u.ident, "mdp") } } label: { Label("Nouveau mot de passe", systemImage: "key.fill") }
                                    .buttonStyle(BoutonVerre())
                                Button { nouveauNom = u.nom ?? ""; renommer = true } label: { Label("Changer le nom affiché", systemImage: "pencil") }
                                    .buttonStyle(BoutonVerre())
                                Button(role: .destructive) { confirmerSuppression = true } label: { Label("Supprimer cet utilisateur", systemImage: "trash.fill") }
                                    .buttonStyle(BoutonVerre(teinte: Theme.rouge))
                            }.carte()
                        }
                    } else {
                        Text("Utilisateur supprimé.").foregroundStyle(Theme.doux).padding(.top, 40)
                        Button("Fermer") { fermer() }.buttonStyle(BoutonVerre())
                    }
                }.padding(16)
            }
        }
        .preferredColorScheme(.dark)
        .confirmationDialog("Supprimer \(ident) ? Ses robots s’arrêtent et son compte est effacé (son abonnement Stripe n’est PAS résilié automatiquement).",
                            isPresented: $confirmerSuppression, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) { Task { await admin.action(ident, "supprimer"); fermer() } }
        }
        .alert("Nom affiché", isPresented: $renommer) {
            TextField("Nom", text: $nouveauNom)
            Button("OK") { Task { await admin.action(ident, "nom", extra: ["nom": nouveauNom]) } }
            Button("Annuler", role: .cancel) {}
        }
        .sheet(isPresented: Binding(get: { journal != nil }, set: { if !$0 { journal = nil } })) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array((journal?.1 ?? []).enumerated()), id: \.offset) { _, l in
                            Text(l).font(.system(size: 11, design: .monospaced)).foregroundStyle(l.contains("ORDRE") ? Theme.or : .white.opacity(0.85))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }.padding(12).textSelection(.enabled)
                }
                .background(Color.black)
                .navigationTitle("Journal · \(journal?.0 ?? "")").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fermer") { journal = nil } } }
            }
        }
        .onAppear { admin.message = nil }
    }
}

extension String {
    func ifEmpty(_ remplacement: String) -> String { isEmpty ? remplacement : self }
}
