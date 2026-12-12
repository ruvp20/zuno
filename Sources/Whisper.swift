import AVFoundation
import CryptoKit

// Model catalog, checksum verification, downloads and WAV encoding adapted from Clover (MIT).
final class Whisper: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    static let shared = Whisper()
    struct Model { let id, name, file, sha256: String; let bytes: Int64 }
    static var models = [
        Model(id: "turbo", name: "Turbo", file: "ggml-large-v3-turbo-q5_0.bin", sha256: "394221709cd5ad1f40c46e6031ca61bce88931e6e088c188294c6d5a55ffa7e2", bytes: 574041195),
        Model(id: "large", name: "Large v3", file: "ggml-large-v3-q5_0.bin", sha256: "d75795ecff3f83b5faa89d1900604ad8c780abd5739fae406de19f23ecd98ad1", bytes: 1081140203),
        Model(id: "small", name: "Small", file: "ggml-small-q5_1.bin", sha256: "ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb", bytes: 190085487)]
    static var base = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/"   // tests point models and base at a local server
    static func model(_ id: String) -> Model { models.first { $0.id == id } ?? models[0] }
    static var dir: String { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Zuno/Whisper").path }
    static func path(_ m: Model) -> String { dir + "/" + m.file }
    static func serverPath() -> String? {
        ["/opt/homebrew/bin/whisper-cli", "/usr/local/bin/whisper-cli"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }
    struct Failed: LocalizedError { let errorDescription: String?; init(_ why: String) { errorDescription = why } }
    static let offline = "Download failed. Check your connection and try again."

    private struct Download { let task: URLSessionDownloadTask, changed: @Sendable () -> Void; var progress = 0.0, pinged = Date.distantPast }
    private let lock = NSLock()
    private var server: String?, have: Set<String> = [], downloads: [String: Download] = [:], error: String?
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)   // touched under lock

    private override init() {
        super.init(); refresh()
    }

    // File checks happen here (settings open, downloads, deletes); `ready` runs on key-down and only reads the cache.
    private func refresh() {
        let s = Self.serverPath(), h = Set(Self.models.filter { FileManager.default.fileExists(atPath: Self.path($0)) }.map(\.id))
        lock.lock(); server = s; have = h; lock.unlock()
    }
    var ready: Bool {   // a miss looks again: whisper.cpp may have been installed, or a model downloaded, since
        let ok = { self.lock.withLock { self.server != nil && self.have.contains(Self.model(UserDefaults.standard.string(forKey: "whisperModel") ?? "small").id) } }
        if ok() { return true }
        refresh(); return ok()
    }

    func status() -> [String: Any] {
        refresh()
        lock.lock(); defer { lock.unlock() }
        return ["server": server != nil, "model": Self.model(UserDefaults.standard.string(forKey: "whisperModel") ?? "small").id, "error": error ?? NSNull(),
                "models": Self.models.map { m -> [String: Any] in
                    ["id": m.id, "name": m.name, "size": ByteCountFormatter.string(fromByteCount: m.bytes, countStyle: .file), "have": have.contains(m.id),
                     "progress": downloads[m.id].map { $0.progress as Any } ?? NSNull()] }]
    }

    // Downloads to <file>.part, checks its sha256, then renames it into place: a half or wrong file never looks installed.
    func download(_ id: String, changed: @escaping @Sendable () -> Void) {
        guard let m = Self.models.first(where: { $0.id == id }), let url = URL(string: Self.base + m.file) else { return }
        lock.lock()
        guard downloads[id] == nil, !have.contains(id) else { lock.unlock(); return }
        let t = session.downloadTask(with: url); t.taskDescription = id
        downloads[id] = Download(task: t, changed: changed); error = nil
        lock.unlock()
        t.resume(); changed()
    }
    func cancel(_ id: String) {
        lock.lock(); let d = downloads.removeValue(forKey: id); lock.unlock()
        guard let d else { return }
        d.task.cancel(); try? FileManager.default.removeItem(atPath: Self.path(Self.model(id)) + ".part"); d.changed()
    }
    func delete(_ id: String) {
        guard let m = Self.models.first(where: { $0.id == id }) else { return }
        lock.lock(); error = nil; lock.unlock()
        try? FileManager.default.removeItem(atPath: Self.path(m)); refresh()
    }

    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData _: Int64, totalBytesWritten done: Int64, totalBytesExpectedToWrite all: Int64) {
        guard let id = t.taskDescription else { return }
        lock.lock()
        guard var d = downloads[id], d.task === t else { lock.unlock(); return }
        d.progress = min(1, Double(done) / Double(all > 0 ? all : Self.model(id).bytes))
        let ping = Date().timeIntervalSince(d.pinged) >= 0.25   // ≤4 page updates a second
        if ping { d.pinged = Date() }
        downloads[id] = d; lock.unlock()
        if ping { d.changed() }
    }
    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo tmp: URL) {
        guard let id = t.taskDescription else { return }
        let m = Self.model(id), dest = Self.path(m), part = dest + ".\(t.taskIdentifier).part", fm = FileManager.default
        var why: String?
        if (t.response as? HTTPURLResponse)?.statusCode != 200 { why = Self.offline } else {
            try? fm.createDirectory(atPath: Self.dir, withIntermediateDirectories: true); try? fm.removeItem(atPath: part)
            if (try? fm.moveItem(at: tmp, to: URL(fileURLWithPath: part))) == nil { why = "Couldn’t save the model. Check free space and try again." }
            else if Self.sha256(part) != m.sha256 { why = "The download didn’t match. Try again." }
        }
        lock.lock(); let live = downloads[id]?.task === t; if live { error = why }; lock.unlock()   // cancelled meanwhile: drop it
        if !live || why != nil || rename(part, dest) != 0 { try? fm.removeItem(atPath: part) }
    }
    func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError e: Error?) {
        guard let id = t.taskDescription else { return }
        lock.lock()
        guard let d = downloads[id], d.task === t else { lock.unlock(); return }
        downloads[id] = nil
        if e != nil { error = Self.offline }
        lock.unlock()
        refresh(); d.changed()
    }
    static func sha256(_ path: String) -> String? {   // streamed: a 1 GB model never sits in memory
        guard let f = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? f.close() }
        var h = SHA256()
        while let chunk = try? f.read(upToCount: 1 << 22), !chunk.isEmpty { h.update(data: chunk) }
        return h.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func wav(_ pcm: [Float]) -> Data {   // 16 kHz mono 16-bit PCM
        var d = Data(capacity: 44 + pcm.count * 2)
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(Data("RIFF".utf8)); u32(UInt32(36 + pcm.count * 2)); d.append(Data("WAVEfmt ".utf8))
        u32(16); u16(1); u16(1); u32(16000); u32(32000); u16(2); u16(16)
        d.append(Data("data".utf8)); u32(UInt32(pcm.count * 2))
        for v in pcm { u16(UInt16(bitPattern: Int16(max(-1, min(1, v)) * 32767))) }
        return d
    }
}

/// Receives only a command or an explicitly started recording.
final class WhisperSamples: @unchecked Sendable {
    private let lock = NSLock()
    private var samples = [Float]()
    private var lastVoice: ContinuousClock.Instant?

    func append(_ buffer: AVAudioPCMBuffer) {
        guard let channel = buffer.floatChannelData?[0] else { return }
        let data = UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))
        lock.withLock {
            samples.append(contentsOf: data)
            if data.contains(where: { abs($0) > 0.014 }) { lastVoice = .now }
        }
    }
    var paused: Bool {
        lock.withLock { lastVoice.map { $0.duration(to: .now) >= .milliseconds(1150) } ?? false }
    }
    func text() async throws -> String {
        let pcm = lock.withLock { samples }
        guard pcm.count >= 4800, pcm.contains(where: { abs($0) > 0.01 }) else { return "" }
        let prefs = UserDefaults.standard
        let model = Whisper.model(prefs.string(forKey: "whisperModel") ?? "small")
        let lang = prefs.string(forKey: "whisperLanguage") ?? "auto"
        guard let bin = Whisper.serverPath(), FileManager.default.fileExists(atPath: Whisper.path(model)) else {
            throw Failure("Set up whisper.cpp and download the selected model in Voice & Sound.")
        }
        let worker = Process()
        return try await withTaskCancellationHandler {
            try await Task.detached {
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                defer { try? FileManager.default.removeItem(at: dir) }
                let audio = dir.appendingPathComponent("command.wav")
                try Whisper.wav(pcm).write(to: audio)
                let output = dir.appendingPathComponent("transcript")
                worker.executableURL = URL(fileURLWithPath: bin)
                worker.arguments = ["-m", Whisper.path(model), "-f", audio.path, "-l", lang, "-nt", "-otxt", "-of", output.path]
                worker.standardOutput = FileHandle.nullDevice
                worker.standardError = FileHandle.nullDevice
                try worker.run()
                worker.waitUntilExit()
                guard worker.terminationStatus == 0 else { throw Failure("Whisper could not transcribe the recording. Check the model in Voice & Sound.") }
                return try String(contentsOf: output.appendingPathExtension("txt"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
            }.value
        } onCancel: {
            if worker.isRunning { worker.terminate() }
        }
    }
}
