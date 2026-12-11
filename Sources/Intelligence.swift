import AppKit
import FoundationModels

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
