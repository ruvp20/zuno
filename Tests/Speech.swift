import AVFoundation
import Speech

@main @MainActor
struct SpeechTest {
    static func main() async throws {
        let voice = Voice()
        let feed = try await voice.prepare(locale: Locale(identifier: "en-US"), wake: true)
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: ".build/wake.aiff"))
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1024)!
        voice.onError = { message in print(message); exit(1) }
        voice.onFinal = { text in
            print("Final transcript:", text)
            guard text.lowercased().contains("github"), text.lowercased().contains("notes"), WakePhrase.command(text) == nil else { exit(1) }
            exit(0)
        }
        while file.framePosition < file.length {
            try file.read(into: buffer)
            feed.append(buffer)
        }
        voice.finish()
        try await Task.sleep(for: .seconds(15))
        exit(1)
    }
}
