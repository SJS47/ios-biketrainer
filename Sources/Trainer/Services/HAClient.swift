import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum HAError: LocalizedError {
    case noURL, badURL, noToken, unreachable(String), unauthorized, server(Int, String), missingService
    case notSaved(String), notUploaded(String)

    var errorDescription: String? {
        switch self {
        case .noURL: return "Keine Home-Assistant-Adresse. Trag sie in den Einstellungen ein."
        case .badURL: return "Die Home-Assistant-Adresse ist ungültig."
        case .noToken: return "Kein Zugriffstoken hinterlegt. Trag ihn in den Einstellungen ein."
        case .unreachable(let why): return "Home Assistant ist nicht erreichbar (\(why))."
        case .unauthorized: return "Home Assistant lehnt den Zugriffstoken ab."
        case .server(let code, let text): return "Home Assistant meldet Fehler \(code): \(text)"
        case .missingService: return "Dienst pyscript.trainer_upload fehlt. Ist die Datei in /config/pyscript/ abgelegt?"
        case .notSaved(let why): return why.isEmpty ? "Die Datei wurde nicht gespeichert." : why
        case .notUploaded(let why): return why.isEmpty ? "In Home Assistant gespeichert, aber nicht zu Garmin hochgeladen." : why
        }
    }
}

/// Spricht mit dem Pyscript-Dienst `trainer_upload` auf dem Raspberry Pi – derselbe Aufruf wie in der Web-App.
struct HAClient {
    var baseURL: String
    var token: String
    var session: URLSession = .shared

    struct UploadResult {
        var duplicate: Bool
        var path: String?
    }

    static func normalize(_ raw: String) -> String {
        var u = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while u.hasSuffix("/") { u.removeLast() }
        if !u.isEmpty && !u.contains("://") { u = "https://" + u }
        return u
    }

    private func request(_ path: String, method: String = "GET", body: Data? = nil, timeout: TimeInterval = 20) throws -> URLRequest {
        let base = Self.normalize(baseURL)
        guard !base.isEmpty else { throw HAError.noURL }
        guard !token.isEmpty else { throw HAError.noToken }
        guard let url = URL(string: base + path) else { throw HAError.badURL }
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        return req
    }

    private func send(_ req: URLRequest) async throws -> (Data, Int) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw HAError.unreachable(error.localizedDescription)
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw HAError.unauthorized }
        return (data, code)
    }

    /// Lädt eine FIT-Datei hoch. Wirft einen Fehler, wenn sie nicht bei Garmin angekommen ist.
    func upload(fit: Data, name: String) async throws -> UploadResult {
        let payload: [String: Any] = ["fit_base64": fit.base64EncodedString(), "filename": name, "upload": true]
        let body = try JSONSerialization.data(withJSONObject: payload)
        let req = try request("/api/services/pyscript/trainer_upload?return_response", method: "POST", body: body, timeout: 90)
        let (data, code) = try await send(req)
        guard (200..<300).contains(code) else {
            let text = String(decoding: data.prefix(240), as: UTF8.self)
            if text.lowercased().contains("not found") { throw HAError.missingService }
            throw HAError.server(code, text)
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let r = json?["service_response"] as? [String: Any] ?? [:]
        let err = r["error"] as? String ?? ""
        guard r["saved"] as? Bool == true else { throw HAError.notSaved(err) }
        guard r["uploaded"] as? Bool == true else { throw HAError.notUploaded(err) }
        return UploadResult(duplicate: r["duplicate"] as? Bool == true, path: r["path"] as? String)
    }

    /// Prüft Erreichbarkeit, Token und ob beide Dienste vorhanden sind.
    func test() async throws -> String {
        let (data, code) = try await send(try request("/api/services"))
        guard (200..<300).contains(code) else { throw HAError.server(code, String(decoding: data.prefix(240), as: UTF8.self)) }
        let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] ?? []
        func has(_ domain: String, _ service: String) -> Bool {
            list.contains { ($0["domain"] as? String) == domain && (($0["services"] as? [String: Any])?[service] != nil) }
        }
        let py = has("pyscript", "trainer_upload"), gc = has("garmin_connect", "upload_activity")
        if py && gc { return "Alles bereit: Home Assistant, Trainer-Dienst und Garmin Connect gefunden." }
        let missing = [py ? nil : "Dienst pyscript.trainer_upload fehlt.", gc ? nil : "Garmin-Connect-Integration fehlt."].compactMap { $0 }
        throw HAError.notUploaded(missing.joined(separator: " "))
    }
}
