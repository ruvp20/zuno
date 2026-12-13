import AppKit

struct SpotifyStatus: Decodable {
    let state: String
    let artist: String
    let title: String
    let progress: String
}

@MainActor
final class SpotifyPlayer {
    private let chromeID = "com.google.Chrome"
    private var usedChrome = false

    private func chrome(_ target: URL?) throws -> URL {
        if let target {
            guard Bundle(url: target)?.bundleIdentifier == chromeID else {
                throw Failure("Spotify playback requires Chrome. The selected browser can still open web pages.")
            }
            return target
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: chromeID) else {
            throw Failure("Install Google Chrome or open Spotify manually.")
        }
        return url
    }

    private func script(_ operation: String, _ parameter: String = "") async throws -> String {
        try Task.checkCancellation()
        guard let resource = Bundle.main.url(forResource: "chrome-spotify", withExtension: "js") else {
            throw Failure("The Chrome adapter is missing.")
        }
        let value = try await Task.detached {
            let process = Process()
            let output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-l", "JavaScript", resource.path, operation, parameter]
            process.standardOutput = output
            process.standardError = output
            try process.run()
            let limit = DispatchWorkItem { if process.isRunning { process.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: limit)
            let data = try output.fileHandleForReading.readToEnd() ?? Data()
            process.waitUntilExit()
            limit.cancel()
            guard process.terminationStatus == 0 else {
                let detail = String(decoding: data.prefix(800), as: UTF8.self).lowercased()
                if detail.contains("javascript through apple events") {
                    throw Failure("Chrome requires Allow JavaScript from Apple Events to control playback. Open the results and click Play if you prefer manual playback.")
                }
                if detail.contains("-1743") || detail.contains("not authorized") {
                    throw Failure("Chrome control is off. Allow Google Chrome under Zuno in System Settings → Privacy & Security → Automation, or click Play in Spotify.")
                }
                // Surface only the numeric adapter error. Apple Events can include private tab data.
                let code = detail.firstMatch(of: /\((-?\d+)\)/).map { " (\($0.1))" } ?? ""
                throw Failure("Chrome could not complete the Spotify request\(code). Click Play in Spotify.")
            }
            return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }.value
        try Task.checkCancellation()
        return value
    }

    private func waitFor(_ operation: String, parameter: String = "",
                         accept: (String) -> Bool) async throws -> String? {
        let deadline = ContinuousClock.now + .seconds(9)
        repeat {
            try Task.checkCancellation()
            let value = try await script(operation, parameter)
            if value == "login" { throw Failure("Sign in to Spotify in Chrome and try again.") }
            if accept(value) { return value }
            try await Task.sleep(for: .milliseconds(450))
        } while ContinuousClock.now < deadline
        return nil
    }

    func open(_ url: URL, browser: URL?) async throws -> String {
        guard let browser, Bundle(url: browser)?.bundleIdentifier == chromeID,
              url.host == "open.spotify.com", url.path.isEmpty || url.path == "/" else {
            return try await execute(.page(url, browser: browser))
        }
        do {
            _ = try await script("open", url.absoluteString)
            usedChrome = true
            return "Opened the Spotify Web Player tab in Chrome."
        } catch {
            try Task.checkCancellation()
            return try await execute(.page(url, browser: browser))
        }
    }

    private func decode(_ value: String) -> SpotifyStatus? {
        try? JSONDecoder().decode(SpotifyStatus.self, from: Data(value.utf8))
    }

    private func playVisibleResult(_ artist: String, search: URL) async throws -> String {
        try Task.checkCancellation()
        guard AXIsProcessTrusted() else {
            throw Failure("Sent the Spotify search for \(artist) to Chrome. Automatic playback needs Zuno’s Accessibility access.")
        }
        guard let chrome = NSRunningApplication.runningApplications(withBundleIdentifier: chromeID).first else {
            throw Failure("Chrome closed before playback could start.")
        }
        usedChrome = true
        return try await MediaAccessibility(pid: chrome.processIdentifier).play(artist: artist, search: search)
    }

    func youtube(_ query: String, browser: URL?) async throws -> String {
        let search = try MediaSite.search(query)
        let target = browser ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: chromeID)
        _ = try await execute(.page(search, browser: target))
        try Task.checkCancellation()
        guard AXIsProcessTrusted(), let target, let id = Bundle(url: target)?.bundleIdentifier,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else {
            return "Sent the YouTube search to the browser. Automatic playback needs Accessibility access."
        }
        return try await MediaAccessibility(pid: app.processIdentifier).youtube(query: query)
    }

    func run(_ action: SpotifyAction, browser: URL?) async throws -> String {
        let browser = try chrome(browser)
        try Task.checkCancellation()
        switch action {
        case .play(let artist):
            var search = URLComponents(string: "https://open.spotify.com/search/")!
            search.percentEncodedPath += artist.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            guard let searchURL = search.url else { throw Failure("The Spotify search could not be built.") }
            do {
                _ = try await script("navigate", searchURL.absoluteString)
                usedChrome = true
            } catch {
                try Task.checkCancellation()
                _ = try await execute(.page(searchURL, browser: browser))
                return try await playVisibleResult(artist, search: searchURL)
            }
            let link: String?
            do {
                link = try await waitFor("artist-link", parameter: artist) { $0.hasPrefix("https://open.spotify.com/artist/") }
            } catch {
                if error.localizedDescription.hasPrefix("Sign in to Spotify") { throw error }
                return try await playVisibleResult(artist, search: searchURL)
            }
            guard let link else { throw Failure("Opened Spotify results. No verified artist match for \(artist).") }
            _ = try await script("navigate", link)
            guard try await waitFor("artist-play", parameter: artist, accept: { $0 == "clicked" }) != nil else {
                throw Failure("Opened the \(artist) artist page. Click Play in Spotify to start playback.")
            }
            var sample: SpotifyStatus?
            let confirmed = try await waitFor("status") { value in
                guard let status = self.decode(value), status.state == "playing",
                      !status.title.isEmpty, !status.progress.isEmpty,
                      status.artist.caseInsensitiveCompare(artist) == .orderedSame else { return false }
                defer { sample = status }
                return sample?.title == status.title && sample?.progress != status.progress
            }
            guard let confirmed, let status = decode(confirmed) else {
                throw Failure("Opened \(artist) in Spotify. Playback could not be verified. Check the player in Chrome.")
            }
            return "Spotify is playing \(status.title) by \(status.artist)."
        case .pause, .resume, .next:
            if !usedChrome && NSRunningApplication.runningApplications(withBundleIdentifier: chromeID).isEmpty {
                throw Failure("Open the Spotify Web Player in Chrome first.")
            }
            if AXIsProcessTrusted(), let app = NSRunningApplication.runningApplications(withBundleIdentifier: chromeID).first {
                // Selecting an existing tab does not require JavaScript from Apple Events.
                _ = try? await script("select")
                try Task.checkCancellation()
                return try await MediaAccessibility(pid: app.processIdentifier).transport(action)
            }
            let prior = decode(try await script("status"))
            let operation: String
            let expected: String
            switch action {
            case .pause: operation = "pause"; expected = "paused"
            case .next: operation = "next"; expected = "playing"
            default: operation = "resume"; expected = "playing"
            }
            let result = try await script(operation)
            guard result == "clicked" else {
                if result == "login" { throw Failure("Sign in to Spotify in Chrome first.") }
                throw Failure("Open Spotify in Chrome and select a track first.")
            }
            var sample: SpotifyStatus?
            let confirmed = try await waitFor("status") { value in
                guard let status = self.decode(value), status.state == expected else { return false }
                if expected == "paused" { return true }
                guard !status.title.isEmpty, !status.progress.isEmpty,
                      operation != "next" || status.title != prior?.title else { return false }
                defer { sample = status }
                return sample?.title == status.title && sample?.progress != status.progress
            }
            guard let confirmed, let status = decode(confirmed) else {
                throw Failure("Spotify playback could not be verified in Chrome.")
            }
            return expected == "paused" ? "Spotify is paused." : "Spotify is playing " + status.title + "."
        }
    }
}
