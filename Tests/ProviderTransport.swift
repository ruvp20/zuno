import Foundation

@main struct TransportTests {
    @MainActor static func main() async throws {
        let base = CommandLine.arguments[1]
        guard base.hasPrefix("http://127.0.0.1:") else { fatalError("Expected loopback fixture") }
        let client = LocalChat()
        UsageLog.clear()
        defer { UsageLog.clear() }
        for service in Service.allCases {
            let profile = ProviderProfile(service: service, base: base, model: "fixture", version: "v1")
            let names = try await client.models(profile: profile, key: "fixture")
            precondition(names == ["fixture"])
            let response = try await client.answer(profile: profile, instructions: "Fixture", prompt: "Hello",
                                                   key: "fixture", jpeg: Data([1,2,3]))
            precondition(response == "OK")
            let row = UsageLog.entries.first
            precondition(row?.input == 13 && row?.output == 7 && row?.cost == 0.25)
        }
        let classic = ProviderProfile(service: .azure, base: base, model: "fixture", version: "2024-10-21")
        let answer = try await client.answer(profile: classic, instructions: "Fixture", prompt: "Hello", key: "fixture")
        precondition(answer == "OK")
        precondition(UsageLog.entries.count == Service.allCases.count + 1)
        print("Loopback model discovery, image requests, chat, messages, Azure classic and usage passed")
    }
}
