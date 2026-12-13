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
enum FileAction {
    case create(String, scope: String)
    case findPDFs(downloadedYesterday: Bool)
    case moveSelection(scope: String, pdfOnly: Bool)
    case trashSelection
    case undo
}

enum SpotifyAction: Equatable {
    static func transport(_ words: String) -> SpotifyAction? {
        let text = words.lowercased().trimmingCharacters(in: .whitespaces)
        if text.wholeMatch(of: /stop (?:the |this |current )?(?:music|song|track|playback|spotify)(?: on spotify)?/) != nil { return .pause }
        if text.wholeMatch(of: /play (?:the )?next (?:song|track)(?: on spotify)?/) != nil { return .next }
        if text == "play some music" { return .resume }
        guard let match = text.wholeMatch(of: /(?:spotify[, ]+)?(pause|resume|unpause|play|skip|next|continue)(?: (?:to )?(?:the |this |current )?(?:next )?(?:song|track|music|playback|it|that|one))?(?: (?:on |in )?spotify)?(?: please)?/) else { return nil }
        switch match.1 {
        case "pause": return .pause
        case "skip", "next": return .next
        default: return .resume
        }
    }

    case play(String)
    case resume, pause, next
}

enum Step {
    case open(AppOpenPlan)
    case page(URL, browser: URL?)
    case quit(AppOpenPlan)
    case quitBrowsers(except: AppOpenPlan)
    case spotify(SpotifyAction, browser: URL?)
    case youtube(String, browser: URL?)
    case files(FileAction)
    case clock(date: Bool)
    case place(AppOpenPlan, left: Bool)
    case minimize(AppOpenPlan, minimized: Bool)
}

actor Catalog {
    func app(_ name: String) throws -> AppOpenPlan {
        refresh()
        return try resolve(name, among: apps)
    }

    static func isCommand(_ input: String) -> Bool {
        SpotifyAction.transport(input) != nil || (try? appName(in: input)) != nil ||
        input.range(of: #"(?i)^(?:search for|go to|got to|navigate to|visit|quit|close|exit|minimi[sz]e|restore|play|pause|resume|next song|next track|skip song|put|snap|move|create|find|trash|delete|get rid of|undo|time|date|what time|what day|what's the (?:time|date)|tell me the (?:time|date))\b"#, options: .regularExpression) != nil
    }
    private var apps = [URL]()
    private var refreshed = Date.distantPast

    func refresh() {
        if Date().timeIntervalSince(refreshed) > 60 {
            apps = installedApps()
            refreshed = Date()
        }
    }

    func plan(_ request: String, recent: [AppOpenPlan] = []) throws -> [Step] {
        refresh()
        let search = SearchEngine(rawValue: UserDefaults.standard.string(forKey: "search") ?? "") ?? .off
        return try Self.steps(request, apps: apps, search: search, recent: recent)
    }

    static func resolveAll(_ request: String, apps: [URL]) throws -> [AppOpenPlan] {
        try steps(request, apps: apps, search: .off).map {
            guard case .open(let plan) = $0 else { throw CommandError.unsupported }
            return plan
        }
    }

    static func steps(_ request: String, apps: [URL], search: SearchEngine, recent: [AppOpenPlan] = [], spokenNames: [String: String] = SpokenNames.vocabulary()) throws -> [Step] {
        guard request.count <= 4000, !request.contains(where: { $0.isNewline }) else { throw CommandError.unsupported }
        let input = normalizedCommand(request)
            .replacingOccurrences(of: #"(?i)^(?:open|launch|start) spotify(?:[, ]+(?:and |then )?)(?=play )"#, with: "go to Spotify and ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\byou tube\b"#, with:"YouTube", options:.regularExpression)
            .replacingOccurrences(of: #"(?i)\b(open|launch|start|bring up) ((?:google )?chrome|safari|firefox|arc|brave browser|microsoft edge|search)[, ]+(?=(?:https?://)?(?:[a-z0-9-]+(?:\.| dot )[a-z0-9-]+|youtube\b|spotify\b|gmail\b))"#, with:"$1 $2 and go to ", options:.regularExpression)
            .replacingOccurrences(of: #"(?i)\b(youtube(?:\.com)?|spotify(?:\.com)?) +(?=play )"#, with:"$1 and ", options:.regularExpression)
            .replacingOccurrences(of: #"(?i)(?<=\w)[.!?]\s+(?=(?:and |then )?(?:open |go to |play |launch |pause |resume |close |quit ))"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\b(?:uh+|um+|erm+)\b,?\s+(?=(?:and |then )?(?:go to |play |open |launch ))"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\b(?:go to|goto|got to) spotify(?:\.com)?\s*/\s*(?:play )?([\p{L}\p{N}][\p{L}\p{N} ’'-]*)$"#, with: "go to Spotify and play $1", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\s+(?:and |then )?(?:uh+|um+|erm+)[, ]+(?=go to |play |open )"#, with: " and ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\b(Chrome|Search|Safari|Firefox|Arc|Brave Browser|Microsoft Edge|Spotify(?:\.com)?)\s+(?=go to |play |goto |visit |navigate to )"#, with: "$1 and ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\bgoto (?=spotify\b)"#, with: "go to ", options: .regularExpression)
        guard !input.isEmpty, input.count <= 4000, !input.contains("\n") else { throw CommandError.unsupported }
        var result = [Step]()
        var browser: URL?
        var opened = Set<URL>()
        var history = recent.filter { apps.contains($0.target) }
        let browsers = ["google chrome","safari","search","firefox","arc","brave browser","microsoft edge"]
        if input.range(of: #"(?i)^(?:go to|got to|navigate to|visit|search for|play|pause|resume|next track|next song) "#, options: .regularExpression) != nil,
           let last = history.first, browsers.contains(last.target.deletingPathExtension().lastPathComponent.lowercased()) {
            browser = last.target
        }
        func record(_ app: AppOpenPlan) {
            history.removeAll { $0.target == app.target }
            history.insert(app, at: 0)
        }
        func resolveTarget(_ name: String) throws -> AppOpenPlan {
            if ["it", "that", "that app", "that one", "the other one"].contains(name.lowercased()) {
                let index = name.lowercased() == "the other one" ? 1 : 0
                guard history.indices.contains(index) else { throw Failure("Which app do you mean? Say its name with the command.") }
                return history[index]
            }
            return try resolve(name, among: apps, spokenNames: spokenNames)
        }
        let sites = ["spotify": "https://open.spotify.com/", "youtube": "https://www.youtube.com/",
                     "gmail": "https://mail.google.com/", "github website": "https://github.com/"]
        func website(_ address: String) throws -> URL {
            let value = address.replacingOccurrences(of: #"(?i)\s+dot\s+"#, with: ".", options: .regularExpression)
            let candidate = value.contains("://") ? value : "https://" + value
            guard let parsed = URLComponents(string: candidate), ["http", "https"].contains(parsed.scheme ?? ""),
                  let host = parsed.host, host.contains("."), parsed.user == nil, parsed.password == nil,
                  !value.contains(where: \.isWhitespace), let url = parsed.url else {
                throw Failure("Give an HTTP or HTTPS website address, such as spotify.com.")
            }
            return url
        }
        func appendApp(_ title: String) throws {
            let name = title.trimmingCharacters(in: .whitespaces)
            if let site = sites[name.lowercased()], let url = URL(string: site),
               browser != nil || !apps.contains(where: { $0.deletingPathExtension().lastPathComponent.caseInsensitiveCompare(name) == .orderedSame }) {
                result.append(.page(url, browser: browser))
                return
            }
            if name.range(of: #"(?i)^(?:https?://|[a-z0-9-]+(?:\.[a-z0-9-]+)+(?::[0-9]+)?(?:[/?#]|$))"#, options: .regularExpression) != nil {
                result.append(.page(try website(name), browser: browser))
                return
            }
            let plan = try resolve(name, among: apps, spokenNames: spokenNames)
            let app = plan.target.deletingPathExtension().lastPathComponent.lowercased()
            if browsers.contains(app) {
                browser = plan.target
            }
            record(plan)
            if opened.insert(plan.target).inserted { result.append(.open(plan)) }
        }

        func clause(_ raw: String) throws {
            let text = IntentClassifier.canonical(raw.trimmingCharacters(in: .whitespacesAndNewlines))
            let lower = text.lowercased()
            if ["put them side by side", "put these two side by side", "snap them side by side"].contains(lower) {
                guard history.count >= 2 else { throw Failure("Which two apps should go side by side?") }
                result.append(.place(history[1], left: true))
                result.append(.place(history[0], left: false))
            } else if let prefix = ["go to ", "got to ", "navigate to ", "visit "].first(where: lower.hasPrefix) {
                let address = String(text.dropFirst(prefix.count))
                result.append(.page(try website(sites[address.lowercased()] ?? address), browser: browser))
            } else if let match = text.wholeMatch(of: /(?i)(minimi[sz]e|restore) (?:the )?(.+?)(?: window)?/) {
                let name = String(match.2)
                let plan = try resolveTarget(name)
                record(plan)
                result.append(.minimize(plan, minimized: !match.1.lowercased().hasPrefix("restore")))
            } else if let prefix = ["quit ", "close ", "exit "].first(where: lower.hasPrefix) {
                let name = String(text.dropFirst(prefix.count))
                if name.lowercased().hasPrefix("all browsers except ") {
                    let keep = try resolve(String(name.dropFirst(20)), among: apps, spokenNames: spokenNames)
                    result.append(.quitBrowsers(except: keep))
                } else {
                    let plan = try resolveTarget(name)
                    history.removeAll { $0.target == plan.target }
                    if browser == plan.target { browser = nil }
                    result.append(.quit(plan))
                    opened.remove(plan.target)
                }
            } else if let transport = SpotifyAction.transport(lower) {
                result.append(.spotify(transport, browser: nil))
            } else if lower.hasPrefix("play ") {
                var youtube = lower.hasSuffix(" on youtube")
                if case .page(let url, _) = result.last, MediaSite.youtube(url) { youtube = true }
                if youtube && !lower.hasSuffix(" on spotify") {
                    let query = String(text.dropFirst(5)).replacingOccurrences(of: #"(?i) on youtube$"#, with:"", options:.regularExpression)
                    guard !query.isEmpty, query.count <= 180 else { throw Failure("Say a video or song name.") }
                    result.append(.youtube(query, browser: browser))
                    return
                }
                let names = text.dropFirst(5).replacingOccurrences(of: #"(?i) (?:music|on spotify)(?: on spotify)?$"#, with: "", options: .regularExpression)
                guard !names.isEmpty && names.count <= 120 else { throw Failure("Say an artist or track name.") }
                let artist = names.replacingOccurrences(of: #"(?i)^karan\s*a?ujla$"#, with:"Karan Aujla", options:.regularExpression)
                result.append(.spotify(.play(artist), browser: browser))
            } else if let match = text.wholeMatch(of: /(?i)create (?:a )?folder (?:called |named )?(.+?) (?:on|in) (?:the )?(desktop|documents|downloads)/) {
                result.append(.files(.create(String(match.1), scope: String(match.2))))
            } else if ["find all pdfs downloaded yesterday", "find pdfs downloaded yesterday"].contains(lower) {
                result.append(.files(.findPDFs(downloadedYesterday: true)))
            } else if ["find pdfs in downloads", "find all pdfs in downloads"].contains(lower) {
                result.append(.files(.findPDFs(downloadedYesterday: false)))
            } else if let match = text.wholeMatch(of: /(?i)move (?:these|the selected|selected) (files|pdfs) to (?:the )?(desktop|documents|downloads)/) {
                result.append(.files(.moveSelection(scope: String(match.2), pdfOnly: match.1.lowercased() == "pdfs")))
            } else if ["get rid of these files", "trash these files", "move these files to trash", "trash the selected files", "delete these files"].contains(lower) {
                result.append(.files(.trashSelection))
            } else if ["undo the last file move", "undo the last file action", "restore the last trashed files"].contains(lower) {
                result.append(.files(.undo))
            } else if lower.hasPrefix("search for ") {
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
                    let plan = try resolveTarget(appName(in: "open " + name))
                    record(plan)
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
        let verbs = #"(?:fire up|spin up|boot up|load up|pop open|switch to|jump to|hop to|take me to|bring back|tuck away|stash away|shut down|reopen|open|start|launch|bring up|pull up|search for|go to|got to|navigate to|visit|quit|close|exit|minimi[sz]e|restore|play|pause|resume|unpause|skip|next|put|snap|move|create|find|trash|delete|get rid of|undo|tell me the|what time|what day|what's the)(?:\s+|$)"#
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
