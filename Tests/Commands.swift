import Foundation

@main
struct CommandTests {
    static func main() throws {
        for mode in IntelligenceMode.allCases {
            let route = try RequestRouter.route("open Search", mode: mode, provider: .compatible, allowActions: true)
            precondition(route == .local)
        }
        func route(_ text: String, _ mode: IntelligenceMode) -> RequestRouter.Decision? {
            try? RequestRouter.route(text, mode: mode, provider: .compatible, allowActions: true)
        }
        precondition(route("Explain gravity", .offline) == nil)
        precondition(route("Explain gravity", .first) == .answer)
        precondition(route("I want to open Notes", .maximum) == .proposal)
        precondition(route("open /bin/sh", .maximum) != .proposal)
        precondition(route("never open Notes", .maximum) == nil)
        precondition((try? AIWindowProposal.decode(#"{"action":"open","app":"Notes","reply":"","extra":true}"#)) == nil)
        precondition((try? AIWindowProposal.decode(#"{"action":"delete","app":"Notes","reply":""}"#)) == nil)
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
        let misheard = try Catalog.steps("open geitub and then minimise it", apps: apps, search: .off,
                                          spokenNames: SpokenNames.vocabulary())
        guard misheard.count == 2, case .open(let github) = misheard[0],
              case .minimize(let minimized, true) = misheard[1] else { fatalError("Spoken command routing failed") }
        precondition(github.target == apps[4] && minimized.target == github.target)
        for heard in ["GeetHub", "Guitab"] {
            let target = try resolve(heard, among: apps, spokenNames: SpokenNames.vocabulary())
            precondition(target.target == apps[4])
        }
        for (request, expected) in [("open chrime", apps[1]), ("open geethub dekstop", apps[4]),
                                    ("open geitub", apps[4]), ("could you pull up Termnial?", apps[5]),
                                    ("open up Googel Chrome", apps[1])] {
            let resolved = try targets(request)
            precondition(resolved == [expected], request)
        }
        let paired = try targets("open chrime then open geethub dekstop")
        precondition(paired == [apps[1], apps[4]])
        let exact = URL(fileURLWithPath: "/Fixtures/Chrime.app")
        let exactPlan = try resolve("chrime", among: apps + [exact])
        precondition(exactPlan.target == exact)
        do {
            _ = try resolve("chrime", among: apps + [URL(fileURLWithPath: "/Fixtures/Chrame.app")])
            fatalError("Tied fuzzy matches must ask for a more specific name")
        } catch CommandError.ambiguous { }
        precondition((try? targets("open /Chrime")) == nil)
        precondition((try? targets("open xyz")) == nil)
        let spokenTime = try Catalog.steps("Hey, Zuno, what time is it?", apps: apps, search: .off)
        guard spokenTime.count == 1, case .clock(date: false) = spokenTime[0] else {
            fatalError("A punctuated wake prefix should route to the local clock")
        }
        let polite = try Catalog.steps("Could you please restore Notes and then close Notes?", apps: apps, search: .off)
        guard polite.count == 2, case .minimize(let restored, false) = polite[0],
              case .quit(let closed) = polite[1] else { fatalError("Polite window commands failed") }
        precondition(restored.target == apps[2] && closed.target == apps[2])
        precondition(APIConfiguration.endpoint("https://provider.example/v1")?.path == "/v1/chat/completions")
        precondition(APIConfiguration.endpoint("http://provider.example/v1") == nil)
        precondition(APIConfiguration.endpoint("http://127.0.0.1:4000/v1") != nil)
        precondition(APIConfiguration.endpoint("https://user:pass@provider.example/v1") == nil)
        let vision = try LocalChat.body(model: "vision-fixture", instructions: "Describe the image", prompt: "What is this?", jpeg: Data([1, 2, 3]))
        let visionBody = try JSONSerialization.jsonObject(with: vision) as? [String: Any]
        let messages = visionBody?["messages"] as? [[String: Any]]
        let attachment = (messages?.last?["content"] as? [[String: Any]])?.last?["image_url"] as? [String: String]
        precondition(attachment?["url"] == "data:image/jpeg;base64,AQID")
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
        for phrase in ["Quit, GitHub", "Hey Zuno, quit, GitHub."] {
            let steps = try Catalog.steps(phrase, apps: apps, search: .off)
            guard steps.count == 1, case .quit(let github) = steps[0], github.target == apps[4] else {
                fatalError("Spoken quit lost its target")
            }
        }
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
        let chat = try AIWindowProposal.decode(#"{"action":"none","app":"","reply":"Hello Zuno"}"#)
        let reply = try chat.answer()
        precondition(chat.action == "none" && reply == "Hello Zuno")
        let action = try AIWindowProposal.decode(#"{"action":"open","app":"Notes","reply":""}"#)
        precondition(action.action == "open" && action.app == "Notes")
        precondition((try? AIWindowProposal.decode("open Notes")) == nil)
        print("Command, search, ambiguity and provider checks passed")
    }
}
