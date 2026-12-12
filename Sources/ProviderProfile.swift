import Foundation

// Swift port of Clover 6a61800's endpoint, message and usage adapters.
// Provider names and preset URLs follow the pinned source. Models are user selected.
enum Service: String, CaseIterable {
    case custom = "Custom · OpenAI"
    case messages = "Custom · Anthropic"
    case anthropic = "Anthropic"
    case openai = "OpenAI"
    case azure = "Azure OpenAI"
    case gemini = "Google Gemini"
    case openrouter = "OpenRouter"
    case groq = "Groq"
    case mistral = "Mistral"
    case deepseek = "DeepSeek"
    case xai = "xAI"
    case ollama = "Ollama"

    var base: String {
        switch self {
        case .custom, .messages, .azure: return ""
        case .anthropic: return "https://api.anthropic.com/v1"
        case .openai: return "https://api.openai.com/v1"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta/openai"
        case .openrouter: return "https://openrouter.ai/api/v1"
        case .groq: return "https://api.groq.com/openai/v1"
        case .mistral: return "https://api.mistral.ai/v1"
        case .deepseek: return "https://api.deepseek.com/v1"
        case .xai: return "https://api.x.ai/v1"
        case .ollama: return "http://127.0.0.1:11434/v1"
        }
    }
    var usesMessages: Bool { self == .anthropic || self == .messages }
    func key(_ setting: String) -> String {
        self == .custom ? setting : "service." + rawValue + "." + setting
    }
}

struct ProviderProfile: Equatable {
    let service: Service
    let base: String
    let model: String
    let version: String

    static var current: Self {
        let defaults = UserDefaults.standard
        let service = Service(rawValue: defaults.string(forKey: "service") ?? "") ?? .custom
        return Self(service: service, base: defaults.string(forKey: service.key("apiBase")) ?? service.base,
                    model: defaults.string(forKey: service.key("apiModel")) ?? "",
                    version: defaults.string(forKey: "azureVersion") ?? "v1")
    }

    var endpoint: URL? {
        guard let standard = APIConfiguration.endpoint(base), let url = URL(string: base) else { return nil }
        if service.usesMessages {
            return (url.lastPathComponent == "v1" ? url : url.appendingPathComponent("v1")).appendingPathComponent("messages")
        }
        guard service == .azure else { return standard }
        if version == "v1" || url.path.hasSuffix("/openai/v1") {
            return url.path.hasSuffix("/openai/v1") ? standard : url.appendingPathComponent("openai/v1/chat/completions")
        }
        guard model.range(of: #"^[A-Za-z0-9_-][A-Za-z0-9_.-]*$"#, options: .regularExpression) != nil else { return nil }
        return url.appendingPathComponent("openai/deployments/" + model + "/chat/completions")
            .appending(queryItems: [URLQueryItem(name: "api-version", value: version)])
    }

    var destination: String { service.rawValue + " · " + (endpoint?.host ?? "Check the base URL") + " · " + model }

    func authorize(_ request: inout URLRequest, key: String?) {
        if service.usesMessages { request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version") }
        guard let key, !key.isEmpty else { return }
        if service.usesMessages { request.setValue(key, forHTTPHeaderField: "x-api-key") }
        else if service == .azure { request.setValue(key, forHTTPHeaderField: "api-key") }
        else { request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization") }
    }

    var modelsURL: URL? {
        guard let endpoint, let root = URL(string: base) else { return nil }
        if service == .azure && endpoint.query != nil {
            return root.appendingPathComponent("openai/models").appending(queryItems: [URLQueryItem(name:"api-version", value:version)])
        }
        let parent = endpoint.deletingLastPathComponent()
        return (service.usesMessages ? parent : parent.deletingLastPathComponent()).appendingPathComponent("models")
    }

    func request(instructions: String, prompt: String, jpeg: Data?, key: String?) throws -> URLRequest {
        guard let endpoint, !model.isEmpty, prompt.count <= 4000 else { throw Failure("Check your endpoint, model and request length.") }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        authorize(&request, key: key)
        if service.usesMessages {
            var blocks: [[String: Any]] = []
            if let jpeg {
                blocks.append(["type":"image", "source":["type":"base64", "media_type":"image/jpeg", "data":jpeg.base64EncodedString()]])
            }
            blocks.append(["type":"text", "text":prompt])
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "model":model, "max_tokens":500, "system":instructions, "messages":[["role":"user", "content":blocks]]
            ])
        } else {
            let data = try LocalChat.body(model: model, instructions: instructions, prompt: prompt, jpeg: jpeg)
            guard var body = try JSONSerialization.jsonObject(with: data) as? [String:Any] else { throw CommandError.unsupported }
            if service == .openai || service == .azure || model.range(of: #"(?i)^(gpt-5|o[134])"#, options: .regularExpression) != nil {
                body["max_completion_tokens"] = body.removeValue(forKey: "max_tokens")
            }
            if service == .azure && endpoint.query != nil { body.removeValue(forKey:"model") }
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return request
    }
}

struct UsageEntry: Codable {
    let service: String
    let model: String
    let input: Int?
    let output: Int?
    let cost: Double?
    let estimated: Bool
    let elapsed: Int

    init(profile: ProviderProfile, data: Data?, elapsed: Int, defaults: UserDefaults = .standard) {
        self.elapsed = elapsed
        service = profile.service.rawValue
        model = profile.model
        let body = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String:Any] }
        let usage = body?["usage"] as? [String:Any] ?? [:]
        input = usage["prompt_tokens"] as? Int ?? usage["input_tokens"] as? Int
        output = usage["completion_tokens"] as? Int ?? usage["output_tokens"] as? Int
        if let reported = usage["cost"] as? Double, reported >= 0 {
            cost = reported
            estimated = false
        } else if let input, let output,
                  let inRate = Double(defaults.string(forKey: profile.rateKey("inputRate")) ?? ""),
                  let outRate = Double(defaults.string(forKey: profile.rateKey("outputRate")) ?? "") {
            cost = (Double(input) * inRate + Double(output) * outRate) / 1_000_000
            estimated = true
        } else { cost = nil; estimated = false }
    }
}

extension ProviderProfile {
    func rateKey(_ name: String) -> String { service.key(name) + "." + base + "." + model }
}

@MainActor enum UsageLog {
    private static let key = "zuno.usage.v2"
    static var entries: [UsageEntry] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([UsageEntry].self, from: data)) ?? []
    }
    static func append(_ entry: UsageEntry) {
        let rows = [entry] + entries.prefix(199)
        if let data = try? JSONEncoder().encode(rows) { UserDefaults.standard.set(data, forKey: key) }
    }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
    static var payload: [[String:Any]] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONSerialization.jsonObject(with: data) as? [[String:Any]]) ?? []
    }
}
