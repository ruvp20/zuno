import Foundation

/// The vocabulary contains app names only. Every destination still goes through installed-app resolution.
enum SpokenNames {
    static let preference = "spokenAppNames"
    static func key(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }
    static func valid(_ name: String) -> Bool {
        !name.isEmpty && name.count <= 80 && name.range(of: #"^[\p{L}\p{N}][\p{L}\p{N} .+’'&-]*$"#, options: .regularExpression) != nil
    }
    static func learned(_ defaults: UserDefaults = .standard) -> [String: String] {
        (defaults.dictionary(forKey: preference) as? [String: String] ?? [:]).filter { valid($0.key) && valid($0.value) }
    }
    static func vocabulary(_ defaults: UserDefaults = .standard) -> [String: String] {
        let github = ["geitub", "geethub", "geet hub", "geet hub desktop", "guitab", "gitub", "git tub", "git hub", "get hub", "gith ub"]
        return Dictionary(uniqueKeysWithValues: github.map { ($0, "GitHub Desktop") })
            .merging(learned(defaults)) { _, correction in correction }
    }
    static func save(_ heard: String, target: String, defaults: UserDefaults = .standard) {
        let alias = key(heard)
        guard valid(heard), valid(target), !alias.isEmpty, alias != key(target) else { return }
        var names = learned(defaults)
        guard names.count < 128 || names[alias] != nil else { return }
        names[alias] = target
        defaults.set(names, forKey: preference)
    }
    // Automatically learn only near-spellings after the user successfully corrects
    // a failed single-app launch. Unrelated follow-up requests are independent.
    static func resembles(_ heard: String, _ correction: String) -> Bool {
        let a = Array(key(heard).filter { !$0.isWhitespace }), b = Array(key(correction).filter { !$0.isWhitespace })
        guard min(a.count, b.count) >= 3, max(a.count, b.count) <= 80 else { return false }
        return distance(a, b) <= min(3, max(1, max(a.count, b.count) / 3))
    }

    // Adjacent swapped letters count as one typo (e.g. “dekstop”).
    static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        var previous = row
        for (i, left) in a.enumerated() {
            var next = [i + 1]
            for (j, right) in b.enumerated() {
                var cost = min(next[j] + 1, row[j + 1] + 1, row[j] + (left == right ? 0 : 1))
                if i > 0, j > 0, left == b[j - 1], a[i - 1] == right {
                    cost = min(cost, previous[j - 1] + 1)
                }
                next.append(cost)
            }
            previous = row
            row = next
        }
        return row[b.count]
    }

    static func nearest(_ query: String, candidates: [(URL, [String])]) -> [URL] {
        // Leave paths, punctuation-sensitive product names and lists to their exact parsers.
        guard query.count <= 80, query.allSatisfy({ $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" }),
              !key(query).components(separatedBy: " ").contains("and") else { return [] }
        let input = Array(key(query).filter { !$0.isWhitespace })
        guard input.count >= 4 else { return [] }
        let budget = min(3, input.count / 4)
        var best = budget
        var hits = Set<URL>()
        for (app, names) in candidates {
            for name in names {
                let label = Array(key(name).filter { !$0.isWhitespace })
                guard label.count >= 4, abs(label.count - input.count) <= best else { continue }
                let edits = distance(input, label)
                guard edits <= best else { continue }
                if edits < best { best = edits; hits.removeAll() }
                hits.insert(app)
            }
        }
        return Array(hits)
    }
}
