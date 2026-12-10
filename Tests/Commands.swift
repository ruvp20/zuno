import Foundation

@main
struct CommandTests {
    static func main() throws {
        let names = ["Search", "Google Chrome", "Notes", "Art and Design"]
        let apps = names.map { URL(fileURLWithPath: "/Fixtures/\($0).app") }
        func targets(_ text: String) throws -> [URL] {
            try Catalog.resolveAll(text, apps: apps).map(\.target)
        }
        for text in ["Hey ION, open Search.", "Bring up my Search browser", "Get Search running", "Launch Search"] {
            let result = try targets(text)
            precondition(result == [apps[0]], text)
        }
        let compound = try targets("Open Chrome, then open Notes and open Chrome")
        precondition(compound == [apps[1], apps[2]])
        let single = try targets("open Art and Design")
        precondition(single == [apps[3]])
        for text in ["don't open Notes", "search for Notes", "open /bin/sh", "open Notes and open Missing", "open Search and quit Notes"] {
            precondition((try? targets(text)) == nil, text)
        }
        let duplicate = URL(fileURLWithPath: "/Other/Search.app")
        precondition((try? resolve("Search", among: apps + [duplicate])) == nil)
        precondition((try? SearchEngine.off.url(for: "query")) == nil)
        let url = try SearchEngine.duck.url(for: "C++ & Swift")
        precondition(url.absoluteString == "https://duckduckgo.com/?q=C%2B%2B%20%26%20Swift")
        let data = Data(#"{"choices":[{"message":{"content":"hello"}}]}"#.utf8)
        let answer = try LocalChat.decode(data)
        precondition(answer == "hello")
        precondition((try? LocalChat.decode(Data("{}".utf8))) == nil)
        print("Command, search, ambiguity and provider checks passed")
    }
}
