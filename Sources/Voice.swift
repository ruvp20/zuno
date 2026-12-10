import AVFoundation
import Speech

@MainActor
final class Voice {
    private let engine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var recognition: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var timeout: Task<Void, Never>?
    private var generation = UUID()
    private var tapped = false
    var onWords: (String) -> Void = { _ in }
    var onFinal: (String) -> Void = { _ in }
    var onError: (String) -> Void = { _ in }

    func start() async throws {
        let id = generation
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            throw Failure("Allow microphone access for ION in System Settings → Privacy & Security.")
        }
        try Task.checkCancellation()
        let permission = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        try Task.checkCancellation()
        guard permission == .authorized else {
            throw Failure("Allow Speech Recognition for ION in System Settings → Privacy & Security.")
        }
        let locale = Locale(identifier: UserDefaults.standard.string(forKey: "locale") ?? "en-US")
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition,
              recognizer.isAvailable else {
            throw Failure("On-device speech is unavailable. Check the dictation language in System Settings or type your request.")
        }
        self.recognizer = recognizer
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Failure("Select a microphone in Sound settings.") }
        let audio = SFSpeechAudioBufferRecognitionRequest()
        audio.requiresOnDeviceRecognition = true
        audio.shouldReportPartialResults = true
        request = audio
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in audio.append(buffer) }
        tapped = true
        try engine.start()
        recognition = recognizer.recognitionTask(with: audio) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString ?? ""
            let final = result?.isFinal == true
            Task { @MainActor in
                guard let self, self.generation == id else { return }
                if final && !text.isEmpty {
                    self.cancel()
                    self.onFinal(text)
                } else if error != nil || final {
                    self.cancel()
                    let reason = error?.localizedDescription ?? "No speech detected."
                    self.onError(reason + " Check the microphone and recognition language, then try again.")
                } else { self.onWords(text) }
            }
        }
        limit(seconds: 45)
    }

    private func limit(seconds: Int) {
        timeout?.cancel()
        timeout = Task {
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            cancel()
            onError("Speech timed out. Try a shorter request.")
        }
    }

    func finish() {
        stopAudio()
        limit(seconds: 8)
    }

    private func stopAudio() {
        if tapped {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
            tapped = false
        }
        request?.endAudio()
        request = nil
    }

    func cancel() {
        generation = UUID()
        timeout?.cancel()
        timeout = nil
        stopAudio()
        recognition?.cancel()
        recognition = nil
        recognizer = nil
    }
}
