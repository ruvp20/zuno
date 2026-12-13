import AppKit

/// Only the assistant overlay is a utility panel. Settings remains a regular document window.
final class AssistantPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    private var press: NSEvent?
    private var pointerOrigin = NSPoint.zero
    private var windowOrigin = NSPoint.zero
    private var dragged = false
    var didDrag: (() -> Void)?
    var expandCompact: (() -> Void)?

    var openPreferences: (() -> Void)?
    @objc private func preferences() { openPreferences?() }
    func configure() {
        tabbingMode = .disallowed
        isFloatingPanel = true
        hidesOnDeactivate = false
        isExcludedFromWindowsMenu = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    }

    override func sendEvent(_ event: NSEvent) {
        let point = event.locationInWindow
        switch event.type {
        case .rightMouseDown:
            let menu = NSMenu()
            let item = menu.addItem(withTitle: "Zuno Settings…", action: #selector(preferences), keyEquivalent: "")
            item.target = self
            if let view = contentView { NSMenu.popUpContextMenu(menu, with: event, for: view) }
            return
        case .leftMouseDown:
            // The Atticus header ends before the fold and close buttons. In the
            // 36-point compact layout the whole panel is the orb.
            guard frame.width <= 40 || (point.y >= frame.height - 57 && point.x < frame.width - 85) else { break }
            press = event
            pointerOrigin = convertPoint(toScreen: point)
            windowOrigin = frame.origin
            dragged = false
            return
        case .leftMouseDragged where press != nil:
            let current = convertPoint(toScreen: point)
            let dx = current.x - pointerOrigin.x, dy = current.y - pointerOrigin.y
            if dragged || hypot(dx, dy) >= 4 {
                dragged = true
                setFrameOrigin(NSPoint(x: windowOrigin.x + dx, y: windowOrigin.y + dy))
            }
            return
        case .leftMouseUp:
            guard let down = press else { break }
            press = nil
            if dragged {
                if let screen = screen ?? NSScreen.main {
                    let visible = screen.visibleFrame
                    let origin = NSPoint(x: max(visible.minX, min(frame.minX, visible.maxX - frame.width)),
                                         y: max(visible.minY, min(frame.minY, visible.maxY - frame.height)))
                    setFrameOrigin(origin)
                }
                didDrag?()
                return
            }
            if let expandCompact { expandCompact(); return }
            super.sendEvent(down)
        default: break
        }
        super.sendEvent(event)
    }
}
