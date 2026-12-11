import Foundation

@main @MainActor
struct FinderTests {
    static func main() throws {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: scratch) }
        let desktop = scratch.appendingPathComponent("Desktop")
        let documents = scratch.appendingPathComponent("Documents")
        for url in [desktop, documents] { try fm.createDirectory(at: url, withIntermediateDirectories: false) }
        let finder = FinderActions(roots: ["desktop":desktop,"documents":documents,"downloads":desktop])
        let file = desktop.appendingPathComponent("test.pdf")
        try Data("test PDF fixture".utf8).write(to: file)
        let folders = try finder.prepare(.create("Projects", scope: "Desktop"))
        _ = try finder.execute(folders)
        precondition(fm.fileExists(atPath: desktop.appendingPathComponent("Projects").path))
        let matches = try finder.execute(finder.prepare(.findPDFs(downloadedYesterday: false)))
        precondition(matches.contains("test.pdf"))
        let plan = try finder.prepare(.moveSelection(scope: "Documents", pdfOnly: true), selection: [file])
        precondition(plan.needsApproval && plan.preview?.contains(file.path) == true)
        let target = documents.appendingPathComponent("test.pdf")
        try Data("collision".utf8).write(to: target)
        precondition((try? finder.execute(plan)) == nil && fm.fileExists(atPath: file.path))
        try fm.removeItem(at: target)
        _ = try finder.execute(plan)
        precondition(fm.fileExists(atPath: target.path) && !fm.fileExists(atPath: file.path))
        _ = try finder.execute(finder.prepare(.undo))
        precondition(fm.fileExists(atPath: file.path) && !fm.fileExists(atPath: target.path))
        let trash = try finder.prepare(.trashSelection, selection: [file])
        _ = try finder.execute(trash)
        precondition(!fm.fileExists(atPath: file.path))
        _ = try finder.execute(finder.prepare(.undo))
        precondition(fm.fileExists(atPath: file.path))
        print("Folder creation, PDF search, collision protection, move, Trash, and restore passed")
    }
}
