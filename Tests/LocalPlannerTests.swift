import Foundation

@main
struct LocalPlannerTest {
    static func main() async throws {
        let catalog = Catalog()
        let request = "Would you bring up Chrome and take me over to swift.org"
        let steps = [LocalSuggestion(action: .openApp, target:"Chrome"), .init(action:.visitWebsite, target:"swift.org")]
        let plan = try await LocalPlanner.validate(steps, request:request, catalog:catalog)
        guard plan.steps.count == 2, case .open(let app) = plan.steps[0],
              case .page(let url, let browser) = plan.steps[1], app.target == browser,
              url.absoluteString == "https://swift.org" else { fatalError("Incorrect local proposal") }
        for (words, proposals) in [
            (request, [LocalSuggestion(action:.visitWebsite,target:"invented.example")]),
            ("don’t open Chrome", [LocalSuggestion(action:.openApp,target:"Chrome")]),
            ("visit file:///tmp", [LocalSuggestion(action:.visitWebsite,target:"file:///tmp")]),
            ("pause Spotify", Array(repeating:LocalSuggestion(action:.pauseSpotify,target:""), count:7))
        ] {
            let invalid = try? await LocalPlanner.validate(proposals, request:words, catalog:catalog)
            precondition(invalid == nil)
        }
        let invalid = try? JSONDecoder().decode(LocalSuggestions.self, from: Data(#"{"actions":[{"action":"shell","target":"example"}]}"#.utf8))
        precondition(invalid == nil)
        print("On-device plan validation, grounded targets and unsupported actions passed")
    }
}
