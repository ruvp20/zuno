import AppKit
import ScreenCaptureKit
import Vision

struct ScreenSnapshot {
    let image: CGImage

    func readText() async throws -> String {
        let image = image
        return try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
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
