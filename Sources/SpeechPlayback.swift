import Foundation

/// Owns the microphone's exclusion window across queued speech and late callbacks.
struct SpeechPlayback {
    static let outputTail: Duration = .milliseconds(650)
    private(set) var utterance: ObjectIdentifier?
    private(set) var quietUntil: ContinuousClock.Instant?

    mutating func begin(_ utterance: AnyObject) {
        self.utterance = ObjectIdentifier(utterance)
    }

    mutating func end(_ utterance: AnyObject, now: ContinuousClock.Instant = .now) -> Bool {
        guard self.utterance == ObjectIdentifier(utterance) else { return false }
        return interrupt(now: now)
    }

    @discardableResult
    mutating func interrupt(now: ContinuousClock.Instant = .now) -> Bool {
        guard utterance != nil else { return false }
        utterance = nil
        quietUntil = now + Self.outputTail
        return true
    }

    func canListen(at now: ContinuousClock.Instant = .now) -> Bool {
        utterance == nil && (quietUntil.map { now >= $0 } ?? true)
    }
}
