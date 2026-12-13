import Foundation
import FoundationModels

// The model only supplies slots. Native validation and user review happen
// before the same executor used for direct commands can receive a step.
enum LocalIntent: String, CaseIterable, Decodable {
    case openApp, minimizeApp, restoreApp, visitWebsite, youtubeVideo, spotifyArtist
    case pauseSpotify, resumeSpotify, skipSpotify
}

struct LocalSuggestion: Decodable {
    var action: LocalIntent
    var target: String
}

struct LocalSuggestions: Decodable {
    var actions: [LocalSuggestion]
}

struct ReviewedPlan {
    let steps: [Step]
    let labels: [String]
}

enum LocalPlanner {
    static func eligible(_ input: String) -> Bool {
        guard (2...600).contains(input.count), !input.contains(where: { $0.isNewline }),
              input.range(of: #"(?i)\b(?:never|not|don't|don’t|cancel|instead of|except|delete|trash|remove|terminate|quit|shutdown|sudo)\b"#, options:.regularExpression) == nil
        else { return false }
        return true
    }

    static func suggest(_ input: String) async throws -> [LocalSuggestion] {
        guard eligible(input), SystemLanguageModel.default.isAvailable else { return [] }
        let model = LanguageModelSession(instructions: """
        Translate a direct request to control apps, media or browsing into ordered actions.
        Do not answer or execute. Return no actions for questions, negations, ambiguous or unsupported tasks.
        Copy target words verbatim. Never invent a URL. Use visitWebsite only for an explicit domain.
        For playing on YouTube return youtubeVideo with the song and artist, without a separate homepage.
        For skipping, pausing or continuing music use a Spotify control with an empty target.
        Include openApp for an explicitly named browser such as Chrome.
        """)
        let action = DynamicGenerationSchema(name: "Action", properties: [
            .init(name: "action", schema: .init(name: "Intent", anyOf: LocalIntent.allCases.map(\.rawValue))),
            .init(name: "target", description: "Exact words from request or empty for controls", schema: .init(type: String.self))
        ])
        let schema = try GenerationSchema(root: .init(name: "Plan", properties: [
            .init(name: "actions", description: "Ordered actions, empty for questions", schema: .init(arrayOf: action, maximumElements: 6))
        ]), dependencies: [])
        let result = try await model.respond(to: input, schema: schema,
                                             options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 320))
        return try JSONDecoder().decode(LocalSuggestions.self, from: Data(result.content.jsonString.utf8)).actions
    }

    static func validate(_ items: [LocalSuggestion], request: String, catalog: Catalog) async throws -> ReviewedPlan {
        guard eligible(request), (1...6).contains(items.count) else { throw CommandError.unsupported }
        var steps = [Step](), labels = [String]()
        var browser: URL?
        for item in items {
            let name = item.target.trimmingCharacters(in:.whitespacesAndNewlines)
            guard name.count <= 180, !name.contains(where: { $0.isNewline }),
                  name.isEmpty || request.localizedCaseInsensitiveContains(name) else { throw CommandError.unsupported }
            switch item.action {
            case .openApp, .minimizeApp, .restoreApp:
                guard SpokenNames.valid(name) else { throw CommandError.unsupported }
                let app = try await catalog.app(name)
                let actual = app.target.deletingPathExtension().lastPathComponent
                if item.action == .openApp {
                    if ["Google Chrome","Safari","Firefox","Arc","Microsoft Edge","Brave Browser"].contains(actual) {
                        browser = app.target
                    }
                    steps.append(.open(app))
                    labels.append("Open " + actual)
                } else {
                    steps.append(.minimize(app, minimized: item.action == .minimizeApp))
                    labels.append((item.action == .minimizeApp ? "Minimize " : "Restore ") + actual)
                }
            case .visitWebsite:
                guard name.wholeMatch(of: /(?i)(?:https?:\/\/)?(?:[a-z0-9-]+\.)+[a-z]{2,}(?:\/[^\s]*)?/) != nil,
                      let url = URL(string: name.contains("://") ? name : "https://" + name),
                      url.host != nil, url.user == nil, url.password == nil else { throw CommandError.unsupported }
                steps.append(.page(url, browser: browser))
                labels.append("Visit " + url.absoluteString)
            case .youtubeVideo, .spotifyArtist:
                guard !name.isEmpty else { throw CommandError.unsupported }
                if item.action == .youtubeVideo {
                    steps.append(.youtube(name, browser: browser))
                    labels.append("Play on YouTube · " + name)
                } else {
                    steps.append(.spotify(.play(name), browser: browser))
                    labels.append("Play Spotify artist · " + name)
                }
            case .pauseSpotify, .resumeSpotify, .skipSpotify:
                guard name.isEmpty else { throw CommandError.unsupported }
                let action: SpotifyAction = item.action == .pauseSpotify ? .pause : item.action == .resumeSpotify ? .resume : .next
                steps.append(.spotify(action, browser:nil))
                labels.append(action == .pause ? "Pause Spotify" : action == .resume ? "Resume Spotify" : "Skip Spotify track")
            }
        }
        return ReviewedPlan(steps: steps, labels: labels)
    }
}
