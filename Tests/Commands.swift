import Foundation

@main
struct CommandTests {
    static func main() throws {
        let names = ["Search", "Google Chrome", "Notes", "Art and Design", "GitHub Desktop", "Terminal"]
        let apps = names.map { URL(fileURLWithPath: "/Fixtures/\($0).app") }
        func targets(_ text: String) throws -> [URL] {
            try Catalog.resolveAll(text, apps: apps).map(\.target)
        }
        for text in ["Hey ION, open Search.", "Bring up my Search browser", "Get Search running", "Launch Search"] {
            let result = try targets(text)
            precondition(result == [apps[0]], text)
        }
        let compound = try targets("Open Chrome, then open Notes and open Chrome")
        precondition(compound == [apps[1], apps[2]])
        let single = try targets("open Art and Design")
        precondition(single == [apps[3]])
        for text in ["don't open Notes", "search for Notes", "open /bin/sh", "open Notes and open Missing", "open Search and quit Notes"] {
            precondition((try? targets(text)) == nil, text)
        }
        for request in ["open GitHub", "Open Git Hub", "open GitHub app", "open GitHub Desktop"] {
            let resolved = try targets(request)
            precondition(resolved == [apps[4]], request)
        }
        let spoken = try targets("open GitHub, and then open notes.")
        precondition(spoken == [apps[4], apps[2]])
        let list = try targets("Open Chrome, Terminal and GitHub")
        precondition(list == [apps[1], apps[5], apps[4]])
        let reversed = try targets("Open Notes after open Chrome")
        precondition(reversed == [apps[1], apps[2]])
        let mixed = try Catalog.steps("Open Chrome and open Spotify then search for C++ and Swift", apps: apps, search: .duck)
        guard mixed.count == 3, case .page(let site, let browser) = mixed[1],
              case .page(let query, let target) = mixed[2] else { fatalError("Browser context lost") }
        precondition(site.host == "open.spotify.com" && browser == apps[1] && target == browser)
        precondition(query.absoluteString.contains("C%2B%2B%20and%20Swift"))
        let windows = try Catalog.steps("Open Notes then put it on the left and Chrome on the right", apps: apps, search: .off)
        guard windows.count == 3, case .place(let notes, true) = windows[1],
              case .place(let chrome, false) = windows[2] else { fatalError("Window plan failed") }
        precondition(notes.target == apps[2] && chrome.target == apps[1])
        let spotify = try Catalog.steps("Open Chrome and got to spotify.com then play Drake music", apps: apps, search: .off)
        guard spotify.count == 3, case .page(let domain, let chosen) = spotify[1],
              case .spotify(.play("Drake"), let playback) = spotify[2] else { fatalError("Spotify workflow failed") }
        precondition(domain.host == "spotify.com" && chosen == apps[1] && playback == chosen)
        let quit = try Catalog.steps("Open Notes, then close it", apps: apps, search: .off)
        guard quit.count == 2, case .quit(let app) = quit[1] else { fatalError("Quit workflow failed") }
        precondition(app.target == apps[2])
        let finder = try Catalog.steps("Open Notes and create a folder called Projects on Desktop", apps: apps, search: .off)
        guard finder.count == 2, case .files(.create("Projects", scope: "Desktop")) = finder[1] else {
            fatalError("Finder workflow failed")
        }
        let duplicate = URL(fileURLWithPath: "/Other/Search.app")
        precondition((try? resolve("Search", among: apps + [duplicate])) == nil)
        precondition((try? SearchEngine.off.url(for: "query")) == nil)
        let url = try SearchEngine.duck.url(for: "C++ & Swift")
        precondition(url.absoluteString == "https://duckduckgo.com/?q=C%2B%2B%20%26%20Swift")
        let data = Data(#"{"choices":[{"message":{"content":"hello"}}]}"#.utf8)
        let answer = try LocalChat.decode(data)
        precondition(answer == "hello")
        precondition((try? LocalChat.decode(Data("{}".utf8))) == nil)
        print("Command, search, ambiguity and provider checks passed")
    }
}
