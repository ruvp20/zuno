import Foundation

@main struct RoutingBenchmark {
    static func main() async throws {
        let catalog = Catalog()
        let baseline = [("open Search", "Search"), ("bring up Search browser","Search"),
                        ("open Chrome","Google Chrome"), ("open GitHub","GitHub Desktop"),
                        ("open chrime","Google Chrome"), ("open geethub dekstop","GitHub Desktop")]
        let semantic = [("spin up Chrome","Google Chrome"), ("jump to GitHub","GitHub Desktop"),
                        ("fire up Search","Search"), ("hop to Notes","Notes"),
                        ("stash away Chrome","Google Chrome"), ("bring Notes back","Notes")]
        for (label, corpus) in [("rules",baseline), ("semantic",semantic)] {
            var times = [Double]()
            var failures = 0
            for round in 0...30 {
                for (phrase, expected) in corpus {
                    let start = DispatchTime.now().uptimeNanoseconds
                    let input = IntentClassifier.canonical(normalizedCommand(phrase))
                    let route = try RequestRouter.route(input, mode: .maximum, provider: .compatible, allowActions: true)
                    guard route == .local else { throw Failure("Unexpected provider route for " + phrase) }
                    let steps = try await catalog.plan(input)
                    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
                    if round > 0 { times.append(elapsed) }
                    else if phrase == corpus[0].0 { print(label, "first ms", elapsed) }
                    let target: AppOpenPlan
                    switch steps.first {
                    case .open(let app) where !phrase.contains("away") && !phrase.contains("back"): target = app
                    case .minimize(let app, let flag) where flag == phrase.contains("away"): target = app
                    default: failures += 1; continue
                    }
                    if steps.count != 1 || target.target.deletingPathExtension().lastPathComponent != expected { failures += 1 }
                }
            }
            times.sort()
            print(label, times.count, "warm ms median", times[times.count/2], "p95", times[(times.count*95-1)/100],
                  "max", times.last!, "failures", failures)
            guard failures == 0 else { throw Failure("Incorrect target") }
        }
    }
}
