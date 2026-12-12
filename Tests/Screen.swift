import AppKit

@main struct ScreenTests {
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let size = NSSize(width: 800, height: 400)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        let label = "ZUNO ALPHA" as NSString
        label.draw(at: NSPoint(x: 40, y: 270), withAttributes: [.font: NSFont.systemFont(ofSize: 44), .foregroundColor: NSColor.black])
        ("OMITTED" as NSString).draw(at: NSPoint(x: 470, y: 70), withAttributes: [.font: NSFont.systemFont(ofSize: 44), .foregroundColor: NSColor.black])
        image.unlockFocus()
        let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        let window = NSWindow(contentRect: NSRect(x:0,y:0,width:400,height:300), styleMask:.borderless, backing:.buffered, defer:false)
        let preview = RegionPreview(source)
        window.contentView = preview
        func event(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, count: Int = 1) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: NSPoint(x:x, y:y), modifierFlags: [], timestamp: 0,
                               windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: count, pressure: 1)!
        }
        preview.mouseDown(with: event(.leftMouseDown, 200, 150))
        preview.mouseDragged(with: event(.leftMouseDragged, -5, 280))
        let frame = try preview.selectedFrame()
        precondition(frame.image.width == source.width/2 && frame.image.height == source.height/2)
        let text = try await frame.readText().uppercased()
        guard text.contains("ALPHA"), !text.contains("OMITTED") else { fatalError("Unexpected OCR: " + text) }
        let data = try frame.jpeg()
        precondition(!data.isEmpty)
        preview.mouseDown(with: event(.leftMouseDown, 50, 180, count: 2))
        let reset = try preview.selectedFrame()
        precondition(reset.image.width == source.width)
        print("Reverse drag, bounds, aspect padding, crop-only OCR, JPEG and reset passed")
    }
}
