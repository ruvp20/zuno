import AppKit

// An alternative to Chrome's optional JavaScript bridge. Never prompts for
// access. Only the selected, origin-checked media document can supply controls.
actor MediaAccessibility {
    private let chrome: AXUIElement

    init(pid: pid_t) {
        chrome = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(chrome, 0.35)
        // Chromium can defer its web accessibility tree until a client asks.
        // This is a browser attribute, not a macOS permission request.
        AXUIElementSetAttributeValue(chrome, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    private func value(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node, key as CFString, &result) == .success else { return nil }
        return result
    }

    private func label(_ node: AXUIElement) -> String {
        for key in [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute] {
            if let name = value(node, key) as? String, !name.isEmpty { return name }
        }
        return ""
    }

    private func url(_ node: AXUIElement) -> URL? {
        let raw = value(node, kAXURLAttribute)
        return raw as? URL ?? (raw as? String).flatMap(URL.init(string:))
    }

    private func first(_ root: AXUIElement, role: String, limit: Int = 450,
                       matching: (AXUIElement) -> Bool) -> AXUIElement? {
        var stack = [root]
        for _ in 0..<limit {
            guard !Task.isCancelled, let node = stack.popLast() else { break }
            let kind = value(node, kAXRoleAttribute) as? String
            if kind == role, matching(node) { return node }
            if kind == "AXWebArea" && !CFEqual(node, root) { continue }
            if let children = value(node, kAXChildrenAttribute) as? [AXUIElement] {
                stack.append(contentsOf: children.prefix(120).reversed())
            }
        }
        return nil
    }

    private func document(youtube: Bool = false) -> AXUIElement? {
        guard let window = value(chrome, kAXFocusedWindowAttribute),
              CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        return first(window as! AXUIElement, role: "AXWebArea", limit: 160) {
            guard let page = self.url($0) else { return false }
            guard page.scheme == "https", page.port == nil, page.user == nil, page.password == nil else { return false }
            return youtube ? MediaSite.youtube(page) : page.host == "open.spotify.com"
        }
    }

    private func control(in page: AXUIElement, artist: String) -> AXUIElement? {
        guard let table = first(page, role: kAXTableRole, limit: 1100, matching: { label($0) == "Search results" }),
              let row = first(table, role: kAXRowRole, limit: 100, matching: { row in
                  first(row, role: "AXLink", limit: 30) { link in
                      guard let target = self.url(link) else { return false }
                      return SpotifyTarget.matches(url: target, label: label(link), artist: artist)
                  } != nil && first(row, role: kAXStaticTextRole, limit: 30) { label($0) == "Artist" } != nil
              }) else { return nil }
        return first(row, role: kAXButtonRole, limit: 40) {
            ["Play", "Pause", "Play " + artist, "Pause " + artist].contains(label($0))
        }
    }

    private func player(in page: AXUIElement) -> AXUIElement? {
        first(page, role: kAXGroupRole, limit: 1000) { label($0) == "Now playing bar" }
    }

    private func press(_ button: AXUIElement, on page: AXUIElement, youtube: Bool = false) throws {
        try Task.checkCancellation()
        guard let current = document(youtube: youtube), CFEqual(current, page),
              AXUIElementPerformAction(button, kAXPressAction as CFString) == .success else {
            throw Failure("The selected media control was unavailable. Check the current browser tab.")
        }
    }

    func play(artist: String, search: URL) async throws -> String {
        let deadline = ContinuousClock.now + .seconds(15)
        var selected = false
        while ContinuousClock.now < deadline {
            try Task.checkCancellation()
            if let page = document(), url(page)?.path == search.path,
               let button = control(in: page, artist: artist) {
                if !label(button).hasPrefix("Pause") { try press(button, on: page) }
                selected = true
                break
            }
            try await Task.sleep(for: .milliseconds(350))
        }
        guard selected else {
            throw Failure("Opened Spotify results for \(artist). I couldn’t verify the artist’s Play button. Click Play in Chrome.")
        }
        return try await verify(artist: artist)
    }

    private func transportButton(_ bar: AXUIElement, _ choices: [String]) -> AXUIElement? {
        guard let controls = first(bar, role: kAXGroupRole, limit: 60, matching: { label($0) == "Player controls" }) else { return nil }
        return first(controls, role: kAXButtonRole, limit: 24) { choices.contains(label($0)) }
    }

    private func track(_ bar: AXUIElement) -> String? {
        guard let song = first(bar, role: "AXLink", limit: 60, matching: {
            guard let path = self.url($0)?.path else { return false }
            return path.hasPrefix("/track/") || path.hasPrefix("/album/")
        }) else { return nil }
        return label(song)
    }

    func transport(_ action: SpotifyAction) async throws -> String {
        // A tab restored from the background may expose its controls late.
        // Only retry lookups, never the press itself.
        let deadline = ContinuousClock.now + .seconds(5)
        while ContinuousClock.now < deadline {
            try Task.checkCancellation()
            guard let page = document(), let bar = player(in: page),
                  let title = track(bar), !title.isEmpty,
                  let button = transportButton(bar, action == .next ? ["Next"] : ["Play","Pause"]) else {
                try await Task.sleep(for: .milliseconds(250))
                continue
            }
            let current = label(button)
            switch action {
            case .pause where current == "Play": return "Spotify is already paused."
            case .resume where current == "Pause": break
            case .play: throw CommandError.unsupported
            default: try press(button, on: page)
            }
            return try await verify(pausing: action == .pause, skipped: action == .next ? title : nil)
        }
        throw Failure("Open the Spotify player in Chrome and select a track first.")
    }

    private func verify(artist: String? = nil, pausing: Bool = false, skipped: String? = nil) async throws -> String {
        let end = ContinuousClock.now + .seconds(8)
        var previous: (String, String)?
        while ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(300))
            guard let page = document(), let bar = player(in: page),
                  let toggle = transportButton(bar, ["Play", "Pause"]) else { continue }
            if label(toggle) == "Play" {
                if pausing { return "Spotify is paused." }
                if let skipped, let next = track(bar), !next.isEmpty, next != skipped {
                    return "Spotify selected " + next + ". Playback is paused."
                }
                continue
            }
            guard !pausing else { continue }
            if let artist, first(bar, role: "AXLink", limit: 60, matching: {
                guard let target = self.url($0) else { return false }
                return SpotifyTarget.matches(url: target, label: label($0), artist: artist)
            }) == nil { continue }
            guard let title = track(bar), title != skipped, !title.isEmpty,
                  let time = first(bar, role: kAXStaticTextRole, limit: 60, matching: {
                      label($0).wholeMatch(of: /[0-9]+:[0-9]{2}/) != nil
                  }) else { continue }
            let position = label(time)
            if let previous, previous.0 == title, previous.1 != position {
                return "Spotify is playing " + title + (artist.map { " by " + $0 } ?? "") + "."
            }
            previous = (title, position)
        }
        throw Failure("I couldn’t verify the player change in Spotify.")
    }

    private func verifiedTitle(_ page: AXUIElement, query: String) -> String? {
        let title = label(page).replacingOccurrences(of:#"^\(\d+\)\s*"#, with:"", options:.regularExpression)
            .replacingOccurrences(of:" - YouTube",with:"")
        if MediaSite.matches(title, query: query) { return title }
        // Some browsers leave the document title empty. Use only the primary heading.
        guard let heading = first(page, role: "AXHeading", limit: 350, matching: {
            (value($0, kAXValueAttribute) as? NSNumber)?.intValue == 1
        }), MediaSite.matches(label(heading), query: query) else { return nil }
        return label(heading)
    }

    func youtube(query: String) async throws -> String {
        let end = ContinuousClock.now + .seconds(12)
        var chosen: String?
        while ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(400))
            guard let page = document(youtube: true), let address = url(page),
                  address.path == "/results",
                  URLComponents(url: address, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "search_query" })?.value?.replacingOccurrences(of:"+",with:" ") == query,
                  let link = first(page, role: "AXLink", limit: 850, matching: { item in
                      guard let target = self.url(item), MediaSite.youtube(target), target.scheme == "https",
                            target.path == "/watch", MediaSite.matches(label(item), query: query) else { return false }
                      return true
                  }), let target = url(link),
                  let id = URLComponents(url: target, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value,
                  id.wholeMatch(of: /[A-Za-z0-9_-]{11}/) != nil else { continue }
            try press(link, on: page, youtube: true)
            chosen = id
            break
        }
        guard let chosen else { throw Failure("Opened YouTube results for \(query). I couldn’t verify a matching video.") }
        let deadline = ContinuousClock.now + .seconds(12)
        var prior: Double?
        var priorTime: String?
        var pressed = false
        while ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(450))
            guard let page = document(youtube: true), let address = url(page), address.path == "/watch",
                  URLComponents(url: address, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value == chosen,
                  let title = verifiedTitle(page, query: query),
                  let button = first(page, role: kAXButtonRole, limit: 500, matching: {
                      ["Pause (k)", "Play (k)", "Play", "Pause"].contains(label($0))
                  }) else { continue }
            if label(button).hasPrefix("Play") && !pressed {
                try press(button, on: page, youtube: true)
                pressed = true
                continue
            }
            guard label(button).hasPrefix("Pause"),
                  let slider = first(page, role: kAXSliderRole, limit: 500, matching: { label($0).lowercased().contains("seek") }) else { continue }
            let raw = value(slider, kAXValueAttribute)
            let position = (raw as? NSNumber)?.doubleValue ?? (raw as? String).flatMap(Double.init)
            let time = value(slider, kAXValueDescriptionAttribute) as? String
            if let prior, let position, position > prior { return "YouTube is playing " + title + "." }
            if let priorTime, let time, !time.isEmpty, time != priorTime { return "YouTube is playing " + title + "." }
            prior = position
            priorTime = time
        }
        throw Failure("Selected a matching YouTube video for \(query). Playback is unverified.")
    }
}
