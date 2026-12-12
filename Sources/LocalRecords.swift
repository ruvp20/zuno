import Foundation

/// Small user-created lists. Each operation updates a single defaults value on the main actor.
@MainActor enum LocalRecords {
    static let lists = ["routines", "dictations", "meetings"]
    static func rows(_ list: String) -> [[String: String]] {
        guard lists.contains(list) else { return [] }
        return UserDefaults.standard.array(forKey: "zuno." + list) as? [[String: String]] ?? []
    }
    static func add(_ list: String, text: String, title: String = "", time: String = "") throws {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard lists.contains(list), !text.isEmpty, text.count <= 32_000, title.count <= 100,
              time.isEmpty || time.range(of: #"^(?:[01][0-9]|2[0-3]):[0-5][0-9]$"#, options: .regularExpression) != nil else {
            throw Failure("Enter a valid title, time and text.")
        }
        var records = rows(list)
        guard records.count < 200 else { throw Failure("This list is full. Remove an entry before saving another.") }
        records.insert(["id": UUID().uuidString, "text": text, "title": title, "time": time,
                        "created": Date.now.formatted(date: .abbreviated, time: .shortened)], at: 0)
        UserDefaults.standard.set(records, forKey: "zuno." + list)
    }
    static func remove(_ list: String, id: String) {
        guard lists.contains(list) else { return }
        UserDefaults.standard.set(rows(list).filter { $0["id"] != id }, forKey: "zuno." + list)
    }
    static func takeDueRoutine(at now: Date = .now) -> String? {
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        let minute = String(format: "%02d:%02d", parts.hour!, parts.minute!)
        let date = String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
        var records = rows("routines")
        guard let index = records.firstIndex(where: { $0["time"] == minute && $0["lastRun"] != date }) else { return nil }
        records[index]["lastRun"] = date
        UserDefaults.standard.set(records, forKey: "zuno.routines")
        return records[index]["text"]
    }
}
