import SwiftUI

/// Onglet Robot : conditions en direct (« si la bougie fermait maintenant ») + journal des décisions.
struct RobotView: View {
    @EnvironmentObject var moteur: Moteur
    @State private var symbole = "XAUUSD"
    @State private var filtreJournal = "Tous"

    private var choix: [(String, String)] {
        let m = moteur.etat?.marches ?? [:]
        let actifs = Format.ordreMarches.filter { m[$0]?.actif == true }
        return (actifs.isEmpty ? ["XAUUSD"] : actifs).map { ($0, m[$0]?.nom ?? "Or") }
    }

    /// "marche" = verdict + tactiques (onglet Marché) ; "journal" = journal des décisions (onglet Historique)
    var partie = "marche"
    @State private var ouverts: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if partie == "journal" {
                journal
            } else {
                if choix.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(choix, id: \.0) { k, nom in
                                Button { symbole = k } label: { Puce(texte: nom, choisi: symbole == k).frame(width: 120) }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                if let m = moteur.etat?.marches?[symbole] {
                    verdict(m)
                    if let c = m.conditions, let eq = c.equipe, !eq.isEmpty {
                        HStack {
                            Etiquette("Les tactiques")
                            Spacer()
                            Text("touche pour le détail").font(.caption2).foregroundStyle(Theme.tresDoux)
                        }
                        .padding(.horizontal, 4)
                        ForEach(eq) { membre($0) }
                        if let r = c.robot { liste("Et côté robot", r, Theme.or) }
                    } else if let c = m.conditions {
                        liste("Pour un ACHAT", c.achat, Theme.vert)
                        liste("Pour une VENTE", c.vente, Theme.rouge)
                        if let r = c.robot { liste("Et côté robot", r, Theme.or) }
                    } else {
                        Text("Les conditions arrivent au prochain passage du robot (moins de 15 secondes).")
                            .font(.subheadline).foregroundStyle(Theme.doux).carte(18)
                    }
                }
            }
        }
        .onChange(of: choix.map(\.0)) { _, liste in if !liste.contains(symbole) { symbole = liste.first ?? "XAUUSD" } }
    }

    // MARK: verdict

    private func verdict(_ m: Marche) -> some View {
        let sm = m.conditions?.si_maintenant ?? "RIEN"
        let c: Color = sm == "ACHAT" ? Theme.vert : (sm == "VENTE" ? Theme.rouge : Theme.doux)
        let texte = sm == "ACHAT" ? "il ACHÈTERAIT" : (sm == "VENTE" ? "il VENDRAIT" : "il ne ferait rien")
        return VStack(alignment: .leading, spacing: 12) {
            Etiquette("\(m.nom) · bougies de \(Format.echeance(m.echeance))")
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: sm == "RIEN" ? "pause.circle.fill" : (sm == "ACHAT" ? "arrow.up.circle.fill" : "arrow.down.circle.fill"))
                    .font(.system(size: 38)).foregroundStyle(c)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Si la bougie fermait maintenant,").font(.subheadline).foregroundStyle(Theme.doux)
                    Text(texte).font(.system(size: 24, weight: .bold)).foregroundStyle(c)
                }
            }
            CompteARebours(cible: m.prochaine_analyse)
            Text("Les conditions bougent avec le prix. Seul compte l'état au moment exact où la bougie se ferme.")
                .font(.caption2).foregroundStyle(Theme.tresDoux)
        }
        .carte(20)
    }

    // MARK: liste de conditions

    private func liste(_ titre: String, _ conds: [Condition], _ couleur: Color) -> some View {
        let ok = conds.filter(\.ok).count
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(titre).font(.headline).foregroundStyle(.white)
                Spacer()
                Text("\(ok)/\(conds.count)").font(.subheadline.weight(.bold)).monospacedDigit()
                    .foregroundStyle(ok == conds.count ? couleur : Theme.doux)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background((ok == conds.count ? couleur : Color.white).opacity(0.14), in: Capsule())
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.10))
                    Capsule().fill(couleur).frame(width: g.size.width * CGFloat(ok) / CGFloat(max(conds.count, 1)))
                }
            }.frame(height: 6)
            ForEach(conds, id: \.self) { c in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: c.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.body).foregroundStyle(c.ok ? Theme.vert : Theme.rouge.opacity(0.9))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.texte).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                        if let d = c.detail, !d.isEmpty {
                            Text(d).font(.caption).monospacedDigit().foregroundStyle(Theme.doux)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .carte(18)
    }

    // MARK: équipe

    private func membre(_ e: MembreEquipe) -> some View {
        let sm = e.si_maintenant ?? "RIEN"
        let na = e.achat.filter(\.ok).count, nv = e.vente.filter(\.ok).count
        let achatPlusProche = na * max(e.vente.count, 1) >= nv * max(e.achat.count, 1)
        let conds = achatPlusProche ? e.achat : e.vente
        let c: Color = sm == "ACHAT" ? Theme.vert : (sm == "VENTE" ? Theme.rouge : Theme.doux)
        let ouvert = ouverts.contains(e.id)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.doux)
                    .rotationEffect(.degrees(ouvert ? 90 : 0))
                Text(e.nom).font(.headline).foregroundStyle(.white)
                if e.position != nil {
                    Text("EN POSITION").font(.system(size: 9, weight: .heavy)).foregroundStyle(Color(red: 0.24, green: 0.15, blue: 0))
                        .padding(.horizontal, 6).padding(.vertical, 2).background(Theme.degradeOr, in: Capsule())
                }
                Spacer()
                Text(sm == "RIEN" ? "attend" : (sm == "ACHAT" ? "achèterait" : "vendrait"))
                    .font(.caption.weight(.bold)).foregroundStyle(c)
            }
            HStack(spacing: 6) {
                capsule("Achat \(na)/\(e.achat.count)", achatPlusProche ? Theme.vert : Theme.doux)
                capsule("Vente \(nv)/\(e.vente.count)", achatPlusProche ? Theme.doux : Theme.rouge)
                if let t = e.test { capsule("test \(t.rend >= 0 ? "+" : "")\(Int(t.rend)) %", Theme.or) }
            }
            if ouvert {
            if let d = e.description, !d.isEmpty { Text(d).font(.caption).foregroundStyle(Theme.doux) }
            Text(achatPlusProche ? "Le plus proche : un ACHAT" : "Le plus proche : une VENTE")
                .font(.caption2.weight(.semibold)).foregroundStyle(Theme.tresDoux)
            ForEach(conds, id: \.self) { x in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: x.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.footnote).foregroundStyle(x.ok ? Theme.vert : Theme.rouge.opacity(0.9))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(x.texte).font(.footnote.weight(.medium)).foregroundStyle(.white)
                        if let d = x.detail, !d.isEmpty { Text(d).font(.caption2).monospacedDigit().foregroundStyle(Theme.doux) }
                    }
                    Spacer(minLength: 0)
                }
            }
            }
            BoutonLancer(membre: e, symbole: symbole)
        }
        .carte(18)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.snappy) { if ouvert { ouverts.remove(e.id) } else { ouverts.insert(e.id) } } }
    }

    private func capsule(_ t: String, _ c: Color) -> some View {
        Text(t).font(.caption2.weight(.bold)).monospacedDigit().foregroundStyle(c)
            .padding(.horizontal, 8).padding(.vertical, 3).background(c.opacity(0.15), in: Capsule())
    }

    // MARK: journal

    private var journal: some View {
        let tout = moteur.etat?.journal ?? []
        let noms = Array(Set(tout.compactMap(\.nom))).sorted()
        let liste = filtreJournal == "Tous" ? tout : tout.filter { $0.nom == filtreJournal }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Journal du robot").font(.headline).foregroundStyle(.white)
                Spacer()
                Text("\(liste.count) décision(s)").font(.caption).foregroundStyle(Theme.doux)
            }
            Text("À chaque fin de bougie : ce qu'il a décidé et pourquoi.").font(.caption).foregroundStyle(Theme.doux)
            if noms.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(["Tous"] + noms, id: \.self) { n in
                            Button { filtreJournal = n } label: { Puce(texte: n, choisi: filtreJournal == n).frame(width: 100) }.buttonStyle(.plain)
                        }
                    }
                }
            }
            if liste.isEmpty {
                Text("Le journal se remplit à chaque fin de bougie.").font(.subheadline).foregroundStyle(Theme.tresDoux)
            }
            ForEach(liste.prefix(60)) { j in ligneJournal(j) }
        }
        .carte(18)
    }

    private func ligneJournal(_ j: EntreeJournal) -> some View {
        let (icone, c): (String, Color) = {
            switch j.decision {
            case "achat": return ("arrow.up.circle.fill", Theme.vert)
            case "vente": return ("arrow.down.circle.fill", Theme.rouge)
            case "ignoré": return ("hand.raised.circle.fill", Theme.orange)
            case "securise": return ("lock.shield.fill", Theme.vert)
            case "erreur": return ("exclamationmark.triangle.fill", Theme.rouge)
            default: return ("minus.circle.fill", Theme.doux)
            }
        }()
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: icone).font(.title3).foregroundStyle(c)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(j.titre ?? "—").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                    Text("\(j.nom ?? j.symbole) · \(Format.echeanceCourte(j.echeance))").font(.caption).foregroundStyle(Theme.tresDoux)
                }
                Text(Format.heure(j.t, "EEEE d MMM · HH:mm").capitalized + (j.prix.map { " · prix " + Format.prix($0) } ?? ""))
                    .font(.caption).monospacedDigit().foregroundStyle(Theme.doux)
                if let r = j.raison { Text(r).font(.caption).foregroundStyle(.white.opacity(0.85)) }
                ForEach(j.manque ?? [], id: \.self) { x in
                    Text("✗ " + x).font(.caption2).foregroundStyle(Theme.rouge.opacity(0.85))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Bouton sous chaque tactique : lancer un trade tout de suite, sans attendre la fin de la bougie (l'heure d'analyse).
/// Le robot garde le stop, l'objectif et la taille de la tactique, et refuse si elle a déjà une position.
struct BoutonLancer: View {
    @EnvironmentObject var moteur: Moteur
    let membre: MembreEquipe
    let symbole: String
    @State private var demande = false
    @State private var envoi = false
    @State private var reussi = false
    @State private var reponse: String?

    private var explication: String {
        let etat: String
        switch membre.si_maintenant ?? "RIEN" {
        case "ACHAT": etat = "En ce moment cette tactique achèterait."
        case "VENTE": etat = "En ce moment cette tactique vendrait."
        default: etat = "En ce moment ses conditions ne sont pas toutes réunies : c'est toi qui décides."
        }
        return etat + " Le trade part tout de suite au prix du marché, avec le stop, l'objectif et la taille de cette tactique, sur ton compte \(moteur.motCompte)."
    }

    var body: some View {
        let sens = membre.lancer ?? []
        if !sens.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                if membre.position == nil {
                    Button { demande = true } label: {
                        HStack(spacing: 6) {
                            if envoi { ProgressView().tint(.black).scaleEffect(0.8) } else { Image(systemName: "bolt.fill") }
                            Text(envoi ? "Envoi au robot…" : "Lancer un trade maintenant")
                        }
                        .font(.footnote.weight(.bold)).foregroundStyle(Color(red: 0.24, green: 0.15, blue: 0))
                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                        .background(Theme.degradeOr, in: Capsule())
                    }
                    .buttonStyle(.plain).disabled(envoi).opacity(envoi ? 0.6 : 1)
                }
                if let r = reponse {
                    Label(r, systemImage: reussi ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(reussi ? Theme.vert : Theme.orange)
                        .onTapGesture { reponse = nil }
                }
            }
            .confirmationDialog("Lancer « \(membre.nom) » maintenant ?", isPresented: $demande, titleVisibility: .visible) {
                if sens.contains("ACHAT") { Button("Acheter maintenant") { envoyer("ACHAT") } }
                if sens.contains("VENTE") { Button("Vendre maintenant") { envoyer("VENTE") } }
                Button("Annuler", role: .cancel) {}
            } message: { Text(explication) }
        }
    }

    private func envoyer(_ sens: String) {
        guard !envoi else { return }
        envoi = true
        reponse = nil
        Task {
            let (ok, texte) = await moteur.lancer(tactique: membre.id, symbole: symbole, sens: sens)
            reussi = ok
            reponse = texte
            envoi = false
        }
    }
}
