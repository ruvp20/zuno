import AppKit
import FoundationModels
import Security

enum IntelligenceMode: String, CaseIterable {
    case offline = "Offline only"
    case first = "Offline first"
    case maximum = "Maximum capability"

    static var current: Self {
        Self(rawValue: UserDefaults.standard.string(forKey: "intelligenceMode") ?? "") ?? .first
    }

    func permits(_ provider: Provider) -> Bool {
        provider != .rules && (self != .offline || provider == .apple)
    }
}

enum Provider: String, CaseIterable {
    case rules = "Commands only"
    case apple = "Apple Intelligence"
    case ollama = "Ollama"
    case compatible = "OpenAI-compatible API"

    static var selected: Provider {
        Provider(rawValue: UserDefaults.standard.string(forKey: "provider") ?? "") ?? .apple
    }

    static var appleStatus: String {
        switch SystemLanguageModel.default.availability {
        case .available: return "Apple’s on-device model is ready."
        case .unavailable(.appleIntelligenceNotEnabled): return "Turn on Apple Intelligence in System Settings to use the on-device model."
        case .unavailable(.modelNotReady): return "Apple’s model is still preparing. Try again after the download finishes."
        default: return "Apple’s on-device model is unavailable on this Mac."
        }
    }

    func answer(_ prompt: String) async throws -> String {
        guard IntelligenceMode.current.permits(self) else { throw Failure("Choose an available answer provider in Intelligence.") }
        let instructions = "Answer briefly in plain text. You can only answer questions. You cannot take actions or inspect this Mac. Never claim to have done so."
        switch self {
        case .rules:
            throw Failure("Choose a model in Settings to ask questions. Try “open Safari” for a local command.")
        case .apple:
            guard SystemLanguageModel.default.isAvailable else { throw Failure(Self.appleStatus) }
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(to: prompt, options: GenerationOptions(maximumResponseTokens: 600))
            return response.content
        case .ollama:
            let model = UserDefaults.standard.string(forKey: "model") ?? ""
            guard !model.trimmingCharacters(in: .whitespaces).isEmpty else {
                throw Failure("Enter an installed Ollama model in Settings.")
            }
            let profile = ProviderProfile(service: .ollama, base: Service.ollama.base, model: model, version: "")
            return try await LocalChat().answer(profile: profile, instructions: instructions, prompt: prompt)
        case .compatible:
            return try await compatibleAnswer(prompt, instructions: instructions)
        }
    }

    func compatibleAnswer(_ prompt: String, instructions: String, jpeg: Data? = nil) async throws -> String {
        guard IntelligenceMode.current.permits(.compatible) else { throw Failure("External AI is disabled in Offline only mode.") }
        let profile = ProviderProfile.current
        guard let endpoint = profile.endpoint, !profile.model.isEmpty else {
            throw Failure("Set the API base URL and model ID in Intelligence settings.")
        }
        return try await LocalChat().answer(profile: profile, instructions: instructions, prompt: prompt,
                                            key: APIConfiguration.key(for: endpoint), jpeg: jpeg)
    }
}

enum APIConfiguration {
    static func endpoint(_ base: String) -> URL? {
        guard let parts = URLComponents(string: base), let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              parts.scheme == "https" || (parts.scheme == "http" && ["localhost", "127.0.0.1", "[::1]"].contains(host)),
              let url = parts.url else { return nil }
        return url.appendingPathComponent("chat").appendingPathComponent("completions")
    }

    private static func query(_ endpoint: URL) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.ruvp20.ion.provider",
         kSecAttrAccount as String: endpoint.absoluteString]
    }

    static func key(for endpoint: URL) throws -> String? {
        var request = query(endpoint)
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw Failure("Could not read the API key from Keychain.") }
        return String(data: data, encoding: .utf8)
    }

    static func store(_ key: String, for endpoint: URL) throws {
        let request = query(endpoint)
        let status: OSStatus
        if key.isEmpty {
            status = SecItemDelete(request as CFDictionary)
            if status == errSecItemNotFound { return }
        } else {
            let fields = [kSecValueData as String: Data(key.utf8)]
            let update = SecItemUpdate(request as CFDictionary, fields as CFDictionary)
            status = update == errSecItemNotFound
                ? SecItemAdd(request.merging(fields) { _, value in value } as CFDictionary, nil) : update
        }
        guard status == errSecSuccess else { throw Failure("Could not update the API key in Keychain.") }
    }
}

struct AIWindowProposal: Decodable {
    let action: String
    let app: String
    let reply: String?

    static func decode(_ text: String) throws -> Self {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let unwrapped = raw.replacingOccurrences(of: #"(?s)^```(?:json)?\s+(.*?)\s*```$"#,
                                                  with: "$1", options: .regularExpression)
        let data = Data(unwrapped.utf8)
        guard data.count <= 16384,
              let fields = try? JSONSerialization.jsonObject(with: data) as? [String: String],
              Set(fields.keys) == ["action", "app", "reply"],
              let action = fields["action"], let app = fields["app"], let reply = fields["reply"],
              action == "none" ? (app.isEmpty && !reply.isEmpty) :
                  (["open", "minimize", "restore"].contains(action) && SpokenNames.valid(app) && reply.isEmpty)
        else { throw Failure("The model returned an invalid app suggestion.") }
        do { return try JSONDecoder().decode(Self.self, from: data) }
        catch { throw Failure("The provider returned an unreadable response. Try again or turn off Suggest app actions.") }
    }

    func answer() throws -> String {
        guard let reply = reply?.trimmingCharacters(in: .whitespacesAndNewlines), !reply.isEmpty else {
            throw Failure("The provider returned no answer.")
        }
        return reply
    }

    func validated(using catalog: Catalog) async throws -> Step? {
        if action == "none" { return nil }
        guard ["open", "minimize", "restore"].contains(action), SpokenNames.valid(app) else {
            throw Failure("The model did not propose a supported app action.")
        }
        let target = try await catalog.app(app)
        if action == "open" { return .open(target) }
        return .minimize(target, minimized: action == "minimize")
    }
}

// Swift adaptation of Clover's OpenAI-compatible messages and whole-response path.
final class LocalChat: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func models(profile: ProviderProfile, key: String?) async throws -> [String] {
        guard IntelligenceMode.current.permits(.compatible), let url = profile.modelsURL else {
            throw Failure("Check your intelligence mode and endpoint.")
        }
        let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url, timeoutInterval: 10)
        profile.authorize(&request, key: key)
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let body = try JSONSerialization.jsonObject(with: data) as? [String:Any],
              let rows = body["data"] as? [[String:Any]] else {
            throw Failure("Model discovery failed. Check your key or enter a model ID manually.")
        }
        return rows.compactMap { $0["id"] as? String }.filter { !$0.isEmpty && $0.count <= 256 }.sorted()
    }

    func answer(profile: ProviderProfile, instructions: String, prompt: String,
                key: String? = nil, jpeg: Data? = nil) async throws -> String {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 45
        config.connectionProxyDictionary = [:]
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let request = try profile.request(instructions: instructions, prompt: prompt, jpeg: jpeg, key: key)
        try Task.checkCancellation()
        let start = Date()
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            await UsageLog.append(UsageEntry(profile: profile, data: nil, elapsed: Int(-start.timeIntervalSinceNow * 1000)))
            throw error
        }
        await UsageLog.append(UsageEntry(profile: profile, data: data, elapsed: Int(-start.timeIntervalSinceNow * 1000)))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw Failure("The provider rejected the request (HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)). Check the endpoint, key, and model in Intelligence settings.")
        }
        return try Self.decode(data)
    }

    static func body(model: String, instructions: String, prompt: String, jpeg: Data?) throws -> Data {
        var content: Any = prompt
        if let jpeg {
            content = [
                ["type": "text", "text": prompt],
                ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + jpeg.base64EncodedString()]]
            ] as [[String: Any]]
        }
        return try JSONSerialization.data(withJSONObject: [
            "model": model, "stream": false, "max_tokens": 500,
            "messages": [["role": "system", "content": instructions], ["role": "user", "content": content]]
        ])
    }

    static func decode(_ data: Data) throws -> String {
        let body = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard body?["stop_reason"] as? String != "max_tokens" else { throw Failure("The provider response was incomplete.") }
        if let blocks = body?["content"] as? [[String: Any]] {
            let text = blocks.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined(separator: "\n")
            guard !text.isEmpty else { throw Failure("The model returned no text.") }
            return text
        }
        let choices = body?["choices"] as? [[String: Any]]
        if choices?.first?["finish_reason"] as? String == "length" { throw Failure("The provider response was incomplete.") }
        let message = choices?.first?["message"] as? [String: Any]
        guard let text = message?["content"] as? String, !text.isEmpty else {
            throw Failure("The model returned no text.")
        }
        return text
    }
}

extension AIWindowProposal {
    static func plan(_ response: String) throws -> [Self] {
        guard response.utf8.count <= 16384 else { throw CommandError.unsupported }
        if let single = try? decode(response) { return [single] }
        guard let rows = try? JSONSerialization.jsonObject(with: Data(response.utf8)) as? [[String:String]],
              (1...8).contains(rows.count) else { throw Failure("Expected one to eight app actions.") }
        let proposals = try rows.map { row in
            try decode(String(decoding: JSONSerialization.data(withJSONObject: row), as: UTF8.self))
        }
        guard rows.count == 1 || !proposals.contains(where: { $0.action == "none" }) else {
            throw Failure("The model mixed an answer with actions. Please clarify the request.")
        }
        return proposals
    }
}
