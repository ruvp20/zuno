import Foundation

@main @MainActor
struct SettingsTests {
    static func main() throws {
        // This CLI uses its own defaults domain, never the installed app's settings.
        let fixture = UUID().uuidString
        let date = Calendar.current.date(from: DateComponents(year: 2040, month: 1, day: 2, hour: 9, minute: 15))!
        try LocalRecords.add("routines", text: "open Notes", title: fixture, time: "09:15")
        let routine = LocalRecords.rows("routines").first { $0["title"] == fixture }!
        defer { LocalRecords.remove("routines", id: routine["id"]!) }
        precondition(LocalRecords.takeDueRoutine(at: date) == "open Notes")
        precondition(LocalRecords.takeDueRoutine(at: date) == nil)
        precondition(LocalRecords.takeDueRoutine(at: date.addingTimeInterval(86400)) == "open Notes")
        precondition((try? LocalRecords.add("routines", text: "open Notes", time: "24:15")) == nil)
        for list in ["dictations","meetings"] {
            try LocalRecords.add(list, text: fixture)
            let record = LocalRecords.rows(list).first { $0["text"] == fixture }!
            LocalRecords.remove(list, id: record["id"]!)
            precondition(!LocalRecords.rows(list).contains(record))
        }
        var speech = SpeechPlayback()
        let first = NSObject(), later = NSObject()
        let now = ContinuousClock.now
        speech.begin(first)
        precondition(!speech.canListen(at: now))
        speech.begin(later)
        precondition(!speech.end(first, now: now) && !speech.canListen(at: now))
        precondition(speech.end(later, now: now))
        precondition(!speech.canListen(at: now + .milliseconds(649)))
        precondition(speech.canListen(at: now + .milliseconds(650)))
        speech.begin(first)
        precondition(speech.interrupt(now: now))
        precondition(!speech.end(first, now: now) && !speech.canListen(at: now))
        print("Playback callback ordering and microphone exclusion passed")
        print("Local records, scheduled routine deduplication and daily recurrence passed")
    }
}
