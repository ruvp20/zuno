import Foundation
#if os(macOS)
import AppKit
#elseif os(Windows)
import WinSDK
#endif

enum Host {
    static var name: String {
        #if os(macOS)
        return "macOS"
        #elseif os(Windows)
        return "Windows"
        #elseif os(Linux)
        return "Linux"
        #else
        return "Unsupported system"
        #endif
    }

    static var architecture: String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        #if os(macOS)
        var translated: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("sysctl.proc_translated", &translated, &size, nil, 0) == 0 && translated == 1 {
            return "Apple silicon (Rosetta)"
        }
        return "Intel x86_64"
        #else
        return "x86_64"
        #endif
        #else
        return "Other CPU"
        #endif
    }

    static var description: String { name + " · " + architecture }
}

#if !os(macOS)
func installedApps() -> [URL] {
    let fm = FileManager.default
    let environment = ProcessInfo.processInfo.environment
    #if os(Windows)
    let roots = ["APPDATA", "PROGRAMDATA"].compactMap { environment[$0] }.map {
        URL(fileURLWithPath: $0).appendingPathComponent("Microsoft/Windows/Start Menu/Programs")
    }
    let suffix = "lnk"
    #elseif os(Linux)
    let roots = ["/usr/share/applications", "/usr/local/share/applications",
                 fm.homeDirectoryForCurrentUser.path + "/.local/share/applications"].map { URL(fileURLWithPath: $0) }
    let suffix = "desktop"
    #else
    return []
    #endif
    #if os(Windows) || os(Linux)
    return roots.flatMap { directory -> [URL] in
        guard let entries = fm.enumerator(at: directory, includingPropertiesForKeys: nil,
                                          options: [.skipsHiddenFiles]) else { return [] }
        return entries.compactMap { entry in
            guard let url = entry as? URL, url.pathExtension.lowercased() == suffix else { return nil }
            return url
        }
    }
    #endif
}

func launch(_ plan: AppOpenPlan) async throws {
    try Task.checkCancellation()
    #if os(Linux)
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/gio")
    process.arguments = ["launch", plan.target.path]
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw CommandError.launchUnverified }
    #elseif os(Windows)
    let result = plan.target.path.withCString(encodedAs: UTF16.self) {
        ShellExecuteW(nil, nil, $0, nil, nil, SW_SHOWNORMAL)
    }
    guard Int(bitPattern: result) > 32 else { throw CommandError.launchUnverified }
    #else
    throw CommandError.unsupported
    #endif
}
#endif
