import Foundation

enum AtticusPage {
    static func load(_ name: String, root: URL? = nil) throws -> String {
        let assets = root ?? Bundle.main.resourceURL!.appendingPathComponent("ui")
        func text(_ file: String) throws -> String {
            try String(contentsOf: assets.appendingPathComponent(file), encoding: .utf8)
        }
        var page = try text(name)
            .replacingOccurrences(of: "/*TOKENS*/", with: text("tokens.css"))
            .replacingOccurrences(of: "/*ORBS*/", with: text("orbs.js"))
            .replacingOccurrences(of: "/*I18N*/", with: text("i18n.js"))
        page = page.replacingOccurrences(of: "Atticus", with: "Zuno")
            .replacingOccurrences(of: "<head>", with: """
                <head><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline' blob:; style-src 'unsafe-inline'; img-src data: blob:">
                """)
        if name == "ui.html" {
            page = try page.replacingOccurrences(of: "  fit(); post({ ready: 1 });",
                with: text("overlay-bridge.js") + "\n  fit(); post({ ready: 1 });")
        } else if name == "settings.html" {
            guard let main = page.range(of: "<main>") else { throw CocoaError(.fileReadCorruptFile) }
            page = try String(page[..<main.lowerBound]) + "<main></main><script>" + text("i18n.js")
                + "</script><script>" + text("settings-bridge.js") + "</script></body></html>"
        }
        return page
    }
}
