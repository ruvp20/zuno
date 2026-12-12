import AVFoundation
import AppKit
import ScreenCaptureKit
import Vision

struct ScreenSnapshot {
    let image: CGImage

    func readText() async throws -> String {
        let image = image
        return try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .fast
            try VNImageRequestHandler(cgImage: image).perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            return lines.isEmpty ? "No readable text was found in the selected frame." : lines.joined(separator: "\n")
        }.value
    }

    func jpeg() throws -> Data {
        let bitmap = NSBitmapImageRep(cgImage: image)
        guard let data = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.82]) else {
            throw Failure("Could not prepare the selected frame.")
        }
        return data
    }
}

@MainActor
final class ScreenPicker: NSObject, SCContentSharingPickerObserver {
    private var selection: CheckedContinuation<SCContentFilter?, Error>?
    private let picker = SCContentSharingPicker.shared

    func screenshot() async throws -> ScreenSnapshot? {
        defer { picker.isActive = false }
        let filter: SCContentFilter? = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<SCContentFilter?, Error>) in
                guard selection == nil, !Task.isCancelled else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                selection = continuation
                var config = SCContentSharingPickerConfiguration()
                config.allowedPickerModes = [.singleWindow, .singleDisplay]
                config.excludedBundleIDs = [Bundle.main.bundleIdentifier].compactMap { $0 }
                config.allowsChangingSelectedContent = false
                picker.defaultConfiguration = config
                picker.add(self)
                picker.isActive = true
                picker.present()
            }
        } onCancel: {
            Task { @MainActor in self.cancel() }
        }
        try Task.checkCancellation()
        guard let filter else { return nil }
        let rect = filter.contentRect
        guard rect.width.isFinite, rect.height.isFinite, rect.width > 0, rect.height > 0 else {
            throw Failure("The selected window or display has no visible area.")
        }
        let scale = min(Double(filter.pointPixelScale), 1600 / max(rect.width, rect.height))
        let config = SCStreamConfiguration()
        config.width = max(2, Int(rect.width * scale))
        config.height = max(2, Int(rect.height * scale))
        config.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        try Task.checkCancellation()
        return ScreenSnapshot(image: image)
    }

    func cancel() { finish(.success(nil)) }

    private func finish(_ result: Result<SCContentFilter?, Error>) {
        guard let selection else { return }
        self.selection = nil
        picker.remove(self)
        selection.resume(with: result)
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in cancel() }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
        Task { @MainActor in finish(.success(filter)) }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: any Error) {
        Task { @MainActor in finish(.failure(error)) }
    }
}

/// Cropping happens on the reviewed frame. No additional display access is needed.
@MainActor final class RegionPreview: NSView {
    private let frameImage: CGImage
    private var start: CGPoint?
    private var selection: CGRect?
    override var isFlipped: Bool { true }

    init(_ image: CGImage) {
        frameImage = image
        super.init(frame: .zero)
        setAccessibilityLabel("Screen preview. Drag a region or double click to reset.")
    }
    required init?(coder: NSCoder) { fatalError("Programmatic preview") }

    private var imageRect: CGRect {
        AVMakeRect(aspectRatio: CGSize(width: frameImage.width, height: frameImage.height), insideRect: bounds)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSImage(cgImage: frameImage, size: .zero).draw(in: imageRect, from: .zero, operation: .copy,
                                                      fraction: 1, respectFlipped: true, hints: nil)
        guard let selection else { return }
        let mask = NSBezierPath(rect: imageRect)
        mask.append(NSBezierPath(rect: selection))
        mask.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.55).setFill()
        mask.fill()
        NSColor.controlAccentColor.setStroke()
        NSBezierPath(rect: selection).stroke()
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        start = imageRect.contains(point) && event.clickCount == 1 ? point : nil
        selection = nil
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let point = convert(event.locationInWindow, from: nil)
        selection = CGRect(x: start.x, y: start.y, width: point.x - start.x, height: point.y - start.y)
            .standardized.intersection(imageRect)
        needsDisplay = true
    }

    func selectedFrame() throws -> ScreenSnapshot {
        guard let selection else { return ScreenSnapshot(image: frameImage) }
        let scale = CGFloat(frameImage.width) / imageRect.width
        let pixels = selection.offsetBy(dx: -imageRect.minX, dy: -imageRect.minY)
            .applying(CGAffineTransform(scaleX: scale, y: scale)).integral
        guard selection.width >= 3, selection.height >= 3, let image = frameImage.cropping(to: pixels) else {
            throw Failure("Select a larger region.")
        }
        return ScreenSnapshot(image: image)
    }
}
