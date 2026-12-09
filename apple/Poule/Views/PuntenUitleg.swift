import SwiftUI

/// Korte, rustige puntenuitleg onderin de rondekop: één knop naar alle regels, plus een duidelijke melding bij live punten.
struct PuntenLegenda: View {
    let live: Bool
    let wvdd: Bool
    @State private var toon = false

    /// Eerste keer dat de uitleg te zien was (`poule.legend0`).
    static func vers(nu: Date = .now) -> Bool {
        let d = UserDefaults.standard
        var t = d.double(forKey: "pouleLegenda0")
        if t == 0 {
            t = nu.timeIntervalSince1970
            d.set(t, forKey: "pouleLegenda0")
        }
        return nu.timeIntervalSince1970 - t < 14 * 86400
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if live {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    VasteBol(tekst: "5", niveau: .goed, live: true)
                    Text("Gestippelde punten zijn voorlopig (live) en tellen pas als de uitslag bevestigd is.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button {
                toon = true
            } label: {
                Label("Uitleg punten", systemImage: "info.circle")
                    .font(.footnote.weight(.semibold))
            }
            .buttonStyle(.borderless)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 2)
        .sheet(isPresented: $toon) {
            PuntenUitlegVenster()
                .presentationDetents([.medium, .large])
        }
    }
}

/// Regels naast elkaar die netjes doorlopen op een nieuwe regel.
struct FlowRegels: Layout {
    var ruimte: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        plaats(subviews, breedte: proposal.width ?? .infinity).maat
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = plaats(subviews, breedte: bounds.width)
        for (i, p) in r.punten.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: .unspecified)
        }
    }

    private func plaats(_ subviews: Subviews, breedte: CGFloat) -> (punten: [CGPoint], maat: CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, regel: CGFloat = 0, maxX: CGFloat = 0
        var punten: [CGPoint] = []
        for s in subviews {
            var m = s.sizeThatFits(.unspecified)
            if m.width > breedte { m = s.sizeThatFits(ProposedViewSize(width: breedte, height: nil)) }
            if x > 0 && x + m.width > breedte {
                x = 0
                y += regel + 6
                regel = 0
            }
            punten.append(CGPoint(x: x, y: y))
            x += m.width + ruimte
            maxX = max(maxX, x - ruimte)
            regel = max(regel, m.height)
        }
        return (punten, CGSize(width: maxX, height: y + regel))
    }
}

/// Puntenbolletje met een vast getal, in dezelfde kleuren als `PuntenBol`.
struct VasteBol: View {
    let tekst: String
    let niveau: PouleKern.Uitkomst.Niveau
    var live = false

    var body: some View {
        let kleur: Color = switch niveau {
        case .exact: PuntenBol.goud
        case .goed: .green
        case .iets: .blue
        case .niets: .gray
        }
        let exact = niveau == .exact && !live
        Text(tekst)
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(exact ? Color(red: 0.23, green: 0.16, blue: 0) : niveau == .niets ? Color.secondary : kleur)
            .frame(minWidth: 26)
            .padding(.vertical, 2)
            .background(exact ? kleur : kleur.opacity(0.16), in: .capsule)
            .overlay {
                if live { Capsule().strokeBorder(kleur.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 2])) }
            }
            .accessibilityHidden(true)
    }
}

/// De hele puntentelling (`rulesBlock` in de webapp), als venster.
struct PuntenUitlegVenster: View {
    @Environment(\.dismiss) private var dismiss

    private let wedstrijd: [(String, String, String)] = [
        ("Exacte uitslag", "10", "12"),
        ("Gelijkspel goed (andere stand)", "7", "8"),
        ("Winnaar + goals van één ploeg", "7", "8"),
        ("Alleen winnaar goed", "5", "6"),
        ("Alleen goals thuis- of uitploeg goed", "2", "2"),
        ("Eerste doelpuntenmaker goed (per ploeg)", "–", "+4"),
        ("Ploeg scoort niet en geen doelpuntenmaker voorspeld (per ploeg)", "–", "+4"),
    ]

    private let extra: [(String, String)] = [
        ("Kampioen goed", "30"),
        ("Eindpositie goed (plek 2–18)", "10"),
        ("Eén plek ernaast", "6"),
        ("Twee plekken ernaast", "2"),
        ("Topscorer Tweede Divisie goed", "30"),
    ]

    var body: some View {
        PouleStapel {
            List {
                Section {
                    ForEach(wedstrijd, id: \.0) { r in
                        HStack(alignment: .firstTextBaseline) {
                            Text(r.0)
                            Spacer(minLength: 8)
                            Text(r.1).frame(width: 44, alignment: .trailing)
                            Text(r.2).frame(width: 44, alignment: .trailing)
                        }
                        .font(.subheadline.monospacedDigit())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(r.0): normaal \(r.1), Wedstrijd van de Dag \(r.2)")
                    }
                } header: {
                    HStack {
                        Text("Wedstrijd")
                        Spacer()
                        Text("Normaal").frame(width: 56, alignment: .trailing)
                        Text("WvdD").frame(width: 44, alignment: .trailing)
                    }
                }
                Section("Extra (einde seizoen)") {
                    ForEach(extra, id: \.0) { r in
                        HStack {
                            Text(r.0)
                            Spacer()
                            Text(r.1).monospacedDigit()
                        }
                        .font(.subheadline)
                    }
                }
                Section {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        VasteBol(tekst: "10", niveau: .exact)
                        Text("Goud betekent exact: de juiste uitslag, en bij de Wedstrijd van de Dag ook beide eerste doelpuntenmakers goed.")
                    }
                    Text("Is het eerste doelpunt van een ploeg een eigen doelpunt van de tegenstander, dan is *Eigen doelpunt* (onderaan de keuzelijst) de goede eerste doelpuntenmaker voor die ploeg, wie het ook maakte.")
                    Text("Een wedstrijd gaat op slot bij de aftrap (standaard \(Tijd.standaardAftrap) als er geen tijd bekend is). Voorspellingen van anderen zie je pas na de aftrap.")
                    Text("In de superronde (laatste speelronde) is elke wedstrijd een Wedstrijd van de Dag.")
                    Text("Wie in een ronde de meeste punten haalt, krijgt een medaille (zodra alle uitslagen van die ronde zijn ingevuld). Bij gelijke punten in het klassement gaat wie meer medailles heeft voor.")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .navigationTitle("Puntentelling")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Klaar") { dismiss() }
                }
            }
        }
    }
}
