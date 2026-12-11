import Foundation

struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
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
enum Step {
    case open(AppOpenPlan)
    case page(URL, browser: URL?)
    case clock(date: Bool)
    case place(AppOpenPlan, left: Bool)
}

actor Catalog {
    private var apps = [URL]()
    private var refreshed = Date.distantPast

    func plan(_ request: String) throws -> [Step] {
        if Date().timeIntervalSince(refreshed) > 60 {
            apps = installedApps()
            refreshed = Date()
        }
        let search = SearchEngine(rawValue: UserDefaults.standard.string(forKey: "search") ?? "") ?? .off
        return try Self.steps(request, apps: apps, search: search)
    }

    static func resolveAll(_ request: String, apps: [URL]) throws -> [AppOpenPlan] {
        try steps(request, apps: apps, search: .off).map {
            guard case .open(let plan) = $0 else { throw CommandError.unsupported }
            return plan
        }
    }

    static func steps(_ request: String, apps: [URL], search: SearchEngine) throws -> [Step] {
        let input = normalizedCommand(request)
        guard !input.isEmpty, input.count <= 4000, !input.contains("\n") else { throw CommandError.unsupported }
        var result = [Step]()
        var browser: URL?
        var opened = Set<URL>()
        var lastApp: AppOpenPlan?
        let sites = ["spotify": "https://open.spotify.com/", "youtube": "https://www.youtube.com/",
                     "gmail": "https://mail.google.com/", "github website": "https://github.com/"]
        func appendApp(_ title: String) throws {
            let name = title.trimmingCharacters(in: .whitespaces)
            if let browser, let site = sites[name.lowercased()], let url = URL(string: site) {
                result.append(.page(url, browser: browser))
                return
            }
            let plan = try resolve(name, among: apps)
            let app = plan.target.deletingPathExtension().lastPathComponent.lowercased()
            if ["google chrome","safari","search","firefox","arc","brave browser","microsoft edge"].contains(app) {
                browser = plan.target
            }
            lastApp = plan
            if opened.insert(plan.target).inserted { result.append(.open(plan)) }
        }

        func clause(_ raw: String) throws {
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = text.lowercased()
            if lower.hasPrefix("search for ") {
                result.append(.page(try search.url(for: String(text.dropFirst(11))), browser: browser))
            } else if ["time", "what time is it", "what's the time", "tell me the time"].contains(lower) {
                result.append(.clock(date: false))
            } else if ["date", "what day is it", "what's the date", "tell me the date"].contains(lower) {
                result.append(.clock(date: true))
            } else if lower.hasPrefix("put ") || lower.hasPrefix("move ") || lower.hasPrefix("snap ") {
                let targets = text.drop(while: { !$0.isWhitespace }).trimmingCharacters(in: .whitespaces)
                    .replacingOccurrences(of: #"(?i)\s+and\s+"#, with: "\n", options: .regularExpression)
                for target in targets.components(separatedBy: "\n") {
                    guard let side = target.range(of: #"(?i)\s+(?:(?:on|to) (?:the )?)?(left|right)$"#, options: .regularExpression)
                    else { throw Failure("Say which app goes on the left or right.") }
                    let name = String(target[..<side.lowerBound])
                    let plan: AppOpenPlan
                    if name.lowercased() == "it", let lastApp { plan = lastApp }
                    else { plan = try resolve(appName(in: "open " + name), among: apps) }
                    result.append(.place(plan, left: target.lowercased().hasSuffix("left")))
                }
            } else {
                let name = try appName(in: text)
                do { try appendApp(name); return }
                catch CommandError.missing { }
                // Split a list only after checking the full app name. Rejoin titles containing “and”.
                let names = name.replacingOccurrences(of: #"(?i)\s*,\s*(?:and\s+)?|\s+and\s+"#, with: "\n", options: .regularExpression)
                    .components(separatedBy: "\n")
                guard names.count <= 20 else { throw Failure("Use up to 20 actions in one request.") }
                var index = 0
                while index < names.count {
                    var end = names.count
                    while true {
                        let candidate = names[index..<end].joined(separator: " and ")
                        do {
                            try appendApp(appName(in: "open " + candidate))
                            index = end
                            break
                        } catch CommandError.missing where end > index + 1 { end -= 1 }
                    }
                }
            }
        }
        let verbs = #"(?:open|start|launch|bring up|search for|put|snap|move|tell me the|what time|what day|what's the)\s+"#
        let separator = #"(?i)(?:,?\s+and(?: then)?\s+|,\s*(?:then\s+)?|\s+then\s+|\s+before\s+)(?="# + verbs + ")"
        let clauses = input.replacingOccurrences(of: separator, with: "\n", options: .regularExpression).components(separatedBy: "\n")
        guard clauses.count <= 20 else { throw Failure("Use up to 20 actions in one request.") }
        for part in clauses {
            let after = part.replacingOccurrences(of: #"(?i)\s+after\s+(?="# + verbs + ")", with: "\n", options: .regularExpression)
            for item in after.components(separatedBy: "\n").reversed() { try clause(item) }
            guard result.count <= 20 else { throw Failure("Use up to 20 actions in one request.") }
        }
        return result
    }
}
