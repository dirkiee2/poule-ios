import Foundation

/// Woordfilter voor opmerkingen en bijnamen: alleen duidelijke scheldwoorden (Nederlands en Engels), alleen hele woorden.
/// Hoofdletters en accenten maken niet uit. Dezelfde lijst en werking als `public/woordfilter.js` in de webapp.
enum Woordfilter {
    static let lijst: [String] = [
        // ziektes als scheldwoord
        "kanker", "kankerlijer", "kankerhoer", "kankerzooi", "kankerzak", "kankerhond", "tering", "teringlijer", "teringlul", "tyfus", "tyfuslijer",
        // beledigingen en seksuele scheldwoorden
        "klootzak", "klootzakken", "lul", "lulhannes", "hoer", "hoeren", "rothoer", "kuthoer", "kutwijf", "kutwijven", "kutzak", "kut", "slet", "sletten",
        // discriminerende woorden
        "neger", "negers", "nikker", "nikkers", "nigger", "niggers", "nigga", "faggot", "faggots", "retard", "retarded",
        // Engels
        "fuck", "fucker", "fucking", "motherfucker", "bitch", "bitches", "cunt", "cunts", "asshole", "assholes", "whore", "slut", "dickhead", "wanker", "twat",
    ]
    private static let set = Set(lijst)

    /// Zonder accenten (NFD, losse accenttekens weg) en in kleine letters.
    private static func kaal(_ s: String) -> String {
        let zonder = s.decomposedStringWithCanonicalMapping.unicodeScalars.filter { !(0x300...0x36F).contains($0.value) }
        var t = String.UnicodeScalarView()
        t.append(contentsOf: zonder)
        return String(t).lowercased()
    }

    /// Staat er een scheldwoord (als heel woord) in de tekst?
    static func bevat(_ t: String) -> Bool {
        var woord = ""
        for s in kaal(t).unicodeScalars {
            if s.value >= 97 && s.value <= 122 {
                woord.unicodeScalars.append(s)
            } else {
                if set.contains(woord) { return true }
                woord = ""
            }
        }
        return set.contains(woord)
    }

    private static func isLetter(_ s: Unicode.Scalar) -> Bool {
        switch s.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .nonspacingMark: return true
        default: return false
        }
    }

    /// Houdt de eerste letter van elk scheldwoord en maakt van de rest sterretjes.
    static func maskeer(_ t: String) -> String {
        var uit = ""
        var woord = String.UnicodeScalarView()
        func sluit() {
            guard !woord.isEmpty else { return }
            let w = String(woord)
            if set.contains(kaal(w)), let eerste = w.first {
                uit.append(eerste)
                uit.append(String(repeating: "*", count: w.count - 1))
            } else {
                uit.append(w)
            }
            woord = String.UnicodeScalarView()
        }
        for s in t.unicodeScalars {
            if isLetter(s) {
                woord.append(s)
            } else {
                sluit()
                uit.unicodeScalars.append(s)
            }
        }
        sluit()
        return uit
    }
}
