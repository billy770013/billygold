import SwiftUI

struct ReglagesView: View {
    /// 15/11 : ouvert depuis une bulle de l'onglet « Plus » -> seulement cette rubrique (nil = tout).
    var rubrique: String? = nil
    private func voir(_ r: String) -> Bool { rubrique == nil || rubrique == r }
    @EnvironmentObject var moteur: Moteur
    @EnvironmentObject var session: Session
    @State private var urgence: String?
    @State private var deconnexion = false
    @State private var ajout = false
    @State private var aRetirer: CompteBG?
    @State private var erreurCompte: String?

    private func modifier(_ f: (inout Reglages) -> Void) {
        var r = moteur.reglages
        f(&r)
        Task { await moteur.enregistrer(r) }
    }

    var body: some View {
        Page {
            EnTete(titre: rubrique ?? "Réglages")
            if let c = moteur.confirmation, Date().timeIntervalSince(c) < 20 {
                Label("Enregistré · le robot applique dans quelques secondes", systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.vert).carte(14)
                    .transition(.opacity)
            } else if moteur.envoi {
                Label("Enregistrement…", systemImage: "arrow.triangle.2.circlepath")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.doux).carte(14)
            }
            if voir("Robot") {
                if rubrique == nil { groupe("Robot", "cpu") }
                robot
                if !moteur.estBTC {
                    modeTactique
                    echeance
                    marches
                } else {
                    Text("Équipe Bitcoin : Bollinger (4 h), ADX (4 h) et Élan (1 jour), choisies par le labo. Le BTC se trade 24 h/24, 7 j/7. Compte démo BlackBull séparé de l'or.")
                        .font(.footnote).foregroundStyle(Theme.doux).carte(14)
                }
            }
            if voir("Risque") {
                if rubrique == nil { groupe("Risque", "shield.lefthalf.filled") }
                // 17/11 : les pertes max du compte RÉEL sont aussi ici (Billy ne les trouvait pas dans Mon compte)
                if let m = moteur.etat?.mt5, m.reel == true {
                    PlafondsReel(limites: m.limites, capital: moteur.etat?.equity ?? 0)
                }
                risque
            }
            if voir("Filtres") {
                if rubrique == nil { groupe("Filtres", "line.3.horizontal.decrease.circle") }
                annonces
                horaires
            }
            if voir("Notifications") {
                if rubrique == nil { groupe("Notifications", "bell.badge") }
                alertes
            }
            if voir("Urgence") {
                if rubrique == nil { groupe("Urgence", "exclamationmark.octagon") }
                urgenceCarte
            }
            if voir("Mon compte") {
                if rubrique == nil { groupe("Mon compte", "person.crop.circle") }
                compteCarte
            }
            Text("Tous les chiffres viennent de tests sur l'historique du courtier (période récente non vue pendant le réglage). Le passé ne garantit pas l'avenir. Compte démo : aucun argent réel.")
                .font(.caption2).foregroundStyle(Theme.tresDoux).padding(.horizontal, 4)
        }
        .confirmationDialog(urgence == "tout_couper" ? "Tout fermer ET mettre le robot en pause ?" : "Fermer toutes les positions du robot ?",
                            isPresented: Binding(get: { urgence != nil }, set: { if !$0 { urgence = nil } }), titleVisibility: .visible) {
            Button(urgence == "tout_couper" ? "Tout couper" : "Tout fermer", role: .destructive) {
                if let u = urgence { Task { await moteur.commande(u) } }
            }
        }
    }

    private var compteCarte: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Connecté : ").foregroundStyle(Theme.doux) + Text(session.identifiant).bold().foregroundStyle(.white)
                Spacer()
            }.font(.subheadline)
            if let m = moteur.etat?.mt5 {
                let ko = m.refus_reel == true || m.connexion_ko == true
                Label(m.refus_reel == true ? "Ce compte MT5 n’est pas un compte démo : le robot refuse."
                      : m.connexion_ko == true ? "Connexion MT5 impossible : numéro, mot de passe ou serveur faux."
                      : m.connecte == true ? "Compte \(m.reel == true ? "RÉEL" : "démo") \(m.login ?? "") branché (\(m.serveur ?? ""))" : "Le robot se connecte au compte \(m.login ?? "")…",
                      systemImage: ko ? "exclamationmark.triangle.fill" : m.connecte == true ? "checkmark.circle.fill" : "hourglass")
                    .font(.footnote.weight(.semibold)).foregroundStyle(ko ? Theme.rouge : m.connecte == true ? Theme.vert : Theme.doux)
            }
            if let a = session.abonnement, a.gratuit != true, a.statut != nil {
                HStack {
                    Label(a.resilie == true ? "Abonnement résilié, actif jusqu’à la fin du mois payé" : "Abonnement actif · \(Int(a.prix ?? 20)) €/mois",
                          systemImage: "creditcard.fill").font(.footnote.weight(.semibold)).foregroundStyle(Theme.vert)
                    Spacer()
                }
                Button { Task { erreurCompte = await session.ouvrirPaiement(gerer: true) } } label: { Label("Gérer / résilier mon abonnement", systemImage: "creditcard") }
                    .buttonStyle(BoutonVerre())
            }
            Divider().overlay(Color.white.opacity(0.15))
            Text(session.reelAutorise ? "Mes comptes MT5" : "Mes comptes démo").font(.subheadline.weight(.bold)).foregroundStyle(.white)
            ForEach(session.comptes) { c in
                HStack {
                    Text("\(c.emoji)  \(c.nom)").foregroundStyle(.white)
                    if c.id == moteur.marche { Text("· affiché").font(.caption).foregroundStyle(Theme.or) }
                    Spacer()
                    if c.retirable == true {
                        Button { aRetirer = c } label: { Image(systemName: "trash").foregroundStyle(Theme.rouge) }.buttonStyle(.plain)
                    }
                }.font(.subheadline)
            }
            if let e = erreurCompte { Text(e).font(.footnote.weight(.semibold)).foregroundStyle(Theme.rouge) }
            Button { ajout = true } label: { Label(session.reelAutorise ? "Ajouter un compte (démo ou réel)" : "Ajouter un compte démo", systemImage: "plus.circle.fill") }
                .buttonStyle(BoutonVerre(teinte: Theme.orFonce))
            Text("Chaque compte démo a son propre robot (même stratégie). Choisis lequel afficher en haut de l’écran.")
                .font(.caption).foregroundStyle(Theme.tresDoux)
            Button(role: .destructive) { deconnexion = true } label: { Label("Se déconnecter", systemImage: "rectangle.portrait.and.arrow.right") }
                .buttonStyle(BoutonVerre())
        }
        .carte()
        .sheet(isPresented: $ajout) { AjoutCompte { id in if let id { moteur.changerMarche(id) } } .environmentObject(session) }
        .confirmationDialog("Retirer le compte « \(aRetirer?.nom ?? "") » ? Son robot s’arrête (les positions restent ouvertes chez MT5).",
                            isPresented: Binding(get: { aRetirer != nil }, set: { if !$0 { aRetirer = nil } }), titleVisibility: .visible) {
            Button("Retirer", role: .destructive) {
                if let c = aRetirer {
                    Task {
                        erreurCompte = await session.retirerCompte(c.id)
                        if moteur.marche == c.id { moteur.changerMarche(session.comptes.first?.id ?? "or") }
                    }
                }
            }
        }
        .confirmationDialog("Se déconnecter de BillyGold ?", isPresented: $deconnexion, titleVisibility: .visible) {
            Button("Se déconnecter", role: .destructive) { session.deconnecter() }
        }
    }

    private func groupe(_ t: String, _ icone: String) -> some View {
        Label(t.uppercased(), systemImage: icone).font(.caption.weight(.heavy)).tracking(1.2).foregroundStyle(Theme.or)
            .padding(.horizontal, 4).padding(.top, 10)
    }

    private var urgenceCarte: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Button { urgence = "fermer_tout" } label: { Label("Tout fermer", systemImage: "xmark.octagon.fill") }
                    .buttonStyle(BoutonVerre())
                Button { urgence = "tout_couper" } label: { Label("Tout couper", systemImage: "power") }
                    .buttonStyle(BoutonVerre(teinte: Theme.rouge))
            }
            Text("« Tout fermer » ferme toutes les positions. « Tout couper » ferme tout et met le robot en pause.").font(.caption).foregroundStyle(Theme.tresDoux)
        }
        .carte(18)
    }

    // MARK: sections

    private var robot: some View {
        Toggle(isOn: Binding(get: { moteur.reglages.actif }, set: { v in modifier { $0.actif = v } })) {
            titre("Robot actif", "En pause, il ne prend plus de nouvelle position. Les positions ouvertes gardent leur stop et leur objectif.")
        }
        .tint(Theme.vert).carte(18)
    }

    private var modeTactique: some View {
        let equipe = moteur.reglages.mode == "equipe"
        return VStack(alignment: .leading, spacing: 12) {
            titre("Façon de trader", "Équipe : 3 tactiques travaillent en même temps sur l'or et se partagent le risque. Simple : une seule tactique (l'ancienne).")
            HStack(spacing: 8) {
                Button { modifier { $0.mode = "equipe" } } label: { Puce(texte: "Équipe", choisi: equipe) }.buttonStyle(.plain)
                Button { modifier { $0.mode = "simple" } } label: { Puce(texte: "Simple", choisi: !equipe) }.buttonStyle(.plain)
            }
            if equipe {
                Text("L'équipe existe en 1 h et en 4 h. En 30 min, le robot repasse en simple.")
                    .font(.caption2).foregroundStyle(Theme.tresDoux)
            }
        }
        .carte(18)
    }

    private var echeance: some View {
        let stats = moteur.etat?.marches?["XAUUSD"]?.verification
        return VStack(alignment: .leading, spacing: 12) {
            titre("Taille des bougies", "Le robot analyse le marché à chaque fin de bougie. Chaque marché utilise ses réglages testés pour cette taille.")
            HStack(spacing: 8) {
                ForEach([("M30", "30 min"), ("H1", "1 h"), ("H4", "4 h")], id: \.0) { k, t in
                    Button { modifier { $0.echeance = k } } label: { Puce(texte: t, choisi: moteur.reglages.echeance == k) }.buttonStyle(.plain)
                }
            }
            if let s = stats {
                Text("Or en \(Format.echeanceCourte(moteur.reglages.echeance)) : \(Format.pct(s.rend, decimales: 0, signe: true)) · perte max \(Format.pct(s.dd)) · \(s.n) trades")
                    .font(.caption).foregroundStyle(Theme.doux)
            }
            Text(moteur.reglages.mode == "equipe" ? "Équipe en 4 h : la plus régulière en test." : "4 h est le plus solide en test.").font(.caption2.weight(.semibold)).foregroundStyle(Theme.or)
        }
        .carte(18)
    }

    private var risque: some View {
        VStack(alignment: .leading, spacing: 14) {
            titre("Risque par trade", "Part du compte perdue si le stop-loss est touché.")
            HStack(spacing: 8) {
                ForEach([0.5, 1.0, 2.0], id: \.self) { v in
                    Button { modifier { $0.risque_pct = v } } label: { Puce(texte: Format.pct(v, decimales: v == 0.5 ? 1 : 0), choisi: moteur.reglages.risque_pct == v) }
                        .buttonStyle(.plain)
                }
            }
            Toggle(isOn: Binding(get: { moteur.reglages.securiser }, set: { v in modifier { $0.securiser = v } })) {
                titre("Sécuriser les gains", "Quand un trade a bien avancé (1,5 × la volatilité), le robot encaisse la moitié et remonte le stop au prix d'entrée : ce trade ne peut plus finir en perte. En test : un peu moins de gains, mais des baisses bien plus petites.")
            }
            .tint(Theme.vert)
            titre("Perte max par jour", "Au-delà, plus aucune nouvelle position jusqu'au lendemain.")
            HStack(spacing: 8) {
                ForEach([2.0, 3.0, 5.0], id: \.self) { v in
                    Button { modifier { $0.perte_max_jour_pct = v } } label: { Puce(texte: Format.pct(v, decimales: 0), choisi: moteur.reglages.perte_max_jour_pct == v) }
                        .buttonStyle(.plain)
                }
            }
        }
        .carte(18)
    }

    private var marches: some View {
        let m = moteur.etat?.marches ?? [:]
        return VStack(alignment: .leading, spacing: 12) {
            titre("Marchés", "Une position maximum par marché, 3 au total. Seuls les marchés qui ont passé les tests sont proposés.")
            ForEach(Format.ordreMarches.filter { m[$0] != nil }, id: \.self) { k in
                let info = m[k]!
                Toggle(isOn: Binding(get: { moteur.reglages.marches[k] ?? false },
                                     set: { v in modifier { $0.marches[k] = v } })) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(info.nom).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            if k == "XAUUSD" {
                                Text("CONSEILLÉ").font(.system(size: 9, weight: .heavy)).foregroundStyle(Color(red: 0.24, green: 0.15, blue: 0))
                                    .padding(.horizontal, 6).padding(.vertical, 2).background(Theme.degradeOr, in: Capsule())
                            }
                        }
                        if let s = info.verification {
                            Text("\(Format.echeanceCourte(info.echeance)) · \(Format.pct(s.rend, decimales: 0, signe: true)) · perte max \(Format.pct(s.dd))")
                                .font(.caption).monospacedDigit().foregroundStyle(Theme.doux)
                        }
                    }
                }
                .tint(Theme.vert)
                .padding(12).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .carte(18)
    }

    private var annonces: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { moteur.reglages.pause_annonces }, set: { v in modifier { $0.pause_annonces = v } })) {
                titre("Pause pendant les annonces", "Pas de nouvelle position autour des grosses annonces (Fed, emploi US, BCE…) sur la devise du marché.")
            }
            .tint(Theme.vert)
            if moteur.reglages.pause_annonces {
                HStack(spacing: 8) {
                    ForEach([15, 30, 60], id: \.self) { v in
                        Button { modifier { $0.annonces_minutes = v } } label: { Puce(texte: "±\(v) min", choisi: moteur.reglages.annonces_minutes == v) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
        .carte(18)
    }

    private var horaires: some View {
        let h = moteur.reglages.horaires
        return VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { h.actif }, set: { v in modifier { $0.horaires.actif = v } })) {
                titre("Horaires de trading", "Le robot n'ouvre de position que dans ce créneau (heure de Paris).")
            }
            .tint(Theme.vert)
            if h.actif {
                Stepper(value: Binding(get: { h.debut }, set: { v in modifier { $0.horaires.debut = v } }), in: 0...23) {
                    Text("De \(h.debut) h").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                }
                Stepper(value: Binding(get: { h.fin }, set: { v in modifier { $0.horaires.fin = v } }), in: 1...24) {
                    Text("À \(h.fin) h").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                }
            }
        }
        .carte(18)
    }

    private var alertes: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: Binding(get: { moteur.reglages.alertes }, set: { v in modifier { $0.alertes = v } })) {
                titre("Alertes de trades", "Une notification (ntfy + Telegram) à chaque trade ouvert ou fermé, avec le montant.")
            }
            Toggle(isOn: Binding(get: { moteur.reglages.resumes }, set: { v in modifier { $0.resumes = v } })) {
                titre("Résumés", "Le bilan du jour à 22 h (lundi au vendredi) et le bilan de la semaine le dimanche à 19 h.")
            }
            // 16/11 : bannière « trade en direct » sur l'écran verrouillé et la Dynamic Island (propre à cet iPhone)
            Toggle(isOn: Binding(get: { Live.actif }, set: { v in Live.changer(v); moteur.objectWillChange.send() })) {
                titre("Trades en direct", "La bannière sur l'écran verrouillé et dans la Dynamic Island, avec le gain qui bouge pendant le trade.")
            }
        }
        .tint(Theme.vert).carte(18)
    }

    private func titre(_ t: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(t).font(.headline).foregroundStyle(.white)
            Text(s).font(.caption).foregroundStyle(Theme.doux)
        }
    }
}


/// Ajouter un compte démo MT5 (un robot de plus).
struct AjoutCompte: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var fermer
    var fini: (String?) -> Void
    @State private var nom = ""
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
                    Text(session.reelAutorise ? "Nouveau compte MT5" : "Nouveau compte démo").font(.system(size: 28, weight: .bold)).foregroundStyle(.white).padding(.top, 30)
                    if session.reelAutorise {
                        Text("Compte RÉEL accepté pour toi : mets le serveur exact de ton courtier (ex. BlackBullMarkets-Live). Pertes max par défaut : 100 € par trade, 300 € par jour — tu les changes ensuite dans Réglages. Commence petit.")
                            .font(.footnote.weight(.semibold)).foregroundStyle(Theme.rouge)
                    }
                    Text("App MetaTrader 5 → Paramètres → Nouveau compte → MetaQuotes Ltd → compte démo (couverture activée). Fais une capture de l’écran final : il montre le numéro et le mot de passe.")
                        .font(.footnote).foregroundStyle(Theme.doux)
                    BoutonGuideMT5()
                    VStack(alignment: .leading, spacing: 10) {
                        champ("Nom affiché (ex. : Test 2)", $nom)
                        champ("Numéro de compte (login)", $login, clavier: .numberPad)
                        champ("Mot de passe MT5 (maître)", $mdp, secret: true)
                        champ("Serveur", $serveur)
                    }.carte()
                    if let e = erreur {
                        Label(e, systemImage: "exclamationmark.triangle.fill").font(.footnote.weight(.semibold)).foregroundStyle(Theme.rouge).carte(14)
                    }
                    Button {
                        envoi = true; erreur = nil
                        Task {
                            let (e, id) = await session.ajouterCompte(nom: nom, login: login, mdp: mdp, serveur: serveur)
                            envoi = false
                            if let e { erreur = e } else { fini(id); fermer() }
                        }
                    } label: { HStack { if envoi { ProgressView().tint(.white) }; Text("Brancher ce compte") } }
                    .buttonStyle(BoutonVerre(teinte: Theme.orFonce)).disabled(envoi)
                    Button("Annuler") { fermer() }.buttonStyle(BoutonVerre())
                    Text(session.reelAutorise ? "Il se connecte en 30 s à 2 minutes." : "Le robot refuse tout compte réel. Il se connecte en 30 s à 2 minutes.").font(.caption).foregroundStyle(Theme.tresDoux)
                }
                .padding(20)
            }
        }
        .preferredColorScheme(.dark)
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


/// Compte RÉEL : l'utilisateur règle lui-même ses pertes maximum (par trade, par jour) et la taille max d'une position.
struct PlafondsReel: View {
    @EnvironmentObject var moteur: Moteur
    let limites: LimitesReel?
    var capital: Double = 0
    @State private var trade = ""
    @State private var jour = ""
    @State private var lot = ""
    @State private var part = ""
    @State private var change = false

    // 17/11 : valeurs libres (on tape ce qu'on veut, au centime), et le vrai risque en % du compte
    private func nb(_ t: String) -> Double? { Double(t.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) }
    private func pct(_ v: Double?) -> String {
        guard let v, capital > 0 else { return "" }
        return String(format: "= %.1f %% de ton compte", v / capital * 100)
    }
    private var maxReel: Double? {
        guard let t = nb(trade) else { return nil }
        let p = nb(part) ?? 10
        return capital > 0 ? min(t, capital * p / 100) : t
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("COMPTE RÉEL — argent réel", systemImage: "exclamationmark.shield.fill").font(.footnote.weight(.heavy)).foregroundStyle(Theme.rouge)
            Text("Tes pertes maximum. Le robot calcule la perte au stop AVANT chaque trade : si elle dépasse une de ces limites, il réduit la taille ou ne fait pas le trade.")
                .font(.caption).foregroundStyle(Theme.doux)
            if capital > 0 {
                Text(String(format: "Ton compte : %.2f €", capital)).font(.caption.weight(.bold)).foregroundStyle(.white)
            }
            champ("Perte max par trade", "€", $trade, pct(nb(trade)))
            champ("Part max du compte par trade", "%", $part, capital > 0 ? String(format: "= %.2f € avec ton compte", capital * (nb(part) ?? 10) / 100) : "")
            champ("Perte max par jour", "€", $jour, pct(nb(jour)))
            champ("Taille max d’une position", "lot", $lot, "")
            if let m = maxReel {
                Label(String(format: "Un trade ne pourra jamais te faire perdre plus de %.2f €", m), systemImage: "lock.shield.fill")
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.vert)
            }
            if change {
                Button {
                    Task {
                        await moteur.enregistrerPlafonds(trade: nb(trade) ?? 100, jour: nb(jour) ?? 300, lot: nb(lot) ?? 1, part: nb(part) ?? 10)
                        change = false
                    }
                } label: { Label("Enregistrer mes pertes max", systemImage: "checkmark.circle.fill") }
                .buttonStyle(BoutonVerre(teinte: Theme.rouge))
                .disabled(nb(trade) == nil || nb(jour) == nil || nb(lot) == nil || nb(part) == nil)
            }
        }
        .padding(12).background(Theme.rouge.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onAppear { charger() }
        .onChange(of: limites?.perte_max_trade) { _, _ in if !change { charger() } }
    }

    private func charger() {
        let f = { (v: Double) in v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v) }
        trade = f(limites?.perte_max_trade ?? 100); jour = f(limites?.perte_max_jour ?? 300)
        lot = String(format: "%.2f", limites?.lot_max ?? 1); part = f(limites?.part_max_pct ?? 10)
    }

    private func champ(_ titre: String, _ unite: String, _ v: Binding<String>, _ aide: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(titre).font(.subheadline).foregroundStyle(.white)
                Spacer()
                TextField("0", text: Binding(get: { v.wrappedValue }, set: { v.wrappedValue = $0; change = true }))
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing).font(.subheadline.weight(.bold)).monospacedDigit()
                    .foregroundStyle(Theme.or).frame(width: 90)
                    .padding(.horizontal, 8).padding(.vertical, 6).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                Text(unite).font(.subheadline).foregroundStyle(Theme.doux).frame(width: 26, alignment: .leading)
            }
            if !aide.isEmpty { Text(aide).font(.caption2).foregroundStyle(Theme.doux) }
        }
    }
}
