import Foundation
import Security

/// Stores secrets (the Gemini API key) in the iPhone keychain, never in plain files.
enum Keychain {
    static func set(_ value: String?, for key: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: "fr.recup.app",
                                   kSecAttrAccount as String: key]
        SecItemDelete(base as CFDictionary)
        guard let v = value, !v.isEmpty, let data = v.data(using: .utf8) else { return }
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "fr.recup.app",
                                kSecAttrAccount as String: key,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

enum GeminiError: LocalizedError {
    case noKey, http(Int, String), empty

    var errorDescription: String? {
        switch self {
        case .noKey: return "Ajoute ta clé Gemini dans Réglages › Coach IA."
        case .http(let code, let msg):
            if code == 429 { return "Limite gratuite atteinte pour le moment. Réessaie dans une minute." }
            if code == 503 || code == 500 { return "Les serveurs de Google sont saturés en ce moment (tous les modèles essayés). Réessaie dans quelques minutes." }
            if code == 400 || code == 403 { return "Clé refusée par Google (\(code)). Vérifie-la dans Réglages › Coach IA. \(msg)" }
            return "Erreur Gemini \(code) : \(msg)"
        case .empty: return "Réponse vide de l'IA."
        }
    }
}

/// Minimal client for the Gemini REST API (generateContent with function calling).
final class GeminiClient {
    static let shared = GeminiClient()
    private let base = "https://generativelanguage.googleapis.com/v1beta/"

    var apiKey: String? { Keychain.get("gemini") }
    var hasKey: Bool { !(apiKey ?? "").isEmpty }

    var model: String {
        get { UserDefaults.standard.string(forKey: "geminiModel") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "geminiModel") }
    }

    private func request(_ path: String, body: [String: Any]?, timeout: Double = 180) async throws -> [String: Any] {
        guard let key = apiKey, !key.isEmpty else { throw GeminiError.noKey }
        var req = URLRequest(url: URL(string: base + path)!)
        req.timeoutInterval = timeout
        req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        if let body = body {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard code == 200 else {
            let msg = ((json["error"] as? [String: Any])?["message"] as? String) ?? ""
            throw GeminiError.http(code, String(msg.prefix(160)))
        }
        return json
    }

    /// Other models to try when the main one is saturated (503) or over quota (429)
    var fallbacks: [String] {
        get { UserDefaults.standard.stringArray(forKey: "geminiFallbacks") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "geminiFallbacks") }
    }

    /// Picks the newest "Flash" text model available for this key (model names change often),
    /// and remembers a few others (older Flash, then Flash-Lite) as backups.
    func pickModel() async throws -> String {
        let json = try await request("models?pageSize=200", body: nil)
        let models = (json["models"] as? [[String: Any]]) ?? []
        let banned = ["image", "tts", "audio", "live", "embedding", "native", "exp", "vision", "robotics", "computer"]
        var candidates: [(name: String, version: Double, preview: Bool, lite: Bool)] = []
        for m in models {
            guard let name = m["name"] as? String,
                  let methods = m["supportedGenerationMethods"] as? [String], methods.contains("generateContent") else { continue }
            let lower = name.lowercased()
            guard lower.contains("gemini"), lower.contains("flash"), !banned.contains(where: { lower.contains($0) }) else { continue }
            let digits = lower.replacingOccurrences(of: "models/gemini-", with: "").split(separator: "-").first ?? ""
            candidates.append((name, Double(digits) ?? 0, lower.contains("preview"), lower.contains("lite")))
        }
        candidates.sort { a, b in
            if a.lite != b.lite { return !a.lite }
            if a.version != b.version { return a.version > b.version }
            return !a.preview && b.preview
        }
        guard let best = candidates.first?.name else { throw GeminiError.empty }
        model = best
        fallbacks = Array(candidates.dropFirst().map { $0.name }.prefix(5))
        return best
    }

    /// One generateContent call. Retries when Google is overloaded, then switches to a backup model.
    /// Returns the candidate's content object (kept raw so it can be sent back as is).
    func generate(system: String, contents: [[String: Any]], tools: [[String: Any]]? = nil, temperature: Double = 0.6) async throws -> [String: Any] {
        if model.isEmpty || fallbacks.isEmpty { _ = try await pickModel() }
        var body: [String: Any] = [
            "systemInstruction": ["parts": [["text": system]]],
            "contents": contents,
            "generationConfig": ["temperature": temperature],
        ]
        if let tools = tools { body["tools"] = tools }

        let list = [model] + fallbacks.filter { $0 != model }
        var lastError: Error = GeminiError.empty
        for (i, m) in list.prefix(4).enumerated() {
            let attempts = i == 0 ? 3 : 2
            var attempt = 0
            while attempt < attempts {
                do {
                    let json = try await request("\(m):generateContent", body: body)
                    guard let cands = json["candidates"] as? [[String: Any]],
                          let content = cands.first?["content"] as? [String: Any] else { throw GeminiError.empty }
                    return content
                } catch let e as URLError where e.code == .timedOut || e.code == .networkConnectionLost {
                    // slow answer or network drop: one more try, then the next model
                    lastError = e
                    attempt += 1
                    if attempt < attempts { try? await Task.sleep(nanoseconds: 2_000_000_000) }
                } catch GeminiError.http(let code, let msg) {
                    lastError = GeminiError.http(code, msg)
                    if code == 404 { break }                                  // model gone: next one
                    guard code == 503 || code == 500 || code == 429 else { throw lastError }
                    attempt += 1
                    if attempt < attempts {
                        let wait: [UInt64] = [2, 5, 8]
                        try? await Task.sleep(nanoseconds: wait[min(attempt - 1, 2)] * 1_000_000_000)
                    }
                }
            }
        }
        if let ge = lastError as? GeminiError, case .http(404, _) = ge { model = "" }
        throw lastError
    }

    /// Fast path for quick answers (meal photo, programs): smallest thinking, JSON out, short timeout, no long waits
    func generateFast(system: String, contents: [[String: Any]], json: Bool = true) async throws -> [String: Any] {
        if model.isEmpty || fallbacks.isEmpty { _ = try await pickModel() }
        let list = [model] + fallbacks.filter { $0 != model }
        var lastError: Error = GeminiError.empty
        for m in list.prefix(3) {
            let lower = m.lowercased()
            var cfg: [String: Any] = ["temperature": 0.2]
            if json { cfg["responseMimeType"] = "application/json" }
            if lower.contains("2.5") { cfg["thinkingConfig"] = ["thinkingBudget": 0] }
            else if lower.contains("gemini-3") { cfg["thinkingConfig"] = ["thinkingLevel": lower.contains("pro") ? "low" : "minimal"] }
            for withThinking in [true, false] {
                var c = cfg
                if !withThinking { c.removeValue(forKey: "thinkingConfig") }
                let body: [String: Any] = ["systemInstruction": ["parts": [["text": system]]], "contents": contents, "generationConfig": c]
                do {
                    let json = try await request("\(m):generateContent", body: body, timeout: 30)
                    guard let cands = json["candidates"] as? [[String: Any]], let content = cands.first?["content"] as? [String: Any] else { throw GeminiError.empty }
                    return content
                } catch GeminiError.http(let code, let msg) {
                    lastError = GeminiError.http(code, msg)
                    if code == 400 && withThinking && c["thinkingConfig"] != nil { continue }   // this model refuses the setting: try without
                    break
                } catch {
                    lastError = error
                    break
                }
            }
        }
        throw lastError
    }

    /// Opens the connection and picks the model ahead of time, so the first real call is quick
    func warmUp() async {
        if model.isEmpty || fallbacks.isEmpty { _ = try? await pickModel() }
        else { _ = try? await request("models?pageSize=1", body: nil, timeout: 10) }
    }

    static func text(of content: [String: Any]) -> String {
        let parts = content["parts"] as? [[String: Any]] ?? []
        return parts.filter { ($0["thought"] as? Bool) != true }.compactMap { $0["text"] as? String }.joined()
    }

    static func functionCalls(of content: [String: Any]) -> [(name: String, args: [String: Any])] {
        let parts = content["parts"] as? [[String: Any]] ?? []
        return parts.compactMap { p in
            guard let fc = p["functionCall"] as? [String: Any], let name = fc["name"] as? String else { return nil }
            return (name, fc["args"] as? [String: Any] ?? [:])
        }
    }
}
