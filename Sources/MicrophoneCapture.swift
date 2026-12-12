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
