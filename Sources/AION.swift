#if os(macOS)
import AppKit
#endif
import Foundation

struct AppOpenPlan: Encodable {
    let skill = "app.open"
    let target: URL

    enum CodingKeys: String, CodingKey { case skill, target }
}

enum CommandError: LocalizedError {
    case unsupported, missing(String), ambiguous(String), launchUnverified

    var errorDescription: String? {
        switch self {
        case .unsupported: return "Supported commands are “open <app>” and “bring up <app>”."
        case .missing(let name): return "No installed app matched “\(name)”."
        case .ambiguous(let name): return "More than one installed app matched “\(name)”."
        case .launchUnverified: return "The system did not confirm that the requested app is running."
        }
    }
}

func normalizedCommand(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: #"(?i)^(?:hey (?:aion|ion|jarvis)[, ]+)?(?:please |can you |could you )?"#,
                              with: "", options: .regularExpression)
        .replacingOccurrences(of: #"[.?!]+$"#, with: "", options: .regularExpression)
}

func appName(in text: String) throws -> String {
    let command = normalizedCommand(text)
    let lower = command.lowercased()
    var target = ""
    if lower.hasPrefix("get "), lower.hasSuffix(" running"), command.count > 12 {
        target = String(command.dropFirst(4).dropLast(8))
    } else if let prefix = ["open ", "bring up ", "launch ", "start "].first(where: lower.hasPrefix) {
        target = String(command.dropFirst(prefix.count))
    }
    if target.lowercased().hasPrefix("my ") { target = String(target.dropFirst(3)) }
    target = target.trimmingCharacters(in: .whitespaces)
    guard !target.isEmpty else { throw CommandError.unsupported }
    return target
}

func resolve(_ name: String, among apps: [URL]) throws -> AppOpenPlan {
    func matches(_ candidate: String) -> [URL] {
        apps.filter { app in
            #if os(macOS)
            let bundle = Bundle(url: app)
            let names = [app.deletingPathExtension().lastPathComponent,
                         bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String,
                         bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String]
            #else
            var names: [String?] = [app.deletingPathExtension().lastPathComponent]
            #if os(Linux)
            if let contents = try? String(contentsOf: app, encoding: .utf8),
               let line = contents.split(separator: "\n").first(where: { $0.hasPrefix("Name=") }) {
                names.append(String(line.dropFirst(5)))
            }
            #endif
            #endif
            return names.compactMap { $0 }.contains {
                $0.compare(candidate, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }
        }
    }

    var choices = matches(name)
    if choices.isEmpty, name.lowercased().hasSuffix(" browser") {
        choices = matches(String(name.dropLast(" browser".count)))
    }
    if choices.isEmpty {
        let aliases = ["chrome": "Google Chrome", "vs code": "Visual Studio Code",
                       "vscode": "Visual Studio Code", "github": "GitHub Desktop",
                       "git hub": "GitHub Desktop", "git hub desktop": "GitHub Desktop",
                       "code": "Visual Studio Code", "terminal app": "Terminal",
                       "settings": "System Settings", "my editor": UserDefaults.standard.string(forKey: "editor") ?? "",
                       "editor": UserDefaults.standard.string(forKey: "editor") ?? ""]
        let key = name.lowercased().replacingOccurrences(of: #" (app|browser)$"#, with: "", options: .regularExpression)
        if let fullName = aliases[key], !fullName.isEmpty { choices = matches(fullName) }
        if choices.isEmpty, key != name.lowercased() { choices = matches(key) }
    }
    guard let target = choices.first else { throw CommandError.missing(name) }
    guard choices.count == 1 else { throw CommandError.ambiguous(name) }
    return AppOpenPlan(target: target)
}

#if os(macOS)
func installedApps() -> [URL] {
    let files = FileManager.default
    let directories = ["/Applications", "/System/Applications", "/System/Library/CoreServices",
                       "/System/Cryptexes/App/System/Applications",
                       files.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path]
    var apps = Set<URL>()
    for path in directories {
        guard let entries = files.enumerator(at: URL(fileURLWithPath: path),
                                             includingPropertiesForKeys: [.isDirectoryKey],
                                             options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
        for case let item as URL in entries where item.pathExtension.lowercased() == "app" {
            let url = item.resolvingSymlinksInPath().standardizedFileURL
            if Bundle(url: url)?.bundleIdentifier != nil { apps.insert(url) }
        }
    }
    return Array(apps)
}

#endif

struct Receipt: Encodable {
    let status: String
    let plan: AppOpenPlan
}

#if os(macOS)
@MainActor
func launch(_ plan: AppOpenPlan) async throws {
    try Task.checkCancellation()
    if let running = NSWorkspace.shared.runningApplications.first(where: {
        !$0.isTerminated && $0.bundleURL?.resolvingSymlinksInPath().path == plan.target.path
    }) {
        if running.isActive || running.activate() { return }
        throw CommandError.launchUnverified
    }
    let app = try await NSWorkspace.shared.openApplication(
        at: plan.target, configuration: NSWorkspace.OpenConfiguration()
    )
    guard !app.isTerminated,
          app.bundleURL?.resolvingSymlinksInPath().standardizedFileURL.path == plan.target.path
    else { throw CommandError.launchUnverified }
}

#endif

#if !ION_APP
@main
struct AION {
    @MainActor
    static func main() async {
        var arguments = Array(CommandLine.arguments.dropFirst())
        if arguments == ["--platform"] { print(Host.description); return }
        let dryRun = arguments.first == "--dry-run"
        if dryRun { arguments.removeFirst() }

        do {
            let plans = try Catalog.resolveAll(arguments.joined(separator: " "), apps: installedApps())
            for plan in plans {
                if !dryRun { try await launch(plan) }
                #if os(macOS)
                let status = "launched"
                #else
                let status = "requested"
                #endif
                let receipt = Receipt(status: dryRun ? "planned" : status, plan: plan)
                print(String(decoding: try JSONEncoder().encode(receipt), as: UTF8.self))
            }
        } catch {
            FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
            exit(EXIT_FAILURE)
        }
    }
}
#endif
