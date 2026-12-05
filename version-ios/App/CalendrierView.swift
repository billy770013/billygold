import SwiftUI

/// Calendrier des gains et pertes : un mois à l'écran, chaque case montre ce que les trades FERMÉS ce jour-là
/// ont rapporté (heure de Paris, comme l'Historique). Toucher un jour = le détail de ses trades en dessous.
struct CalendrierView: View {
    @EnvironmentObject var moteur: Moteur
    @State private var mois = CalendrierView.debutMois(Date())
    @State private var choisi: Date?

    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        c.locale = Locale(identifier: "fr_FR")
        c.firstWeekday = 2   // la semaine commence le lundi
        return c
    }()

    static func debutMois(_ d: Date) -> Date {
        cal.date(from: cal.dateComponents([.year, .month], from: d)) ?? d
    }

    private static func jourDe(_ t: Trade) -> Date {
        cal.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(t.t)))
    }

    /// Trades fermés rangés par jour (minuit, heure de Paris).
    private var parJour: [Date: [Trade]] {
        Dictionary(grouping: moteur.etat?.trades ?? [], by: CalendrierView.jourDe)
    }

    var body: some View {
        let jours = parJour
        let dev = moteur.etat?.devise
        Page {
            EnTete(titre: "Calendrier")
            carteMois(jours, dev)
            if let j = choisi, let liste = jours[j] { detail(j, liste, dev) }
            bilan(jours, dev)
        }
        .refreshable { await moteur.charger() }
        .onChange(of: moteur.marche) { _, _ in choisi = nil }
    }

    // MARK: - Le mois

    private func totalDe(_ liste: [Trade]) -> Double { liste.reduce(0) { $0 + $1.pnl } }

    private func joursDuMois(_ jours: [Date: [Trade]]) -> [Date: [Trade]] {
        jours.filter { CalendrierView.cal.isDate($0.key, equalTo: mois, toGranularity: .month) }
    }

    /// Cases de la grille : des vides jusqu'au premier jour du mois, puis un jour par case.
    private var cases: [Date?] {
        let cal = CalendrierView.cal
        let nb = cal.range(of: .day, in: .month, for: mois)?.count ?? 30
        let vides = (cal.component(.weekday, from: mois) + 5) % 7   // lundi = 0
        var liste: [Date?] = Array(repeating: nil, count: vides)
        for i in 0..<nb { liste.append(cal.date(byAdding: .day, value: i, to: mois)) }
        return liste
    }

    private var premierMois: Date {
        let plusAncien = (moteur.etat?.trades ?? []).map { $0.t }.min()
        return CalendrierView.debutMois(plusAncien.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? Date())
    }

    private func carteMois(_ jours: [Date: [Trade]], _ dev: String?) -> some View {
        let duMois = joursDuMois(jours)
        let total = duMois.values.reduce(0) { $0 + totalDe($1) }
        let titre = CalendrierView.texte(mois, "LLLL yyyy")
        return VStack(spacing: 14) {
            HStack {
                fleche("chevron.left", -1, actif: mois > premierMois)
                Spacer()
                VStack(spacing: 3) {
                    Text(titre).font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                    if duMois.isEmpty {
                        Text("aucun trade fermé").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.doux)
                    } else {
                        Text(Format.argent(total, dev, signe: true, decimales: 2))
                            .font(.system(size: 17, weight: .bold)).monospacedDigit()
                            .foregroundStyle(total >= 0 ? Theme.vert : Theme.rouge)
                    }
                }
                Spacer()
                fleche("chevron.right", 1, actif: mois < CalendrierView.debutMois(Date()))
            }
            HStack(spacing: 6) {
                ForEach(Array(["L", "M", "M", "J", "V", "S", "D"].enumerated()), id: \.offset) { _, l in
                    Text(l).font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.tresDoux).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(Array(cases.enumerated()), id: \.offset) { _, d in
                    if let d { caseJour(d, jours[d]) } else { Color.clear.frame(height: 56) }
                }
            }
            HStack(spacing: 14) {
                legende(Theme.vert, "jour gagnant")
                legende(Theme.rouge, "jour perdant")
                Spacer()
                Text("touche un jour").font(.caption2).foregroundStyle(Theme.tresDoux)
            }
        }
        .carte(16)
    }

    private func fleche(_ image: String, _ sens: Int, actif: Bool) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                mois = CalendrierView.cal.date(byAdding: .month, value: sens, to: mois) ?? mois
                choisi = nil
            }
        } label: {
            Image(systemName: image).font(.system(size: 16, weight: .bold))
                .foregroundStyle(actif ? Theme.or : Theme.tresDoux.opacity(0.4))
                .frame(width: 42, height: 42)
                .background(.white.opacity(actif ? 0.10 : 0.04), in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(!actif)
    }

    private func legende(_ c: Color, _ texte: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3).fill(c.opacity(0.55)).frame(width: 11, height: 11)
            Text(texte).font(.caption2).foregroundStyle(Theme.doux)
        }
    }

    private func caseJour(_ d: Date, _ liste: [Trade]?) -> some View {
        let aujourdhui = CalendrierView.cal.isDateInToday(d)
        let futur = d > Date()
        let pnl = liste.map(totalDe)
        let couleur: Color = (pnl ?? 0) >= 0 ? Theme.vert : Theme.rouge
        let fond: Color = pnl == nil ? Color.white.opacity(futur ? 0.02 : 0.06) : couleur.opacity(0.24)
        let bord: Color = choisi == d ? .white : (aujourdhui ? Theme.or : .clear)
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { choisi = (choisi == d ? nil : d) }
        } label: {
            VStack(spacing: 4) {
                Text("\(CalendrierView.cal.component(.day, from: d))")
                    .font(.system(size: 13, weight: aujourdhui ? .heavy : .semibold))
                    .foregroundStyle(aujourdhui ? Theme.or : (futur ? Theme.tresDoux : Color.white))
                Text(pnl.map(CalendrierView.court) ?? " ")
                    .font(.system(size: 11, weight: .bold)).monospacedDigit()
                    .foregroundStyle(couleur).lineLimit(1).minimumScaleFactor(0.55)
            }
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity).frame(height: 56)
            .background(fond, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(bord, lineWidth: choisi == d ? 2 : 1.5))
        }
        .buttonStyle(.plain)
        .disabled(liste == nil)
    }

    // MARK: - Le jour touché

    private func detail(_ d: Date, _ liste: [Trade], _ dev: String?) -> some View {
        let total = totalDe(liste)
        let gagnants = liste.filter { $0.pnl > 0 }.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(CalendrierView.texte(d, "EEEE d MMMM")).font(.headline).foregroundStyle(.white)
                Spacer()
                Text(Format.argent(total, dev, signe: true, decimales: 2))
                    .font(.system(size: 20, weight: .bold)).monospacedDigit()
                    .foregroundStyle(total >= 0 ? Theme.vert : Theme.rouge)
            }
            Text("\(liste.count) trade\(liste.count > 1 ? "s" : "") · \(gagnants) gagnant\(gagnants > 1 ? "s" : "")")
                .font(.caption.weight(.semibold)).foregroundStyle(Theme.doux)
            ForEach(liste) { t in
                HStack(spacing: 8) {
                    Text(Format.heure(t.t, "HH:mm")).font(.caption).monospacedDigit().foregroundStyle(Theme.tresDoux)
                    Text(t.sens).font(.caption.weight(.heavy)).foregroundStyle(t.sens == "ACHAT" ? Theme.vert : Theme.rouge)
                    Text(t.tactique ?? t.nom ?? "").font(.caption.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                    Text(t.raison).font(.caption2).foregroundStyle(Theme.tresDoux).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(Format.argent(t.pnl, dev, signe: true, decimales: 2))
                        .font(.subheadline.weight(.bold)).monospacedDigit()
                        .foregroundStyle(t.pnl >= 0 ? Theme.vert : Theme.rouge)
                }
                .padding(.vertical, 8).padding(.horizontal, 10)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .carte(16)
        .transition(.opacity.combined(with: .scale(scale: 0.97)))
    }

    // MARK: - Bilan du mois

    @ViewBuilder
    private func bilan(_ jours: [Date: [Trade]], _ dev: String?) -> some View {
        let totaux = joursDuMois(jours).map { (jour: $0.key, pnl: totalDe($0.value)) }
        if !totaux.isEmpty {
            let gagnants = totaux.filter { $0.pnl > 0 }.count
            let meilleur = totaux.max { $0.pnl < $1.pnl }
            let pire = totaux.min { $0.pnl < $1.pnl }
            let moyenne = totaux.reduce(0) { $0 + $1.pnl } / Double(totaux.count)
            VStack(alignment: .leading, spacing: 12) {
                Etiquette("Bilan du mois")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    tuile("Jours gagnants", "\(gagnants)", Theme.vert)
                    tuile("Jours perdants", "\(totaux.count - gagnants)", totaux.count - gagnants > 0 ? Theme.rouge : Theme.doux)
                    if let m = meilleur {
                        tuile("Meilleur jour · \(CalendrierView.texte(m.jour, "d MMM"))", Format.argent(m.pnl, dev, signe: true, decimales: 2), m.pnl >= 0 ? Theme.vert : Theme.rouge)
                    }
                    if let p = pire, totaux.count > 1 {
                        tuile("Pire jour · \(CalendrierView.texte(p.jour, "d MMM"))", Format.argent(p.pnl, dev, signe: true, decimales: 2), p.pnl >= 0 ? Theme.vert : Theme.rouge)
                    }
                    tuile("Moyenne par jour", Format.argent(moyenne, dev, signe: true, decimales: 2), moyenne >= 0 ? Theme.vert : Theme.rouge)
                    tuile("Jours avec trades", "\(totaux.count)", .white)
                }
            }
            .carte(18)
        }
    }

    private func tuile(_ titre: String, _ valeur: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titre).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.doux).lineLimit(1).minimumScaleFactor(0.7)
            Text(valeur).font(.system(size: 16, weight: .bold)).monospacedDigit().foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Mise en forme

    /// Montant court pour une petite case : « +619 », « −326 », « +4,3 », « +12 k ».
    static func court(_ v: Double) -> String {
        let signe = v >= 0 ? "+" : "−"
        let a = abs(v)
        if a >= 10_000 { return signe + String(format: "%.0f k", a / 1000) }
        if a >= 10 { return signe + String(format: "%.0f", a) }
        return signe + String(format: "%.1f", a).replacingOccurrences(of: ".", with: ",")
    }

    static func texte(_ d: Date, _ format: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR"); f.timeZone = cal.timeZone; f.dateFormat = format
        let s = f.string(from: d)
        return s.prefix(1).uppercased() + s.dropFirst()
    }
}
