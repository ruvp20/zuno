import AVFoundation
import os

// Adapted from Atticus Mic. Capture only the selected input, independently of output changes.
final class MicrophoneCapture: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private static let captureQueue = DispatchQueue(label: "zuno.microphone.capture")
    private let sampleQueue = DispatchQueue(label: "zuno.microphone.samples")
    let session = AVCaptureSession()
    private let consume: @Sendable (AVAudioPCMBuffer) -> Bool
    private let frameTime = OSAllocatedUnfairLock<ContinuousClock.Instant?>(initialState: nil)

    init(consume: @escaping @Sendable (AVAudioPCMBuffer) -> Bool) { self.consume = consume }

    func start(preferred: String) async throws {
        try await withCheckedThrowingContinuation { (completion: CheckedContinuation<Void, Error>) in
            Self.captureQueue.async {
                do {
                    let device = preferred == "automatic"
                        ? AVCaptureDevice.default(for: .audio) : AVCaptureDevice(uniqueID: preferred)
                    guard let device else { throw Failure("Choose an available microphone in Voice & Sound.") }
                    let input = try AVCaptureDeviceInput(device: device)
                    let output = AVCaptureAudioDataOutput()
                    output.audioSettings = [AVFormatIDKey: kAudioFormatLinearPCM, AVNumberOfChannelsKey: 1, AVSampleRateKey: 16000,
                                            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true]
                    output.setSampleBufferDelegate(self, queue: self.sampleQueue)
                    guard self.session.canAddInput(input), self.session.canAddOutput(output) else {
                        throw Failure("Could not use " + device.localizedName + " for speech.")
                    }
                    self.session.addInput(input)
                    self.session.addOutput(output)
                    self.session.startRunning()
                    guard self.session.isRunning else { throw Failure("Could not start " + device.localizedName + ".") }
                    completion.resume()
                } catch { completion.resume(throwing: error) }
            }
        }
    }

    func stop() {
        Self.captureQueue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    func waitForAudio() async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while ContinuousClock.now < deadline {
            if frameTime.withLock({ $0 != nil }) { return }
            try await Task.sleep(for: .milliseconds(30))
        }
        throw Failure("The selected microphone sent no audio. Check Voice & Sound for the input device.")
    }

    func isReceivingAudio() -> Bool {
        frameTime.withLock { timestamp in
            timestamp.map { $0.duration(to: .now) < .seconds(2) } ?? false
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let description = sample.formatDescription,
              let layout = CMAudioFormatDescriptionGetStreamBasicDescription(description),
              let format = AVAudioFormat(streamDescription: layout),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sample.numSamples)) else { return }
        buffer.frameLength = buffer.frameCapacity
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(sample.numSamples),
                                                          into: buffer.mutableAudioBufferList) == noErr else { return }
        if consume(buffer) { frameTime.withLock { $0 = .now } }
    }
}

/// Runs on the serial capture queue. Keep a short pre-roll during near silence
/// and combine the small hardware callbacks before invoking SpeechAnalyzer.
/// Once a name is detected, every frame goes through until the turn ends.
final class WakeInput: @unchecked Sendable {
    private let active = OSAllocatedUnfairLock(initialState: false)
    private let activity = OSAllocatedUnfairLock<ContinuousClock.Instant?>(initialState: nil)
    private var partial: AVAudioPCMBuffer?
    private var noise: Float = 0.0003
    var quietMilliseconds: Int {
        guard let last = activity.withLock({ $0 }) else { return 0 }
        let interval = last.duration(to:.now).components
        return Int(interval.seconds * 1000 + interval.attoseconds / 1_000_000_000_000_000)
    }
    private var recent = [AVAudioPCMBuffer]()
    private var tail = 0
    private let forward: @Sendable (AVAudioPCMBuffer) -> Bool
    init(_ forward: @escaping @Sendable (AVAudioPCMBuffer) -> Bool) { self.forward = forward }

    func beginCommand() { active.withLock { $0 = true } }

    func append(_ buffer: AVAudioPCMBuffer) -> Bool {
        let format = buffer.format
        guard format.sampleRate == 16000, format.channelCount == 1,
              let source = buffer.floatChannelData?[0] else { return forward(buffer) }
        let length = Int(buffer.frameLength)
        var offset = 0
        while offset < length {
            if partial == nil { partial = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 640) }
            guard let block = partial, let output = block.floatChannelData?[0] else { return false }
            let count = min(length - offset, Int(block.frameCapacity - block.frameLength))
            output.advanced(by: Int(block.frameLength)).update(from: source.advanced(by: offset), count: count)
            offset += count
            block.frameLength += AVAudioFrameCount(count)
            if block.frameLength == block.frameCapacity {
                partial = nil
                if !flush(block, output) { return false }
            }
        }
        return true
    }

    private func flush(_ block: AVAudioPCMBuffer, _ samples: UnsafePointer<Float>) -> Bool {
        var peak: Float = 0
        var power: Float = 0
        for index in 0..<Int(block.frameLength) {
            let value = samples[index]
            peak = max(peak, abs(value))
            power += value * value
        }
        let rms = (power / Float(block.frameLength)).squareRoot()
        // Measure trailing quiet independently of recognition updates. This
        // threshold never discards command audio or accepts a wake phrase.
        if rms > max(0.001, noise * 3) { activity.withLock { $0 = .now } }
        else { noise += (min(rms, 0.003) - noise) * 0.025 }
        // Very quiet threshold (-66 dBFS peak), 400 ms lead, 2.4 s hangover.
        if peak >= 0.0005 || active.withLock({ $0 }) { tail = 60 }
        if tail == 0 {
            recent.append(block)
            if recent.count > 10 { recent.removeFirst() }
            return true
        }
        tail -= 1
        for earlier in recent where !forward(earlier) { return false }
        recent.removeAll(keepingCapacity:true)
        return forward(block)
    }
}
