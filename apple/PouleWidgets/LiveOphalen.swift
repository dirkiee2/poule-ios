import Foundation

/// Haalt voor de live-widget de stand op uit de database (`season/live-fs`, alleen lezen), zodat de widget
/// ook tijdens een wedstrijd klopt als de app dicht is. Gebruikt het account van de deelnemer (verversbewijs uit
/// `WidgetToegang`, gezet door de app); zonder dat, of zonder verbinding, blijft de momentopname van de app staan.
enum LiveOphalen {
    static func vernieuw(_ m: WidgetMoment) async -> WidgetMoment {
        guard var w = m.wedstrijd, w.st < 4 else { return m }
        let nu = Date.now
        // alleen rond de wedstrijd (vanaf de aftrap tot 4 uur later)
        guard w.aftrap <= nu.addingTimeInterval(2 * 60), w.aftrap > nu.addingTimeInterval(-4 * 3600),
              let t = GedeeldeOpslag.lees(WidgetToegang.self, GedeeldeOpslag.toegangSleutel),
              let id = await idToken(t),
              let f = await liveFs(t, id: id, wedstrijd: w.id) else { return m }
        let oud = w.s
        if let score = f.score { w.s = score }
        w.st = max(w.st, f.st)
        w.stage = f.stage
        w.dd = f.dd
        // punten rekent alleen de app (met de puntentelling van de poule); bij een andere stand weglaten
        if w.s != oud { w.p = nil }
        var uit = m
        uit.wedstrijd = w
        return uit
    }

    private struct Antwoord: Decodable { let id_token: String }

    /// Inlogbewijs (1 uur geldig) via het verversbewijs van Firebase.
    private static func idToken(_ t: WidgetToegang) async -> String? {
        guard let url = URL(string: "https://securetoken.googleapis.com/v1/token?key=\(t.sleutel)") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue(t.bundel, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        var tekens = CharacterSet.alphanumerics
        tekens.insert(charactersIn: "-._~")
        let ververs = t.ververs.addingPercentEncoding(withAllowedCharacters: tekens) ?? ""
        req.httpBody = Data("grant_type=refresh_token&refresh_token=\(ververs)".utf8)
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return (try? JSONDecoder().decode(Antwoord.self, from: data))?.id_token
    }

    struct Stand { let score: String?; let st: Int; let stage: Int; let dd: Double }

    /// `season/live-fs` → `m.<wedstrijd>`: score, st, stage, dd (REST-opmaak van Firestore).
    private static func liveFs(_ t: WidgetToegang, id: String, wedstrijd: String) async -> Stand? {
        guard let url = URL(string: "https://firestore.googleapis.com/v1/projects/\(t.project)/databases/(default)/documents/season/live-fs")
        else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("Bearer " + id, forHTTPHeaderField: "Authorization")
        req.setValue(t.bundel, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let doc = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let velden = doc["fields"] as? [String: Any],
              let m = kaart(velden["m"]),
              let x = kaart(m[wedstrijd]) else { return nil }
        let st = getal(x["st"]).map { Int($0) } ?? 0
        guard st >= 2 else { return nil }
        let score = (x["score"] as? [String: Any])?["stringValue"] as? String
        return Stand(score: score, st: st, stage: Int(getal(x["stage"]) ?? 0), dd: getal(x["dd"]) ?? 0)
    }

    private static func kaart(_ v: Any?) -> [String: Any]? {
        ((v as? [String: Any])?["mapValue"] as? [String: Any])?["fields"] as? [String: Any]
    }

    private static func getal(_ v: Any?) -> Double? {
        guard let d = v as? [String: Any] else { return nil }
        if let s = d["integerValue"] as? String { return Double(s) }
        if let n = d["integerValue"] as? NSNumber { return n.doubleValue }
        if let n = d["doubleValue"] as? NSNumber { return n.doubleValue }
        return nil
    }
}
