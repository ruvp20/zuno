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
        for heard in ["GeetHub", "Geet Hub", "Geet Hub Desktop", "Guitab"] {
            let target = try resolve(heard, among: apps, spokenNames: SpokenNames.vocabulary())
            precondition(target.target == apps[4])
        }
        for (request, expected) in [("open chrime", apps[1]), ("open geethub dekstop", apps[4]),
                                    ("open geitub", apps[4]), ("could you pull up Termnial?", apps[5]),
                                    ("open up Googel Chrome", apps[1])] {
            let resolved = try targets(request)
            precondition(resolved == [expected], request)
        }
        let launches = try Catalog.steps("Open Chrome and open GitHub", apps:apps, search:.off)
        let both = LaunchSummary([(1,.running("GitHub")), (0,.running("Chrome"))], plans: launches)
        precondition(both.failures.isEmpty && both.succeeded == [0,1] && both.receipts == ["Chrome","GitHub"])
        let partial = LaunchSummary([(1,.failed("Unavailable.")), (0,.running("Chrome"))], plans: launches)
        precondition(partial.succeeded == [0] && partial.receipts == ["Chrome"])
        precondition(partial.failures == ["Couldn’t open GitHub Desktop. Unavailable."])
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
        precondition(normalizedCommand("what  time is it?") == "what time is it")
        precondition(normalizedCommand("open\tGitHub  Desktop") == "open GitHub Desktop")
        precondition((try? targets("open Chrome\nopen Notes")) == nil)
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
        precondition(normalizedCommand("open Zuno") == "open Zuno")
        precondition(normalizedCommand("Zunology, open Chrome") == "Zunology, open Chrome")
        precondition(route(normalizedCommand("Zuno, don't open Chrome"), .first) == nil)
        for phrase in ["Open Chrome and go to Spotify and play Karan Aujla",
                       "Zuno, open Chrome, go to Spotify and play Karan Aujla.",
                       "Hey Zuno. Zuno, open Chrome go to Spotify and play Karanujla",
                       "Zuno open Chrome go to Spotify and play Karan Ujla",
                       "open chrome and go to spotify/karanaujla",
                       "Open Chrome. Go to Spotify. Play Karan Aujla.",
                       "Open Chrome, um, go to Spotify, then play Karan Aujla",
                       "Open Chrome go to Spotify play Karan Aujla",
                       "open Chrome and go to spotify.com and play music by Karan Aujla"] {
            let input = IntentClassifier.canonical(normalizedCommand(phrase))
            for mode in IntelligenceMode.allCases {
                let decision = try RequestRouter.route(input, mode: mode, provider: .apple, allowActions: false)
                precondition(decision == .local, phrase)
            }
            let resolved = Schedule.executionSteps(try Catalog.steps(input, apps: apps, search: .off))
            guard resolved.count == 2, case .open(let first) = resolved[0], first.target == apps[1],
                  case .spotify(.play("Karan Aujla"), let browser) = resolved[1], browser == apps[1] else {
                fatalError("Incorrect Spotify workflow: " + phrase)
            }
            precondition(Schedule.batches(resolved, request:phrase) == [[0],[1]])
        }
        for (url, label, valid) in [("https://open.spotify.com/artist/a123", "Karan Aujla", true),
                                    ("https://open.spotify.com/artist/a123", "Best of Karan Aujla", false),
                                    ("https://open.spotify.com/track/a123", "Karan Aujla", false),
                                    ("https://open.spotify.com.example/artist/a123", "Karan Aujla", false)] {
            precondition(SpotifyTarget.matches(url: URL(string: url)!, label: label, artist: "Karan Aujla") == valid)
        }
        for (words, expected) in [("Hey Zuno, pause Spotify.", SpotifyAction.pause), ("pause the music", .pause),
                                  ("resume", .resume), ("continue playback", .resume), ("unpause Spotify", .resume),
                                  ("stop the music", .pause), ("play the next song", .next), ("skip", .next), ("skip this song", .next), ("next track on Spotify", .next)] {
            precondition(route(normalizedCommand(words), .offline) == .local)
            let steps = try Catalog.steps(words, apps: apps, search: .off)
            guard steps.count == 1, case .spotify(let action, _) = steps[0], action == expected else { fatalError(words) }
        }
        for words in ["Open Chrome youtube.com and play Ashke by Karan Aujla.", "open chrome YouTube dot com and play Ashke by Karan Aujla",
                      "Open Chrome and go to YouTube and play Ashke by Karan Aujla", "open Chrome then play Ashke by Karan Aujla on YouTube"] {
            let steps = Schedule.executionSteps(try Catalog.steps(words, apps:apps, search:.off))
            guard steps.count == 2, case .open(let chrome) = steps[0], chrome.target == apps[1],
                  case .youtube("Ashke by Karan Aujla", let target) = steps[1], target == apps[1] else { fatalError(words) }
        }
        precondition(route("stop the music", .offline) == .local)
        precondition(route("stop", .maximum) == nil)
        precondition(route("stop opening apps", .maximum) == nil)
        let noDesktop = Schedule.executionSteps(try Catalog.steps("Open Spotify and play Diljit Dosanjh.", apps:apps, search:.off))
        guard noDesktop.count == 1, case .spotify(.play("Diljit Dosanjh"), nil) = noDesktop[0] else { fatalError("Spotify web fallback") }
        let searchBrowser = Schedule.executionSteps(try Catalog.steps("Open search go to youtube.com and play Diljit Dosanjh.", apps:apps, search:.off))
        guard searchBrowser.count == 2, case .youtube("Diljit Dosanjh", let browser) = searchBrowser[1], browser == apps[0] else { fatalError("Search context lost") }
        let arbitrary = try Catalog.steps("Open Chrome docs.swift.org/swift-book/", apps:apps, search:.off)
        guard arbitrary.count == 2, case .page(let page, let chrome) = arbitrary[1],
              page.absoluteString == "https://docs.swift.org/swift-book/", chrome == apps[1] else { fatalError() }
        precondition(MediaSite.matches("ASHKE (Official Video) Karan Aujla | Mxrci", query:"Ashke by Karan Aujla"))
        precondition(!MediaSite.matches("ASHKE Karan Aujla cover", query:"Ashke by Karan Aujla"))
        precondition(!MediaSite.youtube(URL(string:"https://youtube.com.example.com")!))
        let unrelated = try Catalog.steps("Open Chrome and go to example.com then play Karan Aujla", apps:apps, search:.off)
        precondition(Schedule.executionSteps(unrelated).count == 3)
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
        var context = RequestContext()
        let now = Date()
        context.remember(.open(AppOpenPlan(target: apps[1])), now: now)
        context.remember(.open(AppOpenPlan(target: apps[2])), now: now)
        let pair = try Catalog.steps("put them side by side", apps: apps, search: .off, recent: context.recent(now: now))
        guard case .place(let left, true) = pair[0], case .place(let right, false) = pair[1],
              left.target == apps[1], right.target == apps[2] else { fatalError("Wrong previous targets") }
        precondition(context.recent(now: now.addingTimeInterval(121)).isEmpty)
        let follow = try Catalog.steps("minimize it", apps: apps, search: .off, recent: context.recent(now: now))
        guard case .minimize(let target, true) = follow.first, target.target == apps[2] else { fatalError("Wrong context") }
        let ordered = IntentClassifier.canonical("Fire up Chrome, then stash away Notes")
        let routed = try RequestRouter.route(ordered, mode: .offline, provider: .rules, allowActions: false)
        let compoundIntent = try Catalog.steps(ordered, apps: apps, search: .off)
        guard routed == .local, compoundIntent.count == 2, case .open = compoundIntent[0], case .minimize(_, true) = compoundIntent[1] else { fatalError("Compound intent lost") }
        for text in ["never fire up Chrome", "do not shut down Notes", "how do I switch to Notes", "fire away Chrome"] {
            precondition(IntentClassifier.canonical(text) == text)
        }
        context.remember(.open(AppOpenPlan(target: apps[1])), now: now.addingTimeInterval(110))
        let valid = context.recent(now: now.addingTimeInterval(125))
        precondition(valid.count == 1)
        let nav = try Catalog.steps("go to spotify.com", apps: apps, search: .off, recent: valid)
        guard case .page(_, let recentBrowser) = nav.first, recentBrowser == apps[1] else { fatalError("Lost browser") }
        let rows = [["title":"Work","text":"open Notes and open Chrome"]]
        let work = try Workflow.expand("run my work", rows: rows)
        precondition((try? Workflow.expand("run my work", rows: rows + rows)) == nil)
        let steps = try Catalog.steps(work, apps: apps, search: .off)
        precondition(Schedule.batches(steps, request: work) == [[0,1]])
        precondition(Schedule.batches(steps, request: "open Notes then open Chrome") == [[0],[1]])
        let plan = try AIWindowProposal.plan(#"[{"action":"open","app":"Notes","reply":""},{"action":"minimize","app":"Notes","reply":""}]"#)
        precondition(plan.count == 2)
        precondition((try? AIWindowProposal.plan("[]")) == nil)
        precondition((try? AIWindowProposal.plan(#"[{"action":"open","app":"Notes","reply":""},{"action":"delete","app":"Notes","reply":""}]"#)) == nil)
        for service in Service.allCases {
            let profile = ProviderProfile(service: service, base: service.base.isEmpty ? "https://example.invalid/v1" : service.base, model: "test", version: "v1")
            let request = try profile.request(instructions: "Answer", prompt: "Hello", jpeg: Data([1,2]), key: "fixture")
            precondition(request.url?.path.hasSuffix(service.usesMessages ? "/messages" : "/chat/completions") == true)
            precondition(profile.modelsURL?.path.hasSuffix("/models") == true)
            let field = service.usesMessages ? "x-api-key" : service == .azure ? "api-key" : "Authorization"
            precondition(request.value(forHTTPHeaderField: field)?.contains("fixture") == true)
            let metrics = UsageEntry(profile: profile, data: Data(#"{"usage":{"prompt_tokens":13,"completion_tokens":7,"cost":0.25}}"#.utf8), elapsed: 70)
            precondition(metrics.input == 13 && metrics.output == 7 && metrics.cost == 0.25)
            precondition(UsageEntry(profile: profile, data: nil, elapsed: 1).cost == nil)
        }
        let message = try LocalChat.decode(Data(#"{"content":[{"type":"text","text":"hello"}]}"#.utf8))
        precondition(message == "hello")
        print("Context, workflow, execution order, proposals, usage and \(Service.allCases.count) provider request formats passed")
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
