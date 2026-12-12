import AppKit
import CoreServices

enum FinderStep {
    case create(URL)
    case find(URL, downloadedYesterday: Bool)
    case move([FileSnapshot], into: URL?)
    case undo

    var needsApproval: Bool {
        if case .move = self { return true }
        return false
    }

    var preview: String? {
        guard case .move(let files, let destination) = self else { return nil }
        return (destination.map { "Move to " + $0.path } ?? "Move to Trash") +
            "\n" + files.map { $0.url.path }.joined(separator: "\n")
    }
}

struct FileSnapshot {
    let url: URL
    let identifier: NSObject

    init(_ url: URL) throws {
        let values = try url.resourceValues(forKeys: [.fileResourceIdentifierKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true,
              let identity = values.fileResourceIdentifier as? NSObject else {
            throw Failure("Only regular files are supported: " + url.lastPathComponent)
        }
        self.url = url
        identifier = identity
    }

    func check() throws {
        let current = try FileSnapshot(url)
        guard identifier == current.identifier else { throw Failure("The file changed: " + url.path) }
    }
}

@MainActor
final class FinderActions {
    private struct Receipt {
        let original: URL
        let moved: FileSnapshot
    }

    private let fm = FileManager.default
    private var receipts = [Receipt]()
    let roots: [String: URL]

    init(roots: [String: URL]? = nil) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.roots = roots ?? Dictionary(uniqueKeysWithValues: ["Desktop", "Documents", "Downloads"].map {
            ($0.lowercased(), home.appendingPathComponent($0, isDirectory: true))
        })
    }

    private func folder(_ scope: String) throws -> URL {
        guard let url = roots[scope.lowercased()], url.resolvingSymlinksInPath().path == url.path,
              try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw Failure("The requested Finder folder is unavailable.")
        }
        return url
    }

    private func finderSelection() throws -> [URL] {
        let source = """
        tell application id "com.apple.finder"
            with timeout of 5 seconds
                set paths to {}
                set selectedItems to selection
                if (count of selectedItems) > 20 then error "Select at most 20 files."
                repeat with selectedItem in selectedItems
                    set end of paths to URL of (contents of selectedItem)
                end repeat
                return paths
            end timeout
        end tell
        """
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        guard let result, error == nil else {
            throw Failure("Could not read the Finder selection. Select files in Finder and allow Zuno to control Finder when macOS asks.")
        }
        guard result.numberOfItems > 0 else { throw Failure("Select the files in Finder first.") }
        return (1...result.numberOfItems).compactMap { result.atIndex($0)?.stringValue }.compactMap {
            URL(string: $0)?.standardizedFileURL
        }
    }

    func prepare(_ action: FileAction, selection: [URL]? = nil) throws -> FinderStep {
        switch action {
        case .create(let name, let scope):
            let clean = name.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”"))
            guard !clean.isEmpty, ![".", ".."].contains(clean), !clean.contains("/"), !clean.contains(":"),
                  !clean.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
                throw Failure("Choose a single folder name.")
            }
            let target = try folder(scope).appendingPathComponent(clean, isDirectory: true)
            guard (try? target.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true else {
                throw Failure("A symbolic link already uses that folder name.")
            }
            return .create(target)
        case .findPDFs(let yesterday): return .find(try folder("downloads"), downloadedYesterday: yesterday)
        case .moveSelection(let scope, let pdfOnly):
            let destination = try folder(scope)
            let files = try snapshots(selection).filter { !pdfOnly || $0.url.pathExtension.lowercased() == "pdf" }
            guard !files.isEmpty else { throw Failure("Select the PDFs in Finder first.") }
            let names = Set(files.map { $0.url.lastPathComponent.lowercased() })
            guard names.count == files.count else { throw Failure("Two selected files have the same destination name.") }
            for file in files { try validate(file, destination: destination.appendingPathComponent(file.url.lastPathComponent)) }
            return .move(files, into: destination)
        case .trashSelection:
            return .move(try snapshots(selection), into: nil)
        case .undo:
            guard !receipts.isEmpty else { throw Failure("There is no recent Zuno file move or Trash action to undo.") }
            return .undo
        }
    }

    private func snapshots(_ selection: [URL]?) throws -> [FileSnapshot] {
        let selected = try selection ?? finderSelection()
        guard (1...20).contains(selected.count) else { throw Failure("Select between one and 20 files.") }
        return try selected.map { url in
            guard url.path == url.resolvingSymlinksInPath().path,
                  roots.values.contains(where: { url.path.hasPrefix($0.path + "/") }),
                  !url.pathComponents.contains(where: { $0.hasPrefix(".") }) else {
                throw Failure("Select regular files under Desktop, Documents, or Downloads.")
            }
            return try FileSnapshot(url)
        }
    }

    private func validate(_ file: FileSnapshot, destination: URL) throws {
        try file.check()
        guard !fm.fileExists(atPath: destination.path),
              (try? destination.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true,
              destination.deletingLastPathComponent().resolvingSymlinksInPath().path ==
                  destination.deletingLastPathComponent().path else {
            throw Failure("The destination is occupied or changed: " + destination.path)
        }
        let source = try file.url.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier as? NSObject
        let target = try destination.deletingLastPathComponent().resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier as? NSObject
        guard let source, source == target else { throw Failure("This move requires a single disk.") }
    }

    func execute(_ step: FinderStep) throws -> String {
        try Task.checkCancellation()
        switch step {
        case .create(let target):
            let parent = target.deletingLastPathComponent()
            guard parent.path == parent.resolvingSymlinksInPath().path else {
                throw Failure("The parent folder changed.")
            }
            if fm.fileExists(atPath: target.path) {
                let values = try target.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values.isDirectory == true, values.isSymbolicLink != true else {
                    throw Failure("Something already uses that name: " + target.path)
                }
                return "Folder already exists: " + target.path
            }
            try fm.createDirectory(at: target, withIntermediateDirectories: false)
            guard try target.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
                throw Failure("Could not verify the folder.")
            }
            return "Created " + target.path
        case .find(let scope, let yesterday):
            let urls = try fm.contentsOfDirectory(at: scope, includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]).filter { $0.pathExtension.lowercased() == "pdf" && (try? FileSnapshot($0)) != nil }
            let calendar = Calendar.current
            let day = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: .now))!
            let results = urls.filter { url in
                guard yesterday else { return true }
                guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL),
                      let dates = MDItemCopyAttribute(item, kMDItemDownloadedDate) as? [Date] else { return false }
                return dates.contains { calendar.isDate($0, inSameDayAs: day) }
            }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            let list = results.prefix(20).map(\.lastPathComponent).joined(separator: "\n")
            if results.isEmpty { return yesterday ? "No PDFs with a recorded download date of yesterday." : "No PDFs in Downloads." }
            return "\(results.count) matching PDF(s).\n" + list
        case .move(let files, let destination):
            var moved = [Receipt]()
            do {
                for file in files {
                    try Task.checkCancellation()
                    try file.check()
                    let target: URL
                    if let destination {
                        target = destination.appendingPathComponent(file.url.lastPathComponent)
                        try validate(file, destination: target)
                        try fm.moveItem(at: file.url, to: target)
                    } else {
                        var trashed: NSURL?
                        try fm.trashItem(at: file.url, resultingItemURL: &trashed)
                        guard let trashed else { throw Failure("macOS did not return the Trash location for " + file.url.lastPathComponent) }
                        target = trashed as URL
                    }
                    let snapshot = try FileSnapshot(target)
                    guard snapshot.identifier == file.identifier, !fm.fileExists(atPath: file.url.path) else {
                        throw Failure("Could not verify " + file.url.lastPathComponent)
                    }
                    moved.append(Receipt(original: file.url, moved: snapshot))
                }
            } catch {
                if !moved.isEmpty { receipts = moved }
                throw Failure(moved.map { "Moved " + $0.original.lastPathComponent }.joined(separator: "\n") +
                              (moved.isEmpty ? "" : "\n") + error.localizedDescription)
            }
            receipts = moved
            let action = destination == nil ? "Moved to Trash: " : "Moved: "
            return moved.map { action + $0.original.lastPathComponent }.joined(separator: "\n")
        case .undo:
            for receipt in receipts { try validate(receipt.moved, destination: receipt.original) }
            var names = [String]()
            while let receipt = receipts.first {
                do {
                    try Task.checkCancellation()
                    try validate(receipt.moved, destination: receipt.original)
                    try fm.moveItem(at: receipt.moved.url, to: receipt.original)
                    guard try FileSnapshot(receipt.original).identifier == receipt.moved.identifier else {
                        throw Failure("Could not verify restore: " + receipt.original.path)
                    }
                    receipts.removeFirst()
                    names.append("Restored " + receipt.original.lastPathComponent)
                } catch {
                    throw Failure((names + [error.localizedDescription]).joined(separator: "\n"))
                }
            }
            return names.joined(separator: "\n")
        }
    }
}
