import Foundation

enum RequestRouter {
    enum Decision { case help, local, proposal, answer }

    static func route(_ input: String, mode: IntelligenceMode, provider: Provider,
                      allowActions: Bool) throws -> Decision {
        guard !input.isEmpty, input.count <= 4000, !input.contains("\n") else {
            throw CommandError.unsupported
        }
        if ["hi", "hello", "hey zuno", "help"].contains(input.lowercased()) { return .help }
        if SpotifyAction.transport(input) != nil { return .local }
        if input.range(of: #"(?i)^(?:don't|do not|never|cancel|stop)\b"#, options: .regularExpression) != nil {
            throw Failure("No action taken.")
        }
        if Catalog.isCommand(input) { return .local }
        guard mode.permits(provider) else {
            throw Failure("Try a supported local command, or select an available model in Intelligence.")
        }
        if mode == .maximum, provider == .compatible, allowActions,
           input.range(of: #"(?i)\b(?:open|launch|bring up|minimi[sz]e|restore|pull up|start)\b"#,
                       options: .regularExpression) != nil {
            return .proposal
        }
        return .answer
    }
}
