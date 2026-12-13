import AppKit
import ApplicationServices

@MainActor
func execute(_ step: Step) async throws -> String {
    try Task.checkCancellation()
    switch step {
    case .open(let plan):
        try await launch(plan)
        return plan.target.deletingPathExtension().lastPathComponent + " is running."
    case .quit(let plan):
        guard let app = NSWorkspace.shared.runningApplications.first(where: {
            !$0.isTerminated && $0.bundleURL?.resolvingSymlinksInPath().path == plan.target.path
        }) else { return plan.target.deletingPathExtension().lastPathComponent + " was already closed." }
        return try await quit(app)
    case .quitBrowsers(let keep):
        return try await quitBrowsers(except: keep)
    case .youtube: throw Failure("YouTube requires the workflow executor.")
    case .spotify:
        throw Failure("Spotify requires the workflow executor.")
    case .files:
        throw Failure("Finder requires the workflow executor.")
    case .page(let url, let browser):
        if let browser {
            let app = try await NSWorkspace.shared.open([url], withApplicationAt: browser, configuration: .init())
            guard app.bundleURL?.resolvingSymlinksInPath().path == browser.path else { throw CommandError.launchUnverified }
        } else if !NSWorkspace.shared.open(url) { throw Failure("Check your default browser in System Settings.") }
        return "Sent the page to " + (browser?.deletingPathExtension().lastPathComponent ?? "your default browser") + "."
    case .clock(let date):
        return date ? Date.now.formatted(date: .complete, time: .omitted) : Date.now.formatted(date: .omitted, time: .shortened)
    case .minimize(let plan, let minimized):
        let name = plan.target.deletingPathExtension().lastPathComponent
        guard AXIsProcessTrusted() else { throw Failure("Allow Zuno in Privacy & Security → Accessibility to manage windows.") }
        guard let app = NSWorkspace.shared.runningApplications.first(where: {
            !$0.isTerminated && $0.bundleURL?.resolvingSymlinksInPath().path == plan.target.path
        }) else { throw Failure(name + " is not running.") }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.5)
        let attribute = kAXMinimizedAttribute as CFString
        var raw: CFTypeRef?
        AXUIElementCopyAttributeValue(root, kAXFocusedWindowAttribute as CFString, &raw)
        var choices: [AXUIElement] = []
        if let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() { choices.append(raw as! AXUIElement) }
        if choices.isEmpty || !minimized {
            AXUIElementCopyAttributeValue(root, kAXWindowsAttribute as CFString, &raw)
            choices += raw as? [AXUIElement] ?? []
        }
        func isMinimized(_ window: AXUIElement) -> Bool? {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(window, attribute, &value) == .success else { return nil }
            return value as? Bool
        }
        guard let window = choices.first(where: { isMinimized($0) == !minimized }) else {
            throw Failure(minimized ? "No visible window in " + name + "." : "No minimized window in " + name + ".")
        }
        guard AXUIElementSetAttributeValue(window, attribute, minimized ? kCFBooleanTrue : kCFBooleanFalse) == .success else {
            throw Failure(name + " rejected the window request.")
        }
        for _ in 0..<10 {
            if isMinimized(window) == minimized { return name + (minimized ? " window minimized." : " window restored.") }
            try await Task.sleep(for: .milliseconds(80))
        }
        throw Failure("Could not verify the window change in " + name + ".")
    case .place(let plan, let left):
        guard AXIsProcessTrusted() else { throw Failure("Allow Zuno in Privacy & Security → Accessibility to position windows.") }
        let name = plan.target.deletingPathExtension().lastPathComponent
        guard let app = NSWorkspace.shared.runningApplications.first(where: {
            $0.bundleURL?.resolvingSymlinksInPath().path == plan.target.path
        }), let screen = NSScreen.main, let primary = NSScreen.screens.first else {
            throw Failure("Open a window in " + name + " first.")
        }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.5)
        var raw: CFTypeRef?
        for _ in 0..<10 {
            if AXUIElementCopyAttributeValue(root, kAXFocusedWindowAttribute as CFString, &raw) == .success { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        guard let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() else { throw Failure("No usable window in " + name + ".") }
        let window = raw as! AXUIElement
        let frame = screen.visibleFrame
        var point = CGPoint(x: left ? frame.minX : frame.midX, y: primary.frame.maxY - frame.maxY)
        var size = CGSize(width: frame.width / 2, height: frame.height)
        let position = kAXPositionAttribute as CFString
        let dimensions = kAXSizeAttribute as CFString
        try Task.checkCancellation()
        guard AXUIElementSetAttributeValue(window, dimensions, AXValueCreate(.cgSize, &size)!) == .success,
              AXUIElementSetAttributeValue(window, position, AXValueCreate(.cgPoint, &point)!) == .success
        else { throw Failure(name + " could not be resized or moved.") }
        try await Task.sleep(for: .milliseconds(180))
        var actualPoint = CGPoint.zero, actualSize = CGSize.zero
        var p: CFTypeRef?, s: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, position, &p) == .success,
              AXUIElementCopyAttributeValue(window, dimensions, &s) == .success,
              let p, let s, CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID(),
              AXValueGetValue(p as! AXValue, .cgPoint, &actualPoint),
              AXValueGetValue(s as! AXValue, .cgSize, &actualSize),
              abs(actualPoint.x - point.x) < 5, abs(actualPoint.y - point.y) < 5,
              abs(actualSize.width - size.width) < 5, abs(actualSize.height - size.height) < 5
        else { throw Failure(name + " did not match the requested window size.") }
        return name + (left ? " is on the left." : " is on the right.")
    }
}

@MainActor
private func quit(_ app: NSRunningApplication) async throws -> String {
    let name = app.localizedName ?? "The app"
    guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
          app.bundleIdentifier != "com.apple.finder" else {
        throw Failure("Use the app menu to quit " + name + ".")
    }
    guard app.isTerminated || app.terminate() else { throw Failure(name + " rejected the quit request.") }
    for _ in 0..<30 {
        if app.isTerminated { return name + " quit." }
        try await Task.sleep(for: .milliseconds(200))
    }
    throw Failure(name + " is still running. Check it for an unsaved-work prompt.")
}

@MainActor
private func quitBrowsers(except keep: AppOpenPlan) async throws -> String {
    let apps = NSWorkspace.shared.runningApplications.filter { app in
        guard app.activationPolicy == .regular, let url = app.bundleURL,
              url.resolvingSymlinksInPath().path != keep.target.path else { return false }
        let schemes = (Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])?
            .flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] } ?? []
        return ["http", "https"].allSatisfy(schemes.contains)
    }
    var results = [String]()
    for app in apps {
        try Task.checkCancellation()
        do { results.append(try await quit(app)) }
        catch is CancellationError { throw CancellationError() }
        catch { results.append(error.localizedDescription) }
    }
    return results.isEmpty ? "No other running browsers were found." : results.joined(separator: "\n")
}
