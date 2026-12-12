import Foundation

/// Tiny nearest-prototype classifier over the action phrase. The app slot is
/// extracted separately and must still pass the installed application registry.
enum IntentClassifier {
    private static let classes = [
        "open": ["fire up", "boot up", "pop open", "switch to", "take me to", "get me into", "bring me to", "let me use", "show me", "bring up", "pull up", "get me to", "reopen", "switch over to"],
        "minimize": ["tuck away", "put away", "hide the window for", "get out of the way"],
        "restore": ["bring back", "show again", "unminimize", "unminimise", "get back to"],
        "quit": ["shut down", "exit out of", "fully close"]
    ]
    private static let synonyms = ["start":"boot", "spin":"boot", "return":"switch", "jump":"switch",
                                    "hop":"switch", "move":"switch", "stash":"tuck", "head":"switch", "flip":"switch", "bounce":"switch", "load":"boot"]
    private static func features(_ tokens: [Substring]) -> Set<String> {
        Set(tokens.enumerated().map { index, word in String(index) + ":" + (synonyms[String(word)] ?? String(word)) })
    }
    private static let prototypes = classes.flatMap { action, phrases in
        phrases.map { phrase in (action, features(phrase.split(separator: " "))) }
    }

    static func canonical(_ input: String) -> String {
        guard input.count <= 4000, !input.contains("\n") else { return input }
        let text = input.replacingOccurrences(of: #"(?i)\s+please$"#, with: "", options: .regularExpression)
        // Normalize just the opening clause for routing. The planner handles
        // subsequent clauses after separating command verbs from app names.
        if let boundary = text.range(of: #"(?i)(?:,\s*|\s+(?:and|then|after|before)\s+)"#, options: .regularExpression) {
            let first = String(text[..<boundary.lowerBound])
            let mapped = canonicalPhrase(first)
            if mapped != first { return mapped + text[boundary.lowerBound...] }
            return text
        }
        return canonicalPhrase(text)
    }

    private static func canonicalPhrase(_ text: String) -> String {
        if let match = text.wholeMatch(of: /(?i)put (.+) away/) { return "minimize " + match.1 }
        if let match = text.wholeMatch(of: /(?i)bring (.+) back/) { return "restore " + match.1 }
        if let match = text.wholeMatch(of: /(?i)play (?:some |something |music )?(?:tracks |songs |music )?(?:by|from) (.+)/) {
            return "play " + match.1
        }
        let words = text.lowercased().split(separator: " ")
        guard words.count >= 2, words.count <= 60 else { return text }
        var scores = [String: (score: Double, length: Int)]()
        for length in 1...min(5, words.count - 1) {
            let phrase = features(Array(words.prefix(length)))
            guard phrase.count == length else { continue }
            for (action, exemplar) in prototypes where exemplar.count == length {
                let score = Double(phrase.intersection(exemplar).count) / Double(length)
                if score > scores[action]?.score ?? 0 { scores[action] = (score, length) }
            }
        }
        let ranked = scores.sorted { $0.value.score > $1.value.score }
        guard let best = ranked.first, best.value.score >= 0.95,
              best.value.score - (ranked.dropFirst().first?.value.score ?? 0) >= 0.2 else { return text }
        let slot = text.split(separator: " ").dropFirst(best.value.length).joined(separator: " ")
        guard SpokenNames.valid(slot), !["it","that","this"].contains(slot.lowercased()) || best.key != "open"
        else { return text }
        return best.key + " " + slot
    }
}

struct RequestContext {
    private var targets = [(app: AppOpenPlan, time: Date)]()

    mutating func remember(_ step: Step, now: Date = .now) {
        let target: AppOpenPlan
        switch step {
        case .open(let app), .place(let app, _), .minimize(let app, _): target = app
        case .quit(let app):
            targets.removeAll { $0.app.target == app.target }
            return
        case .quitBrowsers: targets.removeAll(); return
        default: return
        }
        targets.removeAll { !(0...120).contains(now.timeIntervalSince($0.time)) }
        targets.removeAll { $0.app.target == target.target }
        targets.insert((target, now), at: 0)
        targets = Array(targets.prefix(2))
    }

    func recent(now: Date = .now) -> [AppOpenPlan] {
        targets.filter { (0...120).contains(now.timeIntervalSince($0.time)) }.map(\.app)
    }
}

enum Workflow {
    static func expand(_ input: String, rows: [[String: String]]) throws -> String {
        guard let match = input.wholeMatch(of: /(?i)(?:run my|start my|run) (?:routine |workflow )?(.+)/) else { return input }
        let key = SpokenNames.key(String(match.1))
        let matches = rows.filter { !key.isEmpty && SpokenNames.key($0["title"] ?? "") == key }
        guard matches.count == 1, let text = matches.first?["text"], Catalog.isCommand(normalizedCommand(text)) else {
            if matches.isEmpty && input.lowercased().hasPrefix("start my ") { return input }
            throw Failure(matches.isEmpty ? "Choose a saved routine in Agents." : "Use a unique routine name in Agents.")
        }
        return normalizedCommand(text)
    }
}

/// Explicit ordering, mutations and browser actions are barriers. Only distinct
/// adjacent launches may overlap, in pairs to avoid flooding Launch Services.
enum Schedule {
    static func batches(_ steps: [Step], request: String) -> [[Int]] {
        let ordered = request.range(of: #"(?i)\b(then|before|after|first|finally|next)\b"#, options: .regularExpression) != nil
        var result = [[Int]]()
        for (index, step) in steps.enumerated() {
            if !ordered, case .open(let app) = step, let previous = result.last, previous.count == 1,
               case .open(let other) = steps[previous[0]], app.target != other.target {
                result[result.count - 1].append(index)
            } else {
                result.append([index])
            }
        }
        return result
    }
}
