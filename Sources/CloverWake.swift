import AVFoundation
import Speech

/// One microphone, with a short in-memory handoff from name detection to transcription.
final class WakeAudio: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var command: AudioFeed?
    private var ring = [(start: Double, end: Double, buffer: AVAudioPCMBuffer)]()
    private var time = 0.0

    func append(_ buffer: AVAudioPCMBuffer) -> Bool {
        lock.withLock {
            if let command { return command.append(buffer, transferringOwnership: true) }
            let start = time
            time += Double(buffer.frameLength) / buffer.format.sampleRate
            ring.append((start, time, buffer))
            if let oldest = ring.first, oldest.end < time - 8.25 {
                ring.removeFirst(ring.prefix { $0.end < time - 8 }.count)
            }
            request?.append(buffer)
            return true
        }
    }

    func replace(_ next: SFSpeechAudioBufferRecognitionRequest?) -> Double {
        lock.withLock {
            request?.endAudio()
            request = next
            // Replay a short overlap so a name straddling a renewal isn't lost.
            // The new recognizer's timestamps start at the first replayed frame.
            if let next, let first = ring.firstIndex(where: { $0.end > time - 1.25 }) {
                for entry in ring[first...] { next.append(entry.buffer) }
                return ring[first].start
            }
            return time
        }
    }

    func recentOnset(_ reported: Double) -> Double {
        lock.withLock { max(reported, time - 2.8) }
    }

    func handoff(to input: AudioFeed, from start: Double) {
        lock.withLock {
            for entry in ring where entry.end > start {
                input.append(entry.buffer, transferringOwnership: true)
            }
            ring.removeAll()
            command = input
        }
    }
}

/// Clover's local keyword request, partial-result matching and 50-second renewal.
@MainActor
final class CloverWake {
    let audio = WakeAudio()
    private let recognizer: SFSpeechRecognizer
    private let name: String
    private let matcher: NSRegularExpression
    private var task: SFSpeechRecognitionTask?
    private var renewal: Task<Void, Never>?
    private var generation = UUID()
    private var failures = 0
    var onMatch: (Double) -> Void = { _ in }

    init?(locale: Locale, name: String) {
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition,
              recognizer.isAvailable else { return nil }
        self.recognizer = recognizer
        self.name = name
        let prefix = #"(?i)(?<![\p{L}\p{N}_])"#
        let pattern = WakePhrase.matcher(for: name).pattern.replacingOccurrences(of: #"(?i)^\s*"#, with: prefix)
        matcher = try! NSRegularExpression(pattern: pattern)
    }

    func start() {
        stop()
        let id = generation
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.contextualStrings = [name, "Hey " + name]
        let offset = audio.replace(request)
        let began = ContinuousClock.now
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self, self.generation == id else { return }
                if let result {
                    let candidates = [result.bestTranscription] + Array(result.transcriptions.prefix(3))
                    if let onset = candidates.lazy.compactMap({ self.startOfName(in: $0) }).first {
                        self.stop()
                        self.onMatch(self.audio.recentOnset(offset + onset))
                        return
                    }
                }
                if error != nil || result?.isFinal == true {
                    self.stop()
                    self.failures = (error == nil || began.duration(to: .now) > .seconds(10)) ? 0 : min(4, self.failures + 1)
                    self.schedule(.milliseconds(100 << self.failures))
                }
            }
        }
        schedule(.seconds(50))
    }

    private func startOfName(in transcription: SFTranscription) -> Double? {
        let text = transcription.formattedString
        guard let match = matcher.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let segment = transcription.segments.first(where: {
                  NSIntersectionRange(match.range(at: 1), $0.substringRange).length > 0
              }) else { return nil }
        return max(0, segment.timestamp - 0.15)
    }

    private func schedule(_ delay: Duration) {
        renewal?.cancel()
        renewal = Task { [weak self] in
            do { try await Task.sleep(for: delay) } catch { return }
            self?.start()
        }
    }

    func stop() {
        generation = UUID()
        renewal?.cancel()
        _ = audio.replace(nil)
        task?.cancel()
        task = nil
    }
}
