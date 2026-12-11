import AppKit
import Speech
import WebKit
import Carbon

final class AssistantWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        let point = event.locationInWindow
        if event.type == .leftMouseDown, point.y > frame.height - 60,
           point.x > 74, point.x < frame.width - 130 {
            performDrag(with: event)
        } else {
            super.sendEvent(event)
        }
    }
}

@main
@MainActor
final class App: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    private let window = AssistantWindow(contentRect: NSRect(x: 0, y: 0, width: 412, height: 130),
                                         styleMask: [.borderless, .closable, .miniaturizable], backing: .buffered, defer: false)
    private let settingsWeb = WKWebView()
    private lazy var settings: NSWindow = {
        let result = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 810, height: 620),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        result.contentView = settingsWeb
        result.contentMinSize = NSSize(width: 680, height: 430)
        settingsWeb.navigationDelegate = self
        settingsWeb.configuration.userContentController.add(self, name: "st")
        loadPage("settings.html", on: settingsWeb)
        result.title = "AION Settings"
        result.isReleasedWhenClosed = false
        result.center()
        return result
    }()
    private let web = WKWebView()
    private let catalog = Catalog()
    private let finder = FinderActions()
    private let spotify = SpotifyPlayer()
    private let voice = Voice()
    private var wakeTask: Task<Void, Never>?
    private var suspended = false
    private var wakeLocale = ""
    private var hotKey: EventHotKeyRef?
    private var task: Task<Void, Never>?
    private var state = "idle"
    private var transcript = ""
    private var folded = false
    private var ready = false
    private var normalHeight: CGFloat = 130
    private var holding = false
    private var pendingFinal: String?
    private var shortcutAvailable = false

    static func main() {
        if let id = Bundle.main.bundleIdentifier,
           let existing = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: {
               $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && $0.isFinishedLaunching
           }) {
            existing.activate()
            return
        }
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenus()
        configureWindow()
        registerShortcut()
        voice.onWake = { [weak self] in
            guard let self else { return }
            self.show()
            self.transcript = ""
            self.render("listening", "Listening…")
        }
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(sleeping), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        voice.onWords = { [weak self] words in
            guard let self, self.state == "listening" else { return }
            self.transcript = words
            self.render("listening", "Listening…", words)
        }
        voice.onFinal = { [weak self] text in
            guard let self else { return }
            if self.holding {
                self.pendingFinal = text
                self.render("listening", "Release to submit", text)
            } else { self.submit(text) }
        }
        voice.onError = { [weak self] error in
            guard let self else { return }
            self.holding = false
            if self.state == "idle" { self.disableWake(error) }
            else { self.render("idle", "Voice input", "", error) }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(updateLevel),
            name: UserDefaults.didChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(visibility),
            name: NSWindow.didChangeOcclusionStateNotification, object: window)
        show()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if ready && (!window.isVisible || window.isMiniaturized) && !settingsVisible { show() }
    }

    private var settingsVisible: Bool { NSApp.windows.contains { $0.title == "AION Settings" && $0.isVisible } }

    private func configureMenus() {
        let menu = NSMenu()
        func group(_ name: String) -> NSMenu {
            let item = menu.addItem(withTitle: name, action: nil, keyEquivalent: "")
            let submenu = NSMenu(title: name)
            item.submenu = submenu
            return submenu
        }
        let main = group("AION")
        main.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        main.addItem(.separator())
        main.addItem(withTitle: "Hide AION", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        main.addItem(withTitle: "Quit AION", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = group("Edit")
        for (name, key, action) in [("Undo","z","undo:"), ("Cut","x","cut:"), ("Copy","c","copy:"), ("Paste","v","paste:"), ("Select All","a","selectAll:")] {
            edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: key)
        }
        let windows = group("Window")
        windows.addItem(withTitle: "Show AION", action: #selector(show), keyEquivalent: "1").target = self
        windows.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: "Close", action: #selector(closeCurrent), keyEquivalent: "w").target = self
        NSApp.mainMenu = menu
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.window, event.keyCode == 53 else { return event }
            if self.state == "idle" { self.closeCurrent() } else { self.cancel() }
            return nil
        }
    }

    private func registerShortcut() {
        var types = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            let pressed = GetEventKind(event) == kEventHotKeyPressed
            DispatchQueue.main.async { (NSApp.delegate as? App)?.shortcut(pressed) }
            return noErr
        }, 2, &types, nil, nil)
        let id = EventHotKeyID(signature: 0x494f4e31, id: 1)
        shortcutAvailable = RegisterEventHotKey(UInt32(kVK_Space), UInt32(controlKey | optionKey), id,
                                                GetApplicationEventTarget(), 0, &hotKey) == noErr
    }

    private func shortcut(_ pressed: Bool) {
        if pressed {
            guard !holding, state == "idle", ready else { return }
            holding = true
            show()
            startVoice()
        } else if holding {
            holding = false
            if let pendingFinal {
                self.pendingFinal = nil
                submit(pendingFinal)
            } else if state == "listening" { toggleVoice() }
            else if state == "permission" { cancel() }
        }
    }

    private func configureWindow() {
        window.title = "AION"
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.center()
        updateLevel()
        let glass = NSVisualEffectView(frame: window.contentView!.bounds)
        glass.material = .hudWindow
        glass.state = .active
        glass.appearance = NSAppearance(named: .darkAqua)
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 18
        glass.layer?.masksToBounds = true
        let tint = NSView(frame: glass.bounds)
        tint.autoresizingMask = [.width, .height]
        tint.wantsLayer = true
        tint.layer?.backgroundColor = NSColor(calibratedRed: 0.07, green: 0.07, blue: 0.08, alpha: 0.85).cgColor
        glass.addSubview(tint)
        web.frame = glass.bounds
        web.autoresizingMask = [.width, .height]
        web.setValue(false, forKey: "drawsBackground")
        for channel in ["h", "c"] { web.configuration.userContentController.add(self, name: channel) }
        web.navigationDelegate = self
        glass.addSubview(web)
        window.contentView = glass
        loadPage("ui.html", on: web)
    }

    private func loadPage(_ name: String, on destination: WKWebView) {
        do { destination.loadHTMLString(try AtticusPage.load(name), baseURL: nil) }
        catch { NSApp.presentError(error) }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(action.request.url?.absoluteString == "about:blank" && action.targetFrame?.isMainFrame == true ? .allow : .cancel)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView === web {
            ready = false
            cancel()
            loadPage("ui.html", on: web)
        } else {
            loadPage("settings.html", on: settingsWeb)
        }
    }

    @objc private func sleeping() {
        suspended = true
        if voice.monitoring || state == "listening" || state == "permission" { cancel() }
    }

    @objc private func woke() {
        suspended = false
        refreshWake()
    }

    private func disableWake(_ error: String) {
        UserDefaults.standard.set(false, forKey: "wake")
        render("idle", "Hey AION paused", "", error)
    }

    private func stopWake() {
        wakeTask?.cancel()
        wakeTask = nil
        if voice.monitoring { voice.cancel() }
        js("wake", [false])
    }

    private func refreshWake() {
        let enabled = UserDefaults.standard.bool(forKey: "wake")
        let locale = UserDefaults.standard.string(forKey: "locale") ?? "en-US"
        if !enabled || suspended || wakeLocale != locale {
            let interrupted = voice.monitoring && state == "listening"
            stopWake()
            if interrupted { render("idle", "Voice settings changed"); return }
        }
        guard ready, enabled, !suspended, state == "idle", wakeTask == nil else { return }
        wakeLocale = locale
        wakeTask = Task {
            do {
                try Task.checkCancellation()
                try await voice.start(wake: true)
                try Task.checkCancellation()
                js("wake", [true])
            } catch {
                guard !Task.isCancelled else { return }
                voice.cancel()
                disableWake(error.localizedDescription)
            }
        }
    }

    @objc private func updateLevel() {
        refreshWake()
        updateOverlaySettings()
        window.level = !settingsVisible && UserDefaults.standard.object(forKey: "float") as? Bool != false ? .floating : .normal
    }

    @objc private func visibility() {
        if ready { js("visible", [window.occlusionState.contains(.visible)]) }
    }

    @objc private func show() {
        if window.isMiniaturized { window.deminiaturize(nil) }
        if folded { fold(false) } else { js("fold", [false]) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(web)
        if ready { js("compose", []) }
    }

    @objc private func openSettings() {
        if settings.isMiniaturized { settings.deminiaturize(nil) }
        window.level = .normal
        settings.makeKeyAndOrderFront(nil)
        settings.delegate = self
    }

    @objc private func closeCurrent() {
        if NSApp.keyWindow === window {
            cancel()
            window.orderOut(nil)
            if !settingsVisible { NSApp.hide(nil) }
        } else { NSApp.keyWindow?.performClose(nil) }
    }

    private func fold(_ on: Bool) {
        folded = on
        window.contentView?.layer?.cornerRadius = on ? 26 : 18
        js("fold", [on])
        resize()
    }

    private func resize() {
        let frame = window.frame
        let compact = folded && !UserDefaults.standard.bool(forKey: "fullFold")
        let size = NSSize(width: compact ? 36 : 412, height: compact ? 36 : normalHeight)
        guard size != frame.size else { return }
        let screen = window.screen?.visibleFrame ?? NSScreen.main!.visibleFrame
        let x = max(screen.minX, min(frame.minX, screen.maxX - size.width))
        let y = max(screen.minY, min(frame.maxY - size.height, screen.maxY - size.height))
        window.setFrame(NSRect(origin: NSPoint(x: x, y: y), size: size), display: true)
    }

    private func js(_ method: String, _ args: [Any]) {
        guard ready, let data = try? JSONSerialization.data(withJSONObject: args) else { return }
        web.evaluateJavaScript("window.aion.\(method)(...\(String(decoding: data, as: UTF8.self)))", completionHandler: nil)
    }

    private func render(_ next: String, _ route: String, _ question: String = "", _ answer: String = "") {
        state = next
        if next == "idle" {
            stopWake()
            refreshWake()
        }
        js("show", [next, route, question, answer])
    }

    private func updateOverlaySettings() {
        js("settings", [UserDefaults.standard.bool(forKey: "autoMinimize"),
                        UserDefaults.standard.bool(forKey: "fullFold")])
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame else { return }
        if message.webView === settingsWeb && message.name == "st" {
            if let settings = message.body as? [String: Any] { handleSettings(settings) }
            return
        }
        guard message.webView === web else { return }
        if message.name == "h", let height = message.body as? Double, (28...780).contains(height) {
            normalHeight = height
            resize()
            return
        }
        guard message.name == "c", let body = message.body as? [String: Any] else { return }
        if body["ready"] != nil {
            ready = true
            updateOverlaySettings()
            render("idle", shortcutAvailable ? "Hold ⌃⌥Space to speak" : "Click the orb to speak")
            visibility()
        } else if let request = body["send"] as? String, state == "idle", (1...4000).contains(request.count) {
            submit(request)
        } else if body["mic"] != nil { toggleVoice() }
        else if body["type"] != nil, state == "listening" || state == "permission" { cancel() }
        else if body["close"] != nil { closeCurrent() }
        else if let id = body["fold"] as? Int, let height = body["h"] as? Double, (28...780).contains(height) {
            normalHeight = height
            folded = body["tiny"] as? Bool == true
            resize()
            js("foldSettled", [id])
        } else if let text = body["copy"] as? String, text.count < 32_000 {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            js("show", ["idle", "Copied", "", ""])
        }
    }

    private func handleSettings(_ message: [String: Any]) {
        let defaults = UserDefaults.standard
        if message["aion"] as? String == "set", let key = message["key"] as? String {
            if ["wake", "autoMinimize", "fullFold", "float"].contains(key), let value = message["value"] as? Bool {
                defaults.set(value, forKey: key)
            } else if let value = message["value"] as? String, value.count <= 120 {
                switch key {
                case "provider" where Provider(rawValue: value) != nil,
                     "search" where SearchEngine(rawValue: value) != nil,
                     "locale" where value.range(of: #"^[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil,
                     "model", "editor": defaults.set(value, forKey: key)
                default: break
                }
            }
            updateLevel()
        } else if message["aion"] as? String == "ready" {
            Task {
                let locales = await SpeechTranscriber.installedLocales.map {
                    let id = $0.identifier.replacingOccurrences(of: "_", with: "-")
                    return [id, Locale.current.localizedString(forIdentifier: id) ?? id]
                }.sorted { $0[1] < $1[1] }
                let keys = ["wake", "autoMinimize", "fullFold", "float", "locale", "provider", "model", "editor", "search"]
                var values: [String: Any] = ["float": true, "locale": "en-US", "provider": Provider.apple.rawValue, "search": SearchEngine.off.rawValue]
                for key in keys { if let saved = defaults.object(forKey: key) { values[key] = saved } }
                let icon = NSApp.applicationIconImage?.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }?
                    .representation(using: .png, properties: [:])?.base64EncodedString() ?? ""
                let payload: [String: Any] = ["values": values, "platform": Host.description, "options": [
                    "locale": locales, "provider": Provider.allCases.map { [$0.rawValue, $0.rawValue] },
                    "search": SearchEngine.allCases.map { [$0.rawValue, $0.rawValue] }
                ], "icon": "data:image/png;base64," + icon]
                if let data = try? JSONSerialization.data(withJSONObject: payload) {
                    _ = try? await settingsWeb.evaluateJavaScript("aionSettings(\(String(decoding: data, as: UTF8.self)))")
                }
            }
        } else if message["do"] as? String == "github" {
            NSWorkspace.shared.open(URL(string: "https://github.com/ruvp20/AION")!)
        } else if message["do"] as? String == "quit" {
            NSApp.terminate(nil)
        }
    }

    private func cancel() {
        task?.cancel()
        voice.cancel()
        holding = false
        pendingFinal = nil
        render("idle", "Canceled")
    }

    private func toggleVoice() {
        switch state {
        case "idle": startVoice()
        case "listening":
            if holding { shortcut(false); return }
            render("running", "Finishing…", transcript)
            voice.finish()
        default: cancel()
        }
    }

    private func startVoice() {
        stopWake()
        pendingFinal = nil
        transcript = ""
        render("permission", "Starting microphone…")
        task = Task {
            do {
                try await voice.start()
                render("listening", "Listening…")
            } catch {
                if !Task.isCancelled {
                    voice.cancel()
                    render("idle", "Voice input", "", error.localizedDescription)
                }
            }
        }
    }

    private func submit(_ text: String) {
        stopWake()
        if ["stop", "cancel", "be quiet"].contains(normalizedCommand(text).lowercased()) {
            cancel()
            return
        }
        let input = normalizedCommand(text)
        let command = input.lowercased()
        let provider = Provider.selected
        render("running", "Checking locally…", text)
        task = Task {
            guard !Task.isCancelled else { return }
            var route = "Local commands"
            var completed = [String]()
            do {
                let answer: String
                if ["hi","hello","hey ion","help"].contains(command) {
                    answer = "Try “open Safari and open Notes”, ask for the time, or ask a question."
                } else if Catalog.isCommand(input) {
                    let plans = try await catalog.plan(input)
                    if plans.contains(where: { if case .place = $0 { return true }; return false }), !AXIsProcessTrusted() {
                        throw Failure("Allow AION in Privacy & Security → Accessibility before arranging windows.")
                    }
                    var filePlans: [Int: FinderStep] = [:]
                    for (index, step) in plans.enumerated() {
                        if case .files(let action) = step { filePlans[index] = try finder.prepare(action) }
                    }
                    let previews = filePlans.keys.sorted().compactMap { filePlans[$0]?.preview }
                    if !previews.isEmpty {
                        render("running", "Waiting for Finder approval…", text)
                        let alert = NSAlert()
                        alert.messageText = "Approve the Finder actions?"
                        alert.informativeText = previews.joined(separator: "\n\n")
                        alert.addButton(withTitle: "Cancel")
                        alert.addButton(withTitle: "Approve")
                        show()
                        guard alert.runModal() == .alertSecondButtonReturn else { throw Failure("Canceled before making changes.") }
                    }
                    for (index, step) in plans.enumerated() {
                        try Task.checkCancellation()
                        render("running", "Step \(index + 1) of \(plans.count)", text, completed.joined(separator: "\n"))
                        let receipt: String
                        switch step {
                        case .spotify(let action, let browser): receipt = try await spotify.run(action, browser: browser)
                        case .page(let url, let browser): receipt = try await spotify.open(url, browser: browser)
                        case .files:
                            guard let plan = filePlans[index] else { throw CommandError.unsupported }
                            receipt = try finder.execute(plan)
                        default: receipt = try await execute(step)
                        }
                        completed.append(receipt)
                    }
                    answer = completed.joined(separator: "\n")
                } else {
                    route = provider.rawValue
                    render("running", "Asking \(route)…", text)
                    answer = try await provider.answer(text)
                }
                try Task.checkCancellation()
                render("idle", route, text, answer)
            } catch {
                guard !Task.isCancelled else { return }
                render("idle", route, text, (completed + [error.localizedDescription]).joined(separator: "\n"))
            }
        }
    }
}

extension App: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { self.updateLevel() }
    }
}
