import AVFoundation
import Speech

@main @MainActor
struct SpeechTest {
    static func main() async throws {
        precondition(WakePhrase.command("Hey Zuno!") == "")
        precondition(WakePhrase.command("Hey — Zoo no, open GitHub") == "open GitHub")
        precondition(WakePhrase.command("Hey Zunoish, open GitHub") == nil)
        precondition(WakePhrase.command("I heard someone say hey Zuno") == nil)
        precondition(WakePhrase.command("Hey Sam, time?", name: "Sam") == "time?")
        precondition(WakePhrase.command("Hey Zuno, time?", name: "Sam") == nil)
        precondition(WakePhrase.command("Zuno!") == "")
        precondition(WakePhrase.command("Zuno, open GitHub") == "open GitHub")
        precondition(WakePhrase.command("Zoo no, open Notes") == "open Notes")
        precondition(WakePhrase.command("Hey Juno, open Notes") == "open Notes")
        precondition(WakePhrase.command("Hey, Uno, open Chrome") == "open Chrome")
        precondition(WakePhrase.command("Uno is a card game") == nil)
        precondition(WakePhrase.command("Juno spacecraft") == nil)
        precondition(WakePhrase.command("Zunoish") == nil)
        precondition(WakePhrase.command("ion engines") == nil)
        precondition(WakePhrase.command("I was telling Zuno something") == nil)
        precondition(WakePhrase.command("Sam, open Notes", name: "Sam") == "open Notes")
        precondition(WakePhrase.command("Zuno, open Notes", name: "Sam") == nil)
        func timed(_ parts: [(String, Int64)]) -> AttributedString {
            var text = AttributedString()
            for (word, start) in parts {
                var part = AttributedString(word)
                part.audioTimeRange = CMTimeRange(start: CMTime(value: start, timescale: 100),
                                                   duration: CMTime(value: 20, timescale: 100))
                text += part
            }
            return text
        }
        var lyrics = WakeListener(name:"Zuno")
        precondition(lyrics.command(in: timed([("Music",0), (" Zuno",22), (" pause Spotify",45)]), alternatives: []) == "pause Spotify")
        precondition(Voice.pauseDelay("skip this song", final:false) < .seconds(1))
        var joined = WakeListener(name:"Zuno")
        let joinedText = timed([("background",0), (" Hey",30), (" Zuno",55), (" open Notes",80)])
        precondition(joined.command(in: joinedText, alternatives: []) == "open Notes")
        precondition(Voice.pauseDelay("Open Chrome and", final:true) > .seconds(3))
        precondition(Voice.pauseDelay("what time is it?", final:true) < .seconds(1))
        var listener = WakeListener(name: "Zuno")
        let partial = timed([("Background.", 0), (" Zuno", 110)])
        precondition(listener.command(in: partial, alternatives: []) == "")
        let revised = timed([("Background.", 0), (" Zoo", 109), (" open", 138), (" Notes", 165)])
        precondition(listener.command(in: revised, alternatives: []) == "open Notes")
        var alternativeListener = WakeListener(name: "Zuno")
        let primary = timed([("Zoo", 0), (" open", 30), (" Notes", 60)])
        let alternative = timed([("Zuno", 0), (" quit", 30), (" Notes", 60)])
        precondition(alternativeListener.command(in: primary, alternatives: [alternative]) == "open Notes")
        precondition(WakePhrase.commandAfterHandoff("Hey, Zulu, open Chrome.", name: "Zuno") == "open Chrome.")
        precondition(WakePhrase.commandAfterHandoff("open Zulu", name: "Zuno") == "open Zulu")
        precondition(WakePhrase.command("Hey, Zulu, open Chrome.") == nil)
        var wakes = 0
        let voice = Voice()
        let feed = try await voice.prepare(locale: Locale(identifier: "en-US"), wake: true)
        let live = ["--clock", "--github","--spotify","--pause","--resume","--skip"].contains(CommandLine.arguments.last ?? "")
        // Direct transcription fixtures use the source sample rate. Only
        // capture-speed cases exercise the microphone's 16 kHz front end.
        let stream = live ? voice.bufferedInput(feed) : nil
        let start = Date()
        precondition(WakePhrase.earlyHint("Zo open GitHub"))
        precondition(!WakePhrase.earlyHint("Zo"))
        precondition(WakePhrase.command("Zo open GitHub") == nil)
        var firstCue: TimeInterval?
        voice.onHint = {
            firstCue = -start.timeIntervalSinceNow
            if live { print("Provisional cue (ms)", Int(-start.timeIntervalSinceNow*1000)) }
        }
        voice.onWake = {
            if firstCue == nil { firstCue = -start.timeIntervalSinceNow }
            wakes += 1
            if live { print("Wake from stream start (ms)", Int(-start.timeIntervalSinceNow*1000)) }
        }
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: CommandLine.arguments[1]))
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1024)!
        voice.onError = { message in print(message); exit(1) }
        voice.onFinal = { text in
            if live { print("Submission from stream start (ms)", Int(-start.timeIntervalSinceNow*1000)) }
            print("Final transcript:", text)
            if CommandLine.arguments.contains("--before-question") && (firstCue ?? .infinity) >= 3.0 {
                print("Cue did not arrive during the pause after the name")
                exit(1)
            }
            let apps = ["GitHub Desktop", "Notes", "Google Chrome"].map { URL(fileURLWithPath: "/Fixtures/" + $0 + ".app") }
            guard wakes == 1, WakePhrase.command(text) == nil,
                  let plans = try? Catalog.steps(text, apps: apps, search: .off, spokenNames: SpokenNames.vocabulary()) else { exit(1) }
            if let expected = ["--pause":SpotifyAction.pause,"--resume":.resume,"--skip":.next][CommandLine.arguments.last ?? ""] {
                guard plans.count == 1, case .spotify(let action, _) = plans[0], action == expected else { exit(1) }
                exit(0)
            }
            if CommandLine.arguments.last == "--spotify" {
                let steps = Schedule.executionSteps(plans)
                guard steps.count == 2, case .open(let chrome) = steps[0], chrome.target == apps[2],
                      case .spotify(.play(let artist), let target) = steps[1], target == chrome.target,
                      artist.caseInsensitiveCompare("Karan Aujla") == .orderedSame else { exit(1) }
                exit(0)
            }
            if CommandLine.arguments.last == "--clock" {
                guard plans.count == 1, case .clock(date:false) = plans[0] else { exit(1) }
                exit(0)
            }
            let targets = plans.compactMap { step in
                if case .open(let plan) = step { return plan.target }
                return nil
            }
            let expected: [URL]
            switch CommandLine.arguments.last {
            case "--github": expected = [apps[0]]
            case "--notes-only": expected = [apps[1]]
            case "--chrome-github": expected = [apps[2], apps[0]]
            default: expected = [apps[0], apps[1]]
            }
            guard plans.count == expected.count, targets == expected else { exit(1) }
            exit(0)
        }
        if live { precondition(file.processingFormat.sampleRate == 16000 && file.processingFormat.channelCount == 1) }
        while file.framePosition < file.length {
            try file.read(into: buffer)
            if let stream { precondition(stream.append(buffer)) } else { feed.append(buffer) }
            if live { try await Task.sleep(for: .seconds(Double(buffer.frameLength)/16000)) }
        }
        // The normal wake listener must submit after a pause, without a manual finish.
        try await Task.sleep(for: .seconds(15))
        exit(1)
    }
}
