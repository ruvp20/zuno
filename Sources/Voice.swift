import AVFoundation
import Speech

enum WakePhrase {
    static let defaultName = "Zuno"

    static func matcher(for name: String) -> NSRegularExpression {
        let separator = #"[\s,.!?–—-]+"#
        let greeting = "hey" + separator
        let primary = name.caseInsensitiveCompare(defaultName) == .orderedSame
            ? #"zuno|zoono|zunoh|zoo[ -]?(?:no|know)|zun0"# : NSRegularExpression.escapedPattern(for: name)
        // Older names keep their explicit greeting. A bare “ion” is an ordinary word.
        let legacy = name.caseInsensitiveCompare(defaultName) == .orderedSame
            ? "|" + greeting + #"(?:suno|juno|aion|ay[ -]on|ai[ -]on|ion|i[ -]on|i[. ]+o[. ]+n)"# : ""
        return try! NSRegularExpression(pattern: #"(?i)^\s*((?:"# + greeting + ")?(?:" + primary + ")" + legacy + #")(?![\p{L}\p{N}_])[\s,.!?:–—-]*"#)
    }

    /// A dedicated recognizer already heard the name. Strip near spellings only here.
    static func commandAfterHandoff(_ transcript: String, name: String) -> String {
        if let tail = command(transcript, name: name) { return tail }
        if name.caseInsensitiveCompare(defaultName) == .orderedSame {
            return transcript.replacingOccurrences(of: #"(?i)^\s*(?:hey[\s,.!–—-]+)?(?:suno|zoono|zunoh|zulu)(?![\p{L}\p{N}_])[\s,.!?:–—-]*"#,
                                                   with: "", options: .regularExpression)
        }
        return transcript
    }

    static func command(_ transcript: String, name: String = defaultName) -> String? {
        command(transcript, matching: matcher(for: name))
    }

    static func command(_ transcript: String, matching matcher: NSRegularExpression) -> String? {
        guard let match = matcher.firstMatch(in: transcript, range: NSRange(transcript.startIndex..., in: transcript)),
              let range = Range(match.range, in: transcript) else { return nil }
        return String(transcript[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// Speech can revise a partial result after the cue. Keep the audio boundary of
// the name so only the primary transcript after that point becomes a command.
struct WakeListener {
    let matcher: NSRegularExpression
    private(set) var heard = false
    private var nameEnd: CMTime?

    init(name: String) { matcher = WakePhrase.matcher(for: name) }

    mutating func command(in primary: AttributedString, alternatives: [AttributedString]) -> String? {
        if let match = match(in: primary) {
            heard = true
            nameEnd = match.end ?? nameEnd
            return match.command
        }
        if !heard {
            // A lower-ranked reading may identify the name. Never use its command text.
            guard let end = alternatives.compactMap({ match(in: $0)?.end }).first else { return nil }
            heard = true
            nameEnd = end
        }
        guard let nameEnd else { return nil }
        guard let first = primary.runs.first(where: { run in
            guard let time = run.audioTimeRange else { return false }
            // Use the word midpoint to tolerate small timestamp revisions.
            return CMTimeAdd(time.start, CMTimeMultiplyByFloat64(time.duration, multiplier: 0.5)) > nameEnd
        }) else { return "" }
        return String(primary[first.range.lowerBound...].characters).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func match(in text: AttributedString) -> (command: String, end: CMTime?)? {
        var starts = [text.startIndex]
        var previousEnd: CMTime?
        // The recognizer can put background speech and a fresh call in one result.
        // Treat a real pause as the start of another utterance.
        for run in text.runs {
            guard let time = run.audioTimeRange else { continue }
            if let previousEnd, (time.start - previousEnd).seconds >= 0.55 {
                starts.append(run.range.lowerBound)
            }
            previousEnd = time.end
        }
        for start in starts {
            let segment = String(text[start...].characters)
            guard let result = matcher.firstMatch(in: segment, range: NSRange(segment.startIndex..., in: segment)),
                  let range = Range(result.range, in: segment),
                  let nameRange = Range(result.range(at: 1), in: segment) else { continue }
            let boundary = text.characters.index(start, offsetBy: segment[..<nameRange.upperBound].count)
            let end = text[start..<boundary].runs.compactMap { $0.audioTimeRange?.end }.last
            return (String(segment[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines), end)
        }
        return nil
    }
}

// Adapted from the Atticus microphone converter. Only the audio tap touches this converter.
final class AudioFeed: @unchecked Sendable {
    let stream: AsyncStream<AnalyzerInput>
    let continuation: AsyncStream<AnalyzerInput>.Continuation
    private let format: AVAudioFormat
    private var converter: AVAudioConverter?
    private let whisper: WhisperSamples?

    init(format: AVAudioFormat, whisper: WhisperSamples? = nil) {
        self.whisper = whisper
        self.format = format
        (stream, continuation) = AsyncStream.makeStream()
    }

    @discardableResult
    func append(_ input: AVAudioPCMBuffer, transferringOwnership: Bool = false) -> Bool {
        if transferringOwnership, input.format == format, input.frameLength > 0 {
            if let whisper { whisper.append(input) } else { continuation.yield(AnalyzerInput(buffer: input)) }
            return true
        }
        if converter?.inputFormat != input.format {
            converter = AVAudioConverter(from: input.format, to: format)
            converter?.primeMethod = .none
        }
        let frames = ceil(Double(input.frameLength) * format.sampleRate / input.format.sampleRate)
        guard let converter, let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames) + 1) else { return false }
        var sent = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if sent { status.pointee = .noDataNow; return nil }
            sent = true
            status.pointee = .haveData
            return input
        }
        guard error == nil, output.frameLength > 0 else { return false }
        if let whisper { whisper.append(output) } else { continuation.yield(AnalyzerInput(buffer: output)) }
        return true
    }
}

@MainActor
final class Voice {
    private var keyword: CloverWake?
    private var handoffTask: Task<Void, Never>?
    private var whisperSamples: WhisperSamples?
    private var whisperTask: Task<Void, Never>?
    private var whisperEndpoint: Task<Void, Never>?
    private var directWake = false
    var onDiagnostic: (String) -> Void = { _ in }
    private var microphone: MicrophoneCapture?
    private var deviceChange: NSObjectProtocol?
    private var analyzer: SpeechAnalyzer?
    private var feed: AudioFeed?
    private var reader: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var silence: Task<Void, Never>?
    private var captureWatchdog: Task<Void, Never>?
    private var generation = UUID()
    private var wakeListener = WakeListener(name: WakePhrase.defaultName)
    private var confirmed = ""
    private var awaitingCommand = false
    private var finishing = false
    private(set) var monitoring = false
    var onWake: () -> Void = {}
    var onWords: (String) -> Void = { _ in }
    var onFinal: (String) -> Void = { _ in }
    var onError: (String) -> Void = { _ in }

    func prepare(locale: Locale, wake: Bool = false) async throws -> AudioFeed {
        monitoring = wake || directWake
        let wakeName = UserDefaults.standard.string(forKey: "wakeName") ?? WakePhrase.defaultName
        wakeListener = WakeListener(name: wakeName)
        if !wake && UserDefaults.standard.string(forKey: "speechModel") == "whisper" {
            guard Whisper.shared.ready else { throw Failure("Set up Whisper in Voice & Sound and download the selected model.") }
            let samples = WhisperSamples()
            whisperSamples = samples
            let input = AudioFeed(format: AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!, whisper: samples)
            feed = input
            if directWake {
                whisperEndpoint = Task {
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
                        if samples.paused { finish(after: .zero); return }
                    }
                }
            }
            return input
        }
        guard SpeechTranscriber.isAvailable,
              let language = await SpeechTranscriber.supportedLocale(equivalentTo: locale),
              await SpeechTranscriber.installedLocales.contains(where: { $0.language == language.language })
        else { throw Failure("Install an on-device speech language in System Settings or choose an installed language in Voice.") }
        var preset = SpeechTranscriber.Preset.progressiveTranscription
        if wake {
            preset.reportingOptions.formUnion([.fastResults, .alternativeTranscriptions])
            preset.attributeOptions.insert(.audioTimeRange)
        }
        let transcriber = SpeechTranscriber(locale: language, preset: preset)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let context = AnalysisContext()
        context.contextualStrings[.general] = [wakeName, "Hey " + wakeName, "GitHub", "GitHub Desktop", "Visual Studio Code", "Chrome", "Search", "Spotify"]
            + Array(Set(SpokenNames.learned().values)).sorted().prefix(32)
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
                    self.piece(result.text, alternatives: result.alternatives, final: result.isFinal)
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
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
        }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            throw Failure("Allow microphone access for Zuno in System Settings → Privacy & Security.")
        }
        try Task.checkCancellation()
        let locale = Locale(identifier: UserDefaults.standard.string(forKey: "locale") ?? "en-US")
        let capture: MicrophoneCapture
        // Continuous recognition keeps the wake phrase and command in a
        // single transcript. Whisper still needs a separate keyword listener.
        let dedicated = UserDefaults.standard.string(forKey: "wakeEngine") == "keyword" ||
                        UserDefaults.standard.string(forKey: "speechModel") == "whisper"
        if wake, dedicated, await Self.speechAllowed(),
           let detector = CloverWake(locale: locale, name: UserDefaults.standard.string(forKey: "wakeName") ?? WakePhrase.defaultName) {
            try Task.checkCancellation()
            keyword = detector
            let turn = generation
            detector.onMatch = { [weak self, weak detector] onset in
                guard let self, let detector, self.generation == turn else { return }
                self.directWake = true
                self.onWake()
                self.limit(18)
                self.handoffTask = Task {
                    do {
                        let input = try await self.prepare(locale: locale)
                        try Task.checkCancellation()
                        self.monitoring = true
                        self.awaitingCommand = true
                        detector.audio.handoff(to: input, from: onset)
                    } catch {
                        if self.generation == turn { self.fail(error.localizedDescription) }
                    }
                }
            }
            let audio = detector.audio
            capture = MicrophoneCapture { audio.append($0) }
            detector.start()
            onDiagnostic("Dedicated on-device wake listener")
        } else {
            try Task.checkCancellation()
            let input = try await prepare(locale: locale, wake: wake)
            capture = MicrophoneCapture { input.append($0, transferringOwnership: true) }
            if wake {
                onDiagnostic(dedicated ? "Using continuous Apple Speech · dedicated listener unavailable"
                                       : "Continuous Apple Speech · on device")
            }
        }
        try Task.checkCancellation()
        let preferred = UserDefaults.standard.string(forKey: "microphone") ?? "automatic"
        microphone = capture
        let session = generation
        deviceChange = NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification,
            object: capture.session, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == session, !self.finishing else { return }
                self.fail("Microphone capture stopped. Check the selected input in Voice & Sound.")
            }
        }
        try await capture.start(preferred: preferred)
        try await capture.waitForAudio()
        try Task.checkCancellation()
        captureWatchdog = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard let self, self.generation == session, !self.finishing else { return }
                if !capture.isReceivingAudio() {
                    self.fail("Microphone audio stopped. Check the selected input in Voice & Sound.")
                    return
                }
            }
        }
        if !wake {
            timeout = Task {
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                finish(after: .zero)
            }
        }
    }

    static func speechAllowed() async -> Bool {
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
            }
        }
        return SFSpeechRecognizer.authorizationStatus() == .authorized
    }

    private func piece(_ text: AttributedString, alternatives: [AttributedString], final: Bool) {
        if monitoring && !awaitingCommand {
            let alreadyHeard = wakeListener.heard
            guard let command = wakeListener.command(in: text, alternatives: alternatives) else { return }
            if !alreadyHeard {
                onWake()
                limit(15)
            }
            if final {
                awaitingCommand = true
                confirmed = command
            }
            onWords(command)
            if !command.isEmpty { endAfterPause(final: final) } else { silence?.cancel() }
            return
        }
        let latest = (confirmed + " " + String(text.characters)).trimmingCharacters(in: .whitespacesAndNewlines)
        if final { confirmed = latest }
        let command = withoutWakeName(latest)
        onWords(command)
        if monitoring && !command.isEmpty { endAfterPause(final: final) }
    }

    private func endAfterPause(final: Bool) {
        guard !finishing else { return }
        silence?.cancel()
        silence = Task {
            do { try await Task.sleep(for: .milliseconds(final ? 1050 : 1400)) } catch { return }
            finish(after: .zero)
        }
    }

    private func withoutWakeName(_ transcript: String) -> String {
        guard directWake else { return transcript }
        let name = UserDefaults.standard.string(forKey: "wakeName") ?? WakePhrase.defaultName
        if transcript.range(of: #"(?i)^hey[,.!\s]*$"#, options: .regularExpression) != nil { return "" }
        return WakePhrase.commandAfterHandoff(transcript, name: name)
    }

    private func complete() {
        let text = withoutWakeName(confirmed)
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

    func finish(after padding: Duration = .milliseconds(180)) {
        guard !finishing else { return }
        if let samples = whisperSamples {
            finishing = true
            let id = generation
            timeout?.cancel()
            whisperTask = Task {
                do {
                    try await Task.sleep(for: padding)
                    stopAudio()
                    let words = try await samples.text()
                    guard generation == id else { return }
                    confirmed = words
                    complete()
                } catch { if generation == id { fail(error.localizedDescription) } }
            }
            return
        }
        guard let analyzer else { return }
        finishing = true
        silence?.cancel()
        let id = generation
        limit(10)
        Task {
            // Preserve the end of the last word when the shortcut is released.
            try? await Task.sleep(for: padding)
            guard id == generation else { return }
            stopAudio()
            do { try await analyzer.finalizeAndFinishThroughEndOfInput() }
            catch { if id == generation { fail(error.localizedDescription) } }
        }
    }

    private func stopAudio() {
        captureWatchdog?.cancel()
        captureWatchdog = nil
        if let observer = deviceChange {
            NotificationCenter.default.removeObserver(observer)
            deviceChange = nil
        }
        microphone?.stop()
        microphone = nil
        feed?.continuation.finish()
        feed = nil
    }

    func cancel() {
        generation = UUID()
        whisperTask?.cancel()
        whisperEndpoint?.cancel()
        whisperSamples = nil
        handoffTask?.cancel()
        keyword?.stop()
        keyword = nil
        directWake = false
        timeout?.cancel()
        silence?.cancel()
        reader?.cancel()
        stopAudio()
        if let analyzer { Task { await analyzer.cancelAndFinishNow() } }
        analyzer = nil
        confirmed = ""
        monitoring = false
        awaitingCommand = false
        finishing = false
    }
}
