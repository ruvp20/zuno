import AppKit
import FoundationModels

struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

enum Provider: String, CaseIterable {
    case rules = "Commands only"
    case apple = "Apple Intelligence"
    case ollama = "Ollama"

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
            return try await LocalChat().answer(model: model, instructions: instructions, prompt: prompt)
        }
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

    func answer(model: String, instructions: String, prompt: String) async throws -> String {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 60
        config.connectionProxyDictionary = [:]
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: URL(string: "http://127.0.0.1:11434/v1/chat/completions")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model, "stream": false, "max_tokens": 600,
            "messages": [["role":"system", "content":instructions], ["role":"user", "content":prompt]]
        ])
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw Failure("Ollama rejected the request. Check the installed model name in Settings.")
        }
        return try Self.decode(data)
    }

    static func decode(_ data: Data) throws -> String {
        let body = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let choices = body?["choices"] as? [[String: Any]]
        let message = choices?.first?["message"] as? [String: Any]
        guard let text = message?["content"] as? String, !text.isEmpty else {
            throw Failure("The model returned no text.")
        }
        return text
    }
}

actor Catalog {
    private var apps = [URL]()
    private var refreshed = Date.distantPast

    func plan(_ request: String) throws -> [AppOpenPlan] {
        if Date().timeIntervalSince(refreshed) > 60 {
            apps = installedApps()
            refreshed = Date()
        }
        return try Self.resolveAll(request, apps: apps)
    }

    static func resolveAll(_ request: String, apps: [URL]) throws -> [AppOpenPlan] {
        // Prefer the entire installed title, including names containing “and”.
        let title = try appName(in: request)
        do { return [try resolve(title, among: apps)] }
        catch CommandError.missing { }
        let delimiter = #"(?i)(?:,?\s+and(?: then)?\s+|,\s*(?:then\s+)?|\s+then\s+)(?=(?:open|start|launch|bring up)\s+)"#
        let parts = request.replacingOccurrences(of: delimiter, with: "\n", options: .regularExpression)
            .components(separatedBy: "\n")
        guard parts.count <= 6 else { throw Failure("Open up to six apps at a time.") }
        var seen = Set<URL>()
        return try parts.map { try resolve(appName(in: $0), among: apps) }
            .filter { seen.insert($0.target).inserted }
    }
}

enum SearchEngine: String, CaseIterable {
    case off = "Off"
    case duck = "DuckDuckGo"
    case google = "Google"

    func url(for query: String) throws -> URL {
        guard self != .off else { throw Failure("Choose a web search service in Settings first.") }
        guard !query.isEmpty else { throw Failure("What would you like to search for?") }
        var components = URLComponents()
        components.scheme = "https"
        components.host = self == .duck ? "duckduckgo.com" : "www.google.com"
        components.path = self == .duck ? "/" : "/search"
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { throw Failure("Could not build a search URL.") }
        return url
    }
}
