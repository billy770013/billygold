import SwiftUI

// BillyGold 2 : bas de l'espace Robot entièrement refait (20/11/2026).
// Analyse = duel achat/vente + tactiques en cartes dépliables + conditions en liste cochée animée.
// Journal = frise chronologique.

// MARK: - Analyse

struct AnalyseRobot: View {
    @EnvironmentObject var moteur: Moteur
    @State private var symbole = "XAUUSD"
    @State private var ouverts: Set<String> = []
    @Namespace private var ns

    private var marches: [String] {
        let l = Format.ordreMarches.filter { moteur.etat?.marches?[$0]?.actif == true }
        return l.isEmpty ? [moteur.symbolePrincipal] : l
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if marches.count > 1 { choixMarche }
            if let m = moteur.etat?.marches?[symbole] {
                if let c = m.conditions {
                    Duel(achat: c.achat, vente: c.vente, verdict: c.si_maintenant ?? "RIEN", titre: "\(m.nom) · bougies de \(Format.echeance(m.echeance))")
                        .apparition(0)
                    if let equipe = c.equipe, !equipe.isEmpty {
                        TitreSection(titre: "Les tactiques · \(equipe.count)", icone: "person.3.fill")
                        ForEach(Array(equipe.enumerated()), id: \.element.id) { i, t in
                            CarteTactique(t: t, symbole: symbole, ouverte: ouverts.contains(t.id)) {
                                withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
                                    if ouverts.contains(t.id) { ouverts.remove(t.id) } else { ouverts.insert(t.id) }
                                }
                            }
                            .apparition(1 + i)
                        }
                    } else {
                        ListeConditions(titre: "Pour un ACHAT", icone: "arrow.up.right", conds: c.achat, couleur: Theme.vert).apparition(1)
                        ListeConditions(titre: "Pour une VENTE", icone: "arrow.down.right", conds: c.vente, couleur: Theme.rouge).apparition(2)
                    }
                    if let r = c.robot, !r.isEmpty {
                        ListeConditions(titre: "Et côté robot", icone: "cpu.fill", conds: r, couleur: Theme.or).apparition(5)
                    }
                    Label("Les conditions bougent avec le prix : le robot ne décide qu'à la fin de la bougie.", systemImage: "info.circle.fill")
                        .font(.caption).foregroundStyle(Theme.doux).padding(.horizontal, 4)
                } else {
                    attente
                }
            } else {
                attente
            }
        }
        .onAppear { if !marches.contains(symbole) { symbole = marches.first ?? "XAUUSD" } }
        .onChange(of: moteur.marche) { _, _ in symbole = marches.first ?? moteur.symbolePrincipal }
    }

    private var attente: some View {
        HStack(spacing: 14) {
            Radar().frame(width: 54, height: 54)
            Text("Les conditions arrivent au prochain passage du robot (moins de 15 secondes).")
                .font(.footnote.weight(.semibold)).foregroundStyle(Theme.doux)
        }
        .carte(16)
    }

    private var choixMarche: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(marches, id: \.self) { k in
                    let choisi = k == symbole
                    Button { withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { symbole = k } } label: {
                        Text(moteur.etat?.marches?[k]?.nom ?? k)
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(choisi ? Theme.encre : .white)
                            .padding(.horizontal, 18).padding(.vertical, 10)
                            .frame(minHeight: 44)
                            .background {
                                if choisi {
                                    Capsule().fill(Theme.degradeOr).shadow(color: Theme.or.opacity(0.5), radius: 8)
                                        .matchedGeometryEffect(id: "marche", in: ns)
                                } else {
                                    Capsule().fill(.white.opacity(0.07))
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: symbole)
    }
}

// MARK: - Duel achat / vente

/// Deux anneaux face à face : combien de conditions sont réunies pour acheter et pour vendre.
struct Duel: View {
    let achat: [Condition]
    let vente: [Condition]
    let verdict: String
    let titre: String
    var body: some View {
        let na = achat.filter(\.ok).count, nv = vente.filter(\.ok).count
        VStack(spacing: 14) {
            Text(titre).font(.footnote.weight(.bold)).foregroundStyle(Theme.or)
            HStack(spacing: 0) {
                anneau("ACHAT", na, achat.count, Theme.vert, gagne: verdict == "ACHAT")
                VStack(spacing: 4) {
                    Text("VS").font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(Theme.or)
                    Rectangle().fill(LinearGradient(colors: [.clear, Theme.or.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom))
                        .frame(width: 1, height: 60)
                }
                .frame(width: 44)
                anneau("VENTE", nv, vente.count, Theme.rouge, gagne: verdict == "VENTE")
            }
            Text(phrase(na, nv))
                .font(.footnote.weight(.semibold)).foregroundStyle(.white).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .verre(28)
        .accessibilityElement(children: .combine)
    }

    private func phrase(_ na: Int, _ nv: Int) -> String {
        switch verdict {
        case "ACHAT": return "Toutes les conditions d'achat sont là : il achèterait à la fin de la bougie."
        case "VENTE": return "Toutes les conditions de vente sont là : il vendrait à la fin de la bougie."
        default:
            if na == 0 && nv == 0 { return "Aucune condition réunie : le marché ne donne pas de signal." }
            return na >= nv ? "Plus proche d'un achat, mais il manque \(achat.count - na) condition(s)." : "Plus proche d'une vente, mais il manque \(vente.count - nv) condition(s)."
        }
    }

    private func anneau(_ titre: String, _ n: Int, _ total: Int, _ c: Color, gagne: Bool) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Arc(valeur: total > 0 ? Double(n) / Double(total) : 0, couleur: c, epaisseur: 9)
                VStack(spacing: 0) {
                    Text("\(n)/\(total)").font(.system(size: 24, weight: .heavy, design: .rounded)).monospacedDigit().foregroundStyle(.white)
                    Text("réunies").font(.caption2.weight(.bold)).foregroundStyle(Theme.doux)
                }
            }
            .frame(width: 104, height: 104)
            .scaleEffect(gagne ? 1.06 : 1)
            .shadow(color: gagne ? c.opacity(0.7) : .clear, radius: 16)
            Text(titre).font(.subheadline.weight(.heavy)).foregroundStyle(c)
                .padding(.horizontal, 12).padding(.vertical, 5).background(c.opacity(0.15), in: Capsule())
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Carte d'une tactique

struct CarteTactique: View {
    let t: MembreEquipe
    let symbole: String
    let ouverte: Bool
    let basculer: () -> Void

    var body: some View {
        let na = t.achat.filter(\.ok).count, nv = t.vente.filter(\.ok).count
        let statut = statutTexte
        VStack(alignment: .leading, spacing: 14) {
            Button(action: basculer) {
                HStack(spacing: 12) {
                    Image(systemName: icone)
                        .font(.system(size: 18, weight: .bold)).foregroundStyle(statut.1 == Theme.doux ? Theme.or : Theme.encre)
                        .frame(width: 46, height: 46)
                        .background(Circle().fill(statut.1 == Theme.doux ? AnyShapeStyle(Theme.or.opacity(0.15)) : AnyShapeStyle(statut.1.gradient)))
                        .symbolEffect(.pulse, isActive: t.position != nil)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t.nom).font(.headline).foregroundStyle(.white).lineLimit(1)
                        Text(statut.0).font(.caption.weight(.heavy)).foregroundStyle(statut.1 == Theme.doux ? Theme.doux : statut.1)
                    }
                    Spacer(minLength: 4)
                    if let r = t.test?.rend {
                        Text("test " + Format.pct(r, decimales: 0, signe: true))
                            .font(.caption.weight(.heavy)).foregroundStyle(Theme.or)
                            .padding(.horizontal, 9).padding(.vertical, 5).background(Theme.or.opacity(0.13), in: Capsule())
                    }
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.or)
                        .rotationEffect(.degrees(ouverte ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            VStack(spacing: 8) {
                barre("Achat", na, t.achat.count, Theme.vert)
                barre("Vente", nv, t.vente.count, Theme.rouge)
            }

            if ouverte {
                VStack(alignment: .leading, spacing: 12) {
                    if let d = t.description, !d.isEmpty {
                        Text(d).font(.footnote).foregroundStyle(Theme.doux)
                    }
                    let cote = (t.vente.isEmpty ? 0 : Double(nv) / Double(t.vente.count)) > (t.achat.isEmpty ? 0 : Double(na) / Double(t.achat.count))
                    let conds = cote ? t.vente : t.achat
                    Text(cote ? "Le plus proche : une VENTE" : "Le plus proche : un ACHAT")
                        .font(.caption.weight(.heavy)).foregroundStyle(cote ? Theme.rouge : Theme.vert)
                    ForEach(Array(conds.enumerated()), id: \.element) { i, c in
                        LigneCondition(c: c, couleur: cote ? Theme.rouge : Theme.vert, rang: i)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            BoutonLancerOr(membre: t, symbole: symbole)
        }
        .padding(16)
        .verre(26)
        .overlay {
            if t.position != nil {
                RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Theme.vert.opacity(0.7), lineWidth: 1.5)
                    .shadow(color: Theme.vert.opacity(0.6), radius: 8)
            }
        }
    }

    private var icone: String {
        if t.position != nil { return "bolt.fill" }
        switch t.si_maintenant ?? "RIEN" {
        case "ACHAT": return "arrow.up.right"
        case "VENTE": return "arrow.down.right"
        default: return "hourglass"
        }
    }
    private var statutTexte: (String, Color) {
        if t.position != nil { return ("EN POSITION", Theme.vert) }
        switch t.si_maintenant ?? "RIEN" {
        case "ACHAT": return ("achèterait maintenant", Theme.vert)
        case "VENTE": return ("vendrait maintenant", Theme.rouge)
        default: return ("attend son signal", Theme.doux)
        }
    }

    private func barre(_ titre: String, _ n: Int, _ total: Int, _ c: Color) -> some View {
        HStack(spacing: 10) {
            Text(titre).font(.caption.weight(.bold)).foregroundStyle(Theme.doux).frame(width: 46, alignment: .leading)
            BarreAnimee(part: total > 0 ? Double(n) / Double(total) : 0, couleur: c)
            Text("\(n)/\(total)").font(.caption.weight(.heavy)).monospacedDigit().foregroundStyle(.white).frame(width: 34, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Une condition : coche verte animée ou croix, texte, détail.
struct LigneCondition: View {
    let c: Condition
    let couleur: Color
    var rang = 0
    @State private var vu = false
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: c.ok ? "checkmark.circle.fill" : "xmark.circle")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(c.ok ? couleur : Theme.tresDoux)
                .scaleEffect(vu ? 1 : 0.3)
                .opacity(vu ? 1 : 0)
            VStack(alignment: .leading, spacing: 2) {
                Text(c.texte).font(.subheadline.weight(.semibold)).foregroundStyle(c.ok ? .white : Theme.doux)
                if let d = c.detail, !d.isEmpty { Text(d).font(.caption).foregroundStyle(Theme.tresDoux) }
            }
            Spacer(minLength: 0)
        }
        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.6).delay(0.05 * Double(min(rang, 10)))) { vu = true } }
        .accessibilityElement(children: .combine)
        .accessibilityLabel((c.ok ? "Réunie : " : "Manquante : ") + c.texte)
    }
}

struct ListeConditions: View {
    let titre: String
    let icone: String
    let conds: [Condition]
    let couleur: Color
    var body: some View {
        let n = conds.filter(\.ok).count
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: icone).font(.system(size: 14, weight: .heavy)).foregroundStyle(couleur == Theme.or ? Theme.encre : .white)
                    .frame(width: 32, height: 32).background(couleur.gradient, in: Circle())
                Text(titre).font(.headline).foregroundStyle(.white)
                Spacer()
                Text("\(n)/\(conds.count)").font(.subheadline.weight(.heavy)).monospacedDigit().foregroundStyle(couleur)
            }
            BarreAnimee(part: conds.isEmpty ? 0 : Double(n) / Double(conds.count), couleur: couleur)
            ForEach(Array(conds.enumerated()), id: \.element) { i, c in LigneCondition(c: c, couleur: couleur, rang: i) }
        }
        .carte(16)
    }
}

// MARK: - Lancer un trade (style or)

struct BoutonLancerOr: View {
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
            VStack(alignment: .leading, spacing: 8) {
                if membre.position == nil {
                    Button { demande = true } label: {
                        HStack(spacing: 8) {
                            if envoi { ProgressView().tint(Theme.encre) } else { Image(systemName: "bolt.fill") }
                            Text(envoi ? "Envoi au robot…" : "Lancer un trade maintenant")
                        }
                    }
                    .buttonStyle(BoutonOr())
                    .disabled(envoi)
                }
                if let r = reponse {
                    Label(r, systemImage: reussi ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(reussi ? Theme.vert : Theme.orange)
                        .transition(.scale.combined(with: .opacity))
                        .onTapGesture { withAnimation { reponse = nil } }
                }
            }
            .sensoryFeedback(.success, trigger: reussi)
            .confirmationDialog((moteur.estReel ? "⚠️ COMPTE RÉEL · " : "") + "Lancer « \(membre.nom) » maintenant ?", isPresented: $demande, titleVisibility: .visible) {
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
            withAnimation(.spring) { reussi = ok; reponse = texte }
            envoi = false
        }
    }
}

// MARK: - Journal en frise

struct JournalRobot: View {
    @EnvironmentObject var moteur: Moteur
    @State private var filtre = "Tous"
    var body: some View {
        let tout = (moteur.etat?.journal ?? []).sorted { $0.t > $1.t }
        let noms = Array(Set(tout.map { $0.nom ?? $0.symbole })).sorted()
        let liste = Array((filtre == "Tous" ? tout : tout.filter { ($0.nom ?? $0.symbole) == filtre }).prefix(60))
        VStack(alignment: .leading, spacing: 14) {
            if noms.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(["Tous"] + noms, id: \.self) { n in
                            Button { withAnimation(.spring) { filtre = n } } label: {
                                Text(n).font(.subheadline.weight(.heavy))
                                    .foregroundStyle(filtre == n ? Theme.encre : .white)
                                    .padding(.horizontal, 16).frame(minHeight: 40)
                                    .background(filtre == n ? AnyShapeStyle(Theme.degradeOr) : AnyShapeStyle(Color.white.opacity(0.07)), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            if liste.isEmpty {
                HStack(spacing: 14) {
                    Radar().frame(width: 54, height: 54)
                    Text("Le journal se remplit à chaque fin de bougie : ce que le robot a décidé et pourquoi.")
                        .font(.footnote.weight(.semibold)).foregroundStyle(Theme.doux)
                }
                .carte(16)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(liste.enumerated()), id: \.element.id) { i, j in
                        EtapeJournal(j: j, derniere: i == liste.count - 1)
                            .apparition(min(i, 8))
                    }
                }
            }
        }
    }
}

struct EtapeJournal: View {
    let j: EntreeJournal
    let derniere: Bool
    var body: some View {
        let (icone, c) = style
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Image(systemName: icone).font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(c == Theme.doux ? Theme.encre : .white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(c == Theme.doux ? AnyShapeStyle(Theme.or.opacity(0.7)) : AnyShapeStyle(c.gradient)))
                    .shadow(color: c.opacity(0.6), radius: 6)
                if !derniere {
                    Rectangle().fill(LinearGradient(colors: [Theme.or.opacity(0.5), Theme.or.opacity(0.1)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 2).frame(maxHeight: .infinity)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(j.titre ?? (j.decision ?? "Analyse").capitalized).font(.subheadline.weight(.heavy)).foregroundStyle(.white)
                    Spacer(minLength: 6)
                    Text(Format.heure(j.t, "HH:mm")).font(.caption.weight(.heavy)).monospacedDigit().foregroundStyle(Theme.or)
                }
                Text([j.nom ?? j.symbole, Format.echeanceCourte(j.echeance), Format.heure(j.t, "EEEE d MMM").capitalized, j.prix.map { "prix " + Format.prix($0) }]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(Theme.doux)
                if let r = j.raison, !r.isEmpty {
                    Text(r).font(.footnote).foregroundStyle(.white.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                }
                if let m = j.manque, !m.isEmpty {
                    FlowChips(textes: m)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .verre(20)
            .padding(.bottom, 12)
        }
        .accessibilityElement(children: .combine)
    }

    private var style: (String, Color) {
        switch j.decision ?? "" {
        case "achat": return ("arrow.up", Theme.vert)
        case "vente": return ("arrow.down", Theme.rouge)
        case "ignoré": return ("hand.raised.fill", Theme.orange)
        case "securise": return ("lock.fill", Theme.vert)
        case "erreur": return ("exclamationmark.triangle.fill", Theme.rouge)
        default: return ("minus", Theme.doux)
        }
    }
}

/// Puces « ce qui manquait », qui passent à la ligne.
struct FlowChips: View {
    let textes: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(textes, id: \.self) { t in
                Label(t, systemImage: "xmark")
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.rouge.opacity(0.95))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Theme.rouge.opacity(0.12), in: Capsule())
            }
        }
    }
}
