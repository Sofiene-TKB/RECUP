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
    /// Gemini or Groq: some AI is available
    var anyKey: Bool { hasKey || GroqClient.shared.hasKey }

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
        if GroqClient.shared.hasKey {
            if let r = try? await GroqClient.shared.generate(system: system, contents: contents, tools: tools, temperature: temperature, json: false) { return r }
            if !hasKey { return try await GroqClient.shared.generate(system: system, contents: contents, tools: tools, temperature: temperature, json: false) }
        }
        if model.isEmpty || fallbacks.isEmpty { _ = try await pickModel() }
        var body: [String: Any] = [
            "systemInstruction": ["parts": [["text": system]]],
            "contents": contents,
            "generationConfig": GeminiClient.speedConfig(model, temperature: temperature),
        ]
        if let tools = tools { body["tools"] = tools }

        let list = [model] + fallbacks.filter { $0 != model }
        var lastError: Error = GeminiError.empty
        for (i, m) in list.prefix(4).enumerated() {
            body["generationConfig"] = GeminiClient.speedConfig(m, temperature: temperature)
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
                    if code == 400, var gc = body["generationConfig"] as? [String: Any], gc["thinkingConfig"] != nil {
                        gc.removeValue(forKey: "thinkingConfig"); body["generationConfig"] = gc; continue
                    }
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
        if GroqClient.shared.hasKey {
            if let r = try? await GroqClient.shared.generate(system: system, contents: contents, tools: nil, temperature: 0.2, json: json) { return r }
            if !hasKey { return try await GroqClient.shared.generate(system: system, contents: contents, tools: nil, temperature: 0.2, json: json) }
        }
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

    /// The quickest settings for a model: the least "thinking" it allows
    static func speedConfig(_ m: String, temperature: Double) -> [String: Any] {
        let lower = m.lowercased()
        var cfg: [String: Any] = ["temperature": temperature]
        if lower.contains("2.5") { cfg["thinkingConfig"] = ["thinkingBudget": lower.contains("pro") ? 128 : 0] }
        else if lower.contains("gemini-3") { cfg["thinkingConfig"] = ["thinkingLevel": lower.contains("pro") ? "low" : "minimal"] }
        return cfg
    }

    /// Opens the connection and picks the model ahead of time, so the first real call is quick
    func warmUp() async {
        if GroqClient.shared.hasKey { await GroqClient.shared.warmUp(); return }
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


// MARK: - Groq: the fastest free AI (hundreds of words per second). Same message format as Gemini, translated on the fly.

final class GroqClient {
    static let shared = GroqClient()
    private let base = "https://api.groq.com/openai/v1/"
    var apiKey: String? { Keychain.get("groq") }
    var hasKey: Bool { !(apiKey ?? "").isEmpty }
    private var textModel: String {
        get { UserDefaults.standard.string(forKey: "groqText") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "groqText") }
    }
    private var visionModel: String {
        get { UserDefaults.standard.string(forKey: "groqVision") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "groqVision") }
    }
    var modelsText: String { [textModel, visionModel].filter { !$0.isEmpty }.joined(separator: " · ") }

    private func call(_ path: String, body: [String: Any]?, timeout: Double = 40) async throws -> [String: Any] {
        guard let key = apiKey, !key.isEmpty else { throw GeminiError.noKey }
        var req = URLRequest(url: URL(string: base + path)!)
        req.timeoutInterval = timeout
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        if let body {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard code == 200 else {
            let msg = ((json["error"] as? [String: Any])?["message"] as? String) ?? ""
            throw GeminiError.http(code, "Groq : " + String(msg.prefix(160)))
        }
        return json
    }

    /// Chooses the best text model (with tools) and the vision model available to this key
    @discardableResult
    func pickModels() async throws -> String {
        let json = try await call("models", body: nil)
        let ids = ((json["data"] as? [[String: Any]]) ?? []).compactMap { $0["id"] as? String }
        let lower = ids.map { $0.lowercased() }
        func first(_ keys: [String]) -> String? {
            for k in keys { if let i = lower.firstIndex(where: { $0.contains(k) }) { return ids[i] } }
            return nil
        }
        textModel = first(["gpt-oss-120b", "llama-3.3-70b", "kimi-k2", "qwen3-32b", "gpt-oss-20b", "llama"]) ?? ""
        visionModel = first(["llama-4-maverick", "llama-4-scout", "vision"]) ?? ""
        guard !textModel.isEmpty else { throw GeminiError.empty }
        return modelsText
    }

    func warmUp() async { if textModel.isEmpty { _ = try? await pickModels() } else { _ = try? await call("models", body: nil, timeout: 8) } }

    private static func lowerTypes(_ v: Any) -> Any {
        if var d = v as? [String: Any] {
            for (k, x) in d { d[k] = (k == "type" ? ((x as? String)?.lowercased() ?? x) : lowerTypes(x)) }
            return d
        }
        if let a = v as? [Any] { return a.map { lowerTypes($0) } }
        return v
    }

    /// Gemini-style contents in, Gemini-style content out
    func generate(system: String, contents: [[String: Any]], tools: [[String: Any]]?, temperature: Double, json: Bool) async throws -> [String: Any] {
        if textModel.isEmpty { try await pickModels() }
        var msgs: [[String: Any]] = [["role": "system", "content": system]]
        var hasImage = false
        var pending: [(name: String, id: String)] = []
        for (mi, c) in contents.enumerated() {
            let role = (c["role"] as? String) ?? "user"
            let parts = (c["parts"] as? [[String: Any]]) ?? []
            if role == "model" {
                var text = ""
                var calls: [[String: Any]] = []
                for (pi, p) in parts.enumerated() {
                    if p["thought"] as? Bool == true { continue }
                    if let t = p["text"] as? String { text += t }
                    if let fc = p["functionCall"] as? [String: Any], let name = fc["name"] as? String {
                        let id = "call_\(mi)_\(pi)"
                        let args = (try? JSONSerialization.data(withJSONObject: fc["args"] ?? [:])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
                        calls.append(["id": id, "type": "function", "function": ["name": name, "arguments": args]])
                        pending.append((name, id))
                    }
                }
                var m: [String: Any] = ["role": "assistant", "content": text]
                if !calls.isEmpty { m["tool_calls"] = calls }
                msgs.append(m)
            } else {
                var items: [[String: Any]] = []
                for p in parts {
                    if let fr = p["functionResponse"] as? [String: Any], let name = fr["name"] as? String {
                        let idx = pending.firstIndex { $0.name == name }
                        let id = idx.map { pending[$0].id } ?? "call_x"
                        if let i = idx { pending.remove(at: i) }
                        let content = (try? JSONSerialization.data(withJSONObject: fr["response"] ?? [:])).flatMap { String(data: $0, encoding: .utf8) } ?? ""
                        msgs.append(["role": "tool", "tool_call_id": id, "content": content])
                    } else if let t = p["text"] as? String {
                        items.append(["type": "text", "text": t])
                    } else if let img = p["inline_data"] as? [String: Any], let d = img["data"] as? String {
                        hasImage = true
                        items.append(["type": "image_url", "image_url": ["url": "data:\((img["mime_type"] as? String) ?? "image/jpeg");base64,\(d)"]])
                    }
                }
                if !items.isEmpty {
                    if items.count == 1, let t = items[0]["text"] as? String { msgs.append(["role": "user", "content": t]) }
                    else { msgs.append(["role": "user", "content": items]) }
                }
            }
        }
        let model = hasImage && !visionModel.isEmpty ? visionModel : textModel
        var body: [String: Any] = ["model": model, "messages": msgs, "temperature": temperature]
        if json { body["response_format"] = ["type": "json_object"] }
        if let tools, !hasImage {
            let fns = tools.flatMap { ($0["functionDeclarations"] as? [[String: Any]]) ?? [] }
            body["tools"] = fns.map { ["type": "function", "function": GroqClient.lowerTypes($0)] }
        }
        if model.lowercased().contains("gpt-oss") { body["reasoning_effort"] = "low" }
        let r = try await call("chat/completions", body: body)
        guard let msg = ((r["choices"] as? [[String: Any]])?.first?["message"]) as? [String: Any] else { throw GeminiError.empty }
        var parts: [[String: Any]] = []
        if let t = msg["content"] as? String, !t.isEmpty { parts.append(["text": t]) }
        for tc in (msg["tool_calls"] as? [[String: Any]]) ?? [] {
            guard let f = tc["function"] as? [String: Any], let name = f["name"] as? String else { continue }
            let args = (f["arguments"] as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } ?? [:]
            parts.append(["functionCall": ["name": name, "args": args]])
        }
        if parts.isEmpty { throw GeminiError.empty }
        return ["role": "model", "parts": parts]
    }
}
