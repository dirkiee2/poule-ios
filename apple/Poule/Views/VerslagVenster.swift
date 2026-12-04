import SwiftUI

/// Wedstrijdverslag (`verslagModal` in de webapp): uitslag, verloop (doelpunten, kaarten, wissels), opstelling
/// en video's van Eyecons. Systeemvel (glas van het systeem); de inhoud is effen.
struct VerslagVenster: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    let r: Int
    let mid: String
    @State private var tab: Tab = .verloop

    enum Tab: Hashable { case verloop, opstelling }

    var body: some View {
        let m = data.wedstrijden(r).first { $0.id == mid }
        NavigationStack {
            ScrollView {
                if let m {
                    inhoud(m)
                        .padding(.horizontal)
                        .padding(.bottom, 20)
                } else {
                    ContentUnavailableView("Wedstrijd niet gevonden", systemImage: "questionmark.circle")
                }
            }
            .pouleAchtergrond()
            .navigationTitle("Wedstrijdverslag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sluiten", systemImage: "xmark") { sluit() }
                }
            }
        }
        .task {
            data.volgSeizoen(PouleData.verslagId(r))
            data.volgSeizoen(PouleData.videoId(r))
        }
    }

    @ViewBuilder
    private func inhoud(_ m: Wedstrijd) -> some View {
        let v = data.verslag(r, m)
        let vids = data.videos(r, m)
        VStack(spacing: 14) {
            VerslagKop(r: r, m: m, v: v)
            if v?.opstelling != nil {
                Picker("Onderdeel", selection: $tab) {
                    Text("Verloop").tag(Tab.verloop)
                    Text("Opstelling").tag(Tab.opstelling)
                }
                .pickerStyle(.segmented)
            }
            if tab == .opstelling, let o = v?.opstelling {
                OpstellingKaart(club: m.home, o: o.h, ev: v?.gebeurtenissen ?? [], kant: "h")
                OpstellingKaart(club: m.away, o: o.a, ev: v?.gebeurtenissen ?? [], kant: "a")
            } else {
                if !vids.isEmpty { VideoKaart(videos: vids) }
                Verloop(m: m, v: v, opSlot: Tijd.opSlot(m, nu: data.tik))
            }
            Text(bronTekst(v))
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func bronTekst(_ v: PouleData.Verslag?) -> String {
        guard let v else { return "Bron: VI.nl." }
        if v.live { return "Live: wordt elke minuut bijgewerkt. Na de wedstrijd komt het verslag van VI.nl. Bron: Flashscore." }
        if v.bron == "Flashscore" { return "VI.nl heeft geen verslag van deze wedstrijd, daarom komt dit van Flashscore." }
        return (v.staat == "bezig" ? "Wordt elk uur bijgewerkt. " : "") + "Bron: VI.nl."
    }
}

private struct VerslagKop: View {
    let r: Int
    let m: Wedstrijd
    let v: PouleData.Verslag?

    var body: some View {
        let s = v?.score ?? parseScore(m.result)
        VStack(spacing: 8) {
            Text(meta)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(alignment: .center, spacing: 8) {
                VStack(spacing: 6) {
                    ClubLogo(club: m.home, maat: 40)
                    Text(m.home)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                Text(s.map { "\($0.0) – \($0.1)" } ?? "– : –")
                    .font(.largeTitle.weight(.bold).monospacedDigit())
                    .fixedSize()
                VStack(spacing: 6) {
                    ClubLogo(club: m.away, maat: 40)
                    Text(m.away)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
            let st = statusTekst
            if !st.isEmpty {
                Text(st)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(v?.live == true || v?.staat == "bezig" ? Color.red : Color.secondary)
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var meta: String {
        let t = "Ronde \(r) · " + Tijd.datumKort(m.date) + " · " + Tijd.klok(Tijd.aftrap(m))
        return m.isWvdD ? "Wedstrijd van de Dag · " + t : t
    }

    private var statusTekst: String {
        guard let v else { return "" }
        switch v.staat {
        case "klaar": return "Afgelopen"
        case "rust": return "Rust"
        case "bezig": return v.minuut.isEmpty ? "Bezig" : "Bezig · " + v.minuut
        case "uitgesteld": return "Uitgesteld"
        case "gestaakt": return "Gestaakt"
        default: return ""
        }
    }
}

private struct Verloop: View {
    let m: Wedstrijd
    let v: PouleData.Verslag?
    let opSlot: Bool

    var body: some View {
        let ev = v?.gebeurtenissen ?? []
        if ev.isEmpty {
            Kaart {
                Text(leeg)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else {
            let rijen = regels(ev)
            Kaart {
                ForEach(rijen) { x in
                    switch x.soort {
                    case .scheiding(let tekst):
                        Scheiding(tekst: tekst)
                    case .gebeurtenis(let e, let stand, let eerste):
                        GebeurtenisRegel(e: e, stand: stand, eerste: eerste)
                    }
                }
            }
        }
    }

    private var leeg: String {
        guard let v else { return "Nog geen verslag. Vanaf de aftrap wordt dit elk uur bijgewerkt met de gegevens van VI.nl." }
        if v.live { return "Nog geen doelpunten of kaarten." }
        if v.staat == "bezig" { return "Nog geen doelpunten, kaarten of wissels." }
        if !opSlot { return "De wedstrijd is nog niet begonnen." }
        if v.staat == "gepland" { return "Nog geen verslag. Dit wordt elk uur bijgewerkt met de gegevens van VI.nl." }
        return "VI.nl heeft geen gebeurtenissen bij deze wedstrijd."
    }

    struct Regel: Identifiable {
        enum Soort { case scheiding(String), gebeurtenis(PouleData.Gebeurtenis, String?, Bool) }
        let id: String
        let soort: Soort
    }

    private func regels(_ ev: [PouleData.Gebeurtenis]) -> [Regel] {
        var uit: [Regel] = []
        var h = 0, a = 0
        var rust = false
        var eerste = Set<String>()
        for e in ev {
            if !rust && e.minuut >= 46 {
                rust = true
                let t = (v?.rust ?? "").isEmpty ? "Rust" : "Rust · " + (v?.rust ?? "")
                uit.append(Regel(id: "rust", soort: .scheiding(t)))
            }
            var stand: String?
            var isEerste = false
            if e.isDoelpunt {
                if e.voor == "h" { h += 1 } else { a += 1 }
                stand = "\(h)-\(a)"
                if m.isWvdD && !eerste.contains(e.voor) {
                    eerste.insert(e.voor)
                    isEerste = true
                }
            }
            uit.append(Regel(id: "e\(e.id)", soort: .gebeurtenis(e, stand, isEerste)))
        }
        if v?.staat == "klaar" {
            let s = v?.score
            let t = s.map { "Einde · \($0.0)-\($0.1)" } ?? "Einde"
            uit.append(Regel(id: "einde", soort: .scheiding(t)))
        }
        return uit
    }
}

private struct Scheiding: View {
    let tekst: String

    var body: some View {
        HStack {
            VStack { Divider() }
            Text(tekst)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .fixedSize()
            VStack { Divider() }
        }
        .padding(.vertical, 6)
    }
}

private struct GebeurtenisRegel: View {
    let e: PouleData.Gebeurtenis
    let stand: String?
    let eerste: Bool

    var body: some View {
        let thuis = e.s != "a"
        HStack(alignment: .center, spacing: 8) {
            if thuis {
                tekst(.trailing)
                icoon
            } else {
                Spacer(minLength: 0).frame(maxWidth: .infinity)
            }
            VStack(spacing: 1) {
                Text(e.t)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if let stand {
                    Text(stand)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                }
            }
            .frame(width: 48)
            if thuis {
                Spacer(minLength: 0).frame(maxWidth: .infinity)
            } else {
                icoon
                tekst(.leading)
            }
        }
        .padding(.vertical, 4)
        .background(stand != nil ? Color.poule.opacity(0.06) : .clear, in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(toegankelijk)
    }

    private func tekst(_ uitlijning: HorizontalAlignment) -> some View {
        VStack(alignment: uitlijning, spacing: 1) {
            Text(e.p.isEmpty ? "–" : e.p)
                .font(.subheadline.weight(e.isDoelpunt ? .semibold : .regular))
                .lineLimit(2)
            let sub = onder
            if !sub.isEmpty {
                Text(sub)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(uitlijning == .trailing ? .trailing : .leading)
        .frame(maxWidth: .infinity, alignment: uitlijning == .trailing ? .trailing : .leading)
    }

    private var onder: String {
        var t: String
        switch e.k {
        case "goal": t = e.x.isEmpty ? "" : "assist " + e.x
        case "pen": t = "penalty"
        case "eigen": t = "eigen doelpunt"
        case "mis": t = "penalty gemist"
        case "geelrood": t = "tweede gele kaart"
        case "rood": t = "rode kaart"
        case "wissel": t = e.x.isEmpty ? "" : "voor " + e.x
        default: t = ""
        }
        if eerste { t += t.isEmpty ? "1e goal" : " · 1e goal" }
        return t
    }

    @ViewBuilder
    private var icoon: some View {
        Group {
            switch e.k {
            case "goal", "pen":
                Image(systemName: "soccerball").foregroundStyle(.primary)
            case "eigen":
                Image(systemName: "soccerball").foregroundStyle(.red)
            case "mis":
                Image(systemName: "xmark.circle").foregroundStyle(.secondary)
            case "geel":
                Kaartje(kleur: .yellow)
            case "rood":
                Kaartje(kleur: .red)
            case "geelrood":
                HStack(spacing: -3) { Kaartje(kleur: .yellow); Kaartje(kleur: .red) }
            case "wissel":
                Image(systemName: "arrow.up.arrow.down").foregroundStyle(.green)
            default:
                Color.clear
            }
        }
        .font(.subheadline)
        .frame(width: 22)
        .accessibilityHidden(true)
    }

    private var toegankelijk: String {
        let soort: String
        switch e.k {
        case "goal": soort = "doelpunt"
        case "pen": soort = "doelpunt uit een penalty"
        case "eigen": soort = "eigen doelpunt"
        case "mis": soort = "penalty gemist"
        case "geel": soort = "gele kaart"
        case "rood": soort = "rode kaart"
        case "geelrood": soort = "tweede gele kaart"
        case "wissel": soort = "wissel"
        default: soort = e.k
        }
        var t = "Minuut \(e.t), \(soort), \(e.p)"
        if !e.x.isEmpty { t += e.k == "wissel" ? ", voor \(e.x)" : ", assist \(e.x)" }
        if let stand { t += ", stand \(stand)" }
        return t
    }
}

private struct Kaartje: View {
    let kleur: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(kleur)
            .frame(width: 10, height: 14)
    }
}

private struct OpstellingKaart: View {
    let club: String
    let o: PouleData.Opstelling
    let ev: [PouleData.Gebeurtenis]
    let kant: String

    var body: some View {
        Kaart {
            HStack {
                ClubNaam(club: club, maat: 22).font(.headline)
                Spacer()
                if !o.formatie.isEmpty {
                    Text(o.formatie.map(String.init).joined(separator: "-"))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Text("Basis").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 4)
            ForEach(o.basis) { s in regel(s) }
            if !o.bank.isEmpty {
                Text("Bank").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 8)
                ForEach(o.bank) { s in regel(s) }
            }
        }
    }

    private func regel(_ s: PouleData.Opstelling.Speler) -> some View {
        let k = kenmerken(s.n)
        return HStack(spacing: 8) {
            Text(s.nr)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 24, alignment: .trailing)
            Text(s.n).font(.subheadline)
            if k.goals > 0 {
                Image(systemName: "soccerball").font(.caption)
                if k.goals > 1 { Text("\(k.goals)").font(.caption2.weight(.bold)) }
            }
            if k.rood { Kaartje(kleur: .red) } else if k.geel { Kaartje(kleur: .yellow) }
            Spacer()
            if !k.erin.isEmpty {
                Text("▲ \(k.erin)'").font(.caption.monospacedDigit()).foregroundStyle(.green)
            }
            if !k.eruit.isEmpty {
                Text("▼ \(k.eruit)'").font(.caption.monospacedDigit()).foregroundStyle(.red)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func kenmerken(_ naam: String) -> (goals: Int, geel: Bool, rood: Bool, erin: String, eruit: String) {
        var g = 0
        var geel = false, rood = false
        var erin = "", eruit = ""
        for e in ev where e.s == kant {
            let t = e.t.replacingOccurrences(of: "'", with: "")
            if (e.k == "goal" || e.k == "pen") && zelfdeNaam(e.p, naam) { g += 1 }
            if e.k == "geel" && zelfdeNaam(e.p, naam) { geel = true }
            if (e.k == "rood" || e.k == "geelrood") && zelfdeNaam(e.p, naam) { rood = true }
            if e.k == "wissel" && zelfdeNaam(e.x, naam) { eruit = t }
            if e.k == "wissel" && zelfdeNaam(e.p, naam) { erin = t }
        }
        return (g, geel, rood, erin, eruit)
    }
}

private struct VideoKaart: View {
    let videos: [PouleData.Video]

    var body: some View {
        Kaart {
            Text("Video").font(.headline)
            ForEach(videos) { v in
                if let url = v.url {
                    Link(destination: url) {
                        HStack(spacing: 10) {
                            Image(systemName: "play.circle.fill")
                                .font(.title2)
                                .foregroundStyle(Color.poule)
                            Text(v.label).font(.subheadline.weight(.semibold))
                            Spacer()
                            if !v.duur.isEmpty {
                                Text(v.duur).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("Video's van Eyecons; ze openen in de browser. Eyecons kan vooraf reclame tonen.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
