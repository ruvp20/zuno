import AVFoundation
import Speech

enum WakePhrase {
    // Restrict the trigger to the beginning of an utterance. "I on" is a common STT spelling.
    static func command(_ transcript: String) -> String? {
        let pattern = #"(?i)^\s*(?:hey|k)[\s,]+(?:aion|ay[ -]on|ai[ -]on|ion|i[ -]on|i[. ]+o[. ]+n)\b[\s,.!?:-]*"#
        guard let range = transcript.range(of: pattern, options: .regularExpression) else { return nil }
        return String(transcript[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// Adapted from the Atticus microphone converter. Only the audio tap touches this converter.
final class AudioFeed: @unchecked Sendable {
    let stream: AsyncStream<AnalyzerInput>
    let continuation: AsyncStream<AnalyzerInput>.Continuation
    private let format: AVAudioFormat
    private var converter: AVAudioConverter?

    init(format: AVAudioFormat) {
        self.format = format
        (stream, continuation) = AsyncStream.makeStream()
    }

    func append(_ input: AVAudioPCMBuffer) {
        if converter?.inputFormat != input.format {
            converter = AVAudioConverter(from: input.format, to: format)
            converter?.primeMethod = .none
        }
        let frames = ceil(Double(input.frameLength) * format.sampleRate / input.format.sampleRate)
        guard let converter, let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else { return }
        var sent = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if sent { status.pointee = .noDataNow; return nil }
            sent = true
            status.pointee = .haveData
            return input
        }
        if error == nil && output.frameLength > 0 { continuation.yield(AnalyzerInput(buffer: output)) }
    }
}

@MainActor
final class Voice {
    private var engine: AVAudioEngine?
    private var analyzer: SpeechAnalyzer?
    private var feed: AudioFeed?
    private var reader: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var silence: Task<Void, Never>?
    private var generation = UUID()
    private var wakeCandidate = false
    private var confirmed = ""
    private var awaitingCommand = false
    private var finishing = false
    private(set) var monitoring = false
    var onWake: () -> Void = {}
    var onWords: (String) -> Void = { _ in }
    var onFinal: (String) -> Void = { _ in }
    var onError: (String) -> Void = { _ in }

    func prepare(locale: Locale, wake: Bool = false) async throws -> AudioFeed {
        monitoring = wake
        guard SpeechTranscriber.isAvailable,
              let language = await SpeechTranscriber.supportedLocale(equivalentTo: locale),
              await SpeechTranscriber.installedLocales.contains(where: { $0.language == language.language })
        else { throw Failure("Install an on-device speech language in System Settings or choose an installed language in Voice.") }
        let transcriber = SpeechTranscriber(locale: language, preset: .progressiveTranscription)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let context = AnalysisContext()
        context.contextualStrings[.general] = ["Hey AION", "Hey Ion", "GitHub", "GitHub Desktop", "Visual Studio Code", "Chrome", "Search", "Spotify"]
        try await analyzer.setContext(context)
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw Failure("No compatible speech format is available.")
        }
        try Task.checkCancellation()
        let input = AudioFeed(format: format)
        self.feed = input
        self.analyzer = analyzer
        let id = generation
        reader = Task { [weak self] in
            do {
                for try await result in transcriber.results {
                    guard let self, self.generation == id else { return }
                    self.piece(String(result.text.characters), final: result.isFinal)
                }
                guard let self, self.generation == id else { return }
                self.complete()
            } catch {
                guard let self, self.generation == id else { return }
                self.fail(error.localizedDescription)
            }
        }
        try await analyzer.start(inputSequence: input.stream)
        try Task.checkCancellation()
        return input
    }

    func start(wake: Bool = false) async throws {
        cancel()
        monitoring = wake
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            throw Failure("Allow microphone access for AION in System Settings → Privacy & Security.")
        }
        try Task.checkCancellation()
        let locale = Locale(identifier: UserDefaults.standard.string(forKey: "locale") ?? "en-US")
        let input = try await prepare(locale: locale, wake: wake)
        try Task.checkCancellation()
        let engine = AVAudioEngine()
        let node = engine.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Failure("Select a microphone in Sound settings.") }
        self.engine = engine
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in input.append(buffer) }
        engine.prepare()
        try engine.start()
        if !wake { limit(45) }
    }

    private func piece(_ words: String, final: Bool) {
        let latest = (confirmed + " " + words).trimmingCharacters(in: .whitespacesAndNewlines)
        if final { confirmed = latest }
        if monitoring && !awaitingCommand {
            guard let command = WakePhrase.command(latest) else {
                if wakeCandidate { silence?.cancel(); wakeCandidate = false }
                if final { confirmed = "" }
                return
            }
            wakeCandidate = true
            if final {
                awaitingCommand = true
                confirmed = command
                onWake()
                limit(12)
            }
            if !command.isEmpty { endAfterPause() }
            if final { onWords(command) }
            return
        }
        onWords(latest)
        if monitoring && !latest.isEmpty { endAfterPause() }
    }

    private func endAfterPause() {
        guard !finishing else { return }
        silence?.cancel()
        silence = Task {
            do { try await Task.sleep(for: .milliseconds(1450)) } catch { return }
            finish()
        }
    }

    private func complete() {
        let text = confirmed
        let heardWake = awaitingCommand
        let background = monitoring
        cancel()
        if background && !heardWake { onError("Wake recognition stopped. Check Voice settings."); return }
        if text.isEmpty { onError("No speech detected. Check your input device and try again.") }
        else { onFinal(text) }
    }

    private func fail(_ message: String) {
        cancel()
        onError(message)
    }

    private func limit(_ seconds: Int) {
        timeout?.cancel()
        timeout = Task {
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            fail("Speech timed out. Try again.")
        }
    }

    func finish() {
        guard !finishing, let analyzer else { return }
        finishing = true
        silence?.cancel()
        let id = generation
        limit(10)
        Task {
            // Preserve the end of the last word when the shortcut is released.
            try? await Task.sleep(for: .milliseconds(230))
            guard id == generation else { return }
            stopAudio()
            do { try await analyzer.finalizeAndFinishThroughEndOfInput() }
            catch { if id == generation { fail(error.localizedDescription) } }
        }
    }

    private func stopAudio() {
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        engine = nil
        feed?.continuation.finish()
        feed = nil
    }

    func cancel() {
        generation = UUID()
        timeout?.cancel()
        silence?.cancel()
        reader?.cancel()
        stopAudio()
        if let analyzer { Task { await analyzer.cancelAndFinishNow() } }
        analyzer = nil
        confirmed = ""
        monitoring = false
        wakeCandidate = false
        awaitingCommand = false
        finishing = false
    }
}
