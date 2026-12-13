import AppKit

// An alternative to Chrome's optional JavaScript bridge. Never prompts for
// access. Only the selected Spotify Web Player document can supply controls.
actor SpotifyAccessibility {
    private let chrome: AXUIElement

    init(pid: pid_t) {
        chrome = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(chrome, 0.35)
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

    private func document() -> AXUIElement? {
        guard let window = value(chrome, kAXFocusedWindowAttribute),
              CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        return first(window as! AXUIElement, role: "AXWebArea", limit: 160) {
            guard let page = self.url($0) else { return false }
            return page.scheme == "https" && page.host == "open.spotify.com" && page.port == nil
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

    private func press(_ button: AXUIElement, on page: AXUIElement) throws {
        try Task.checkCancellation()
        guard let current = document(), CFEqual(current, page),
              AXUIElementPerformAction(button, kAXPressAction as CFString) == .success else {
            throw Failure("Spotify’s Play control was unavailable. Check the current Chrome tab.")
        }
    }

    func play(artist: String, search: URL) async throws -> String {
        let deadline = ContinuousClock.now + .seconds(7)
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
        let end = ContinuousClock.now + .seconds(8)
        var previous: (String, String)?
        while ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(550))
            guard let page = document(), let bar = player(in: page),
                  first(bar, role: kAXButtonRole, limit: 60, matching: { label($0) == "Pause" }) != nil,
                  first(bar, role: "AXLink", limit: 60, matching: {
                      guard let target = self.url($0) else { return false }
                      return SpotifyTarget.matches(url: target, label: label($0), artist: artist)
                  }) != nil,
                  let song = first(bar, role: "AXLink", limit: 60, matching: {
                      guard let path = self.url($0)?.path else { return false }
                      return path.hasPrefix("/track/") || path.hasPrefix("/album/")
                  }), let time = first(bar, role: kAXStaticTextRole, limit: 60, matching: {
                      label($0).wholeMatch(of: /[0-9]+:[0-9]{2}/) != nil
                  }) else { continue }
            let title = label(song), position = label(time)
            if !title.isEmpty, let previous, previous.0 == title, previous.1 != position {
                return "Spotify is playing \(title) by \(artist)."
            }
            previous = (title, position)
        }
        throw Failure("Found \(artist) on Spotify. Check the player in Chrome. Playback couldn’t be verified.")
    }
}
