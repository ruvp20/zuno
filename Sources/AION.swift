import AppKit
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
        case .launchUnverified: return "macOS did not confirm that the requested app is running."
        }
    }
}

func appName(in text: String) throws -> String {
    let command = text.trimmingCharacters(in: .whitespacesAndNewlines)
    for prefix in ["open ", "bring up "] where command.lowercased().hasPrefix(prefix) {
        let name = String(command.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        if !name.isEmpty { return name }
    }
    throw CommandError.unsupported
}

func resolve(_ name: String, among apps: [URL]) throws -> AppOpenPlan {
    func matches(_ candidate: String) -> [URL] {
        apps.filter { app in
            let bundle = Bundle(url: app)
            let names = [app.deletingPathExtension().lastPathComponent,
                         bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String,
                         bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String]
            return names.compactMap { $0 }.contains {
                $0.compare(candidate, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }
        }
    }

    var choices = matches(name)
    if choices.isEmpty, name.lowercased().hasSuffix(" browser") {
        choices = matches(String(name.dropLast(" browser".count)))
    }
    guard let target = choices.first else { throw CommandError.missing(name) }
    guard choices.count == 1 else { throw CommandError.ambiguous(name) }
    return AppOpenPlan(target: target)
}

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

struct Receipt: Encodable {
    let status: String
    let plan: AppOpenPlan
}

@main
struct AION {
    @MainActor
    static func main() async {
        var arguments = Array(CommandLine.arguments.dropFirst())
        let dryRun = arguments.first == "--dry-run"
        if dryRun { arguments.removeFirst() }

        do {
            let name = try appName(in: arguments.joined(separator: " "))
            let plan = try resolve(name, among: installedApps())
            if !dryRun {
                let app = try await NSWorkspace.shared.openApplication(
                    at: plan.target, configuration: NSWorkspace.OpenConfiguration()
                )
                guard !app.isTerminated,
                      app.bundleURL?.resolvingSymlinksInPath().standardizedFileURL.path == plan.target.path
                else { throw CommandError.launchUnverified }
            }
            let receipt = Receipt(status: dryRun ? "planned" : "launched", plan: plan)
            let data = try JSONEncoder().encode(receipt)
            print(String(decoding: data, as: UTF8.self))
        } catch {
            FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
            exit(EXIT_FAILURE)
        }
    }
}
