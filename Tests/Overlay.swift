import AppKit
import WebKit

@main @MainActor
final class OverlayTest: NSObject, WKScriptMessageHandler {
    let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 412, height: 500))

    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let test = OverlayTest()
        test.web.configuration.userContentController.add(test, name: "ion")
        func asset(_ name: String) throws -> String {
            try String(contentsOfFile: "dist/ION.app/Contents/Resources/ui/" + name, encoding: .utf8)
        }
        let page = try asset("ui.html").replacingOccurrences(of: "/*TOKENS*/", with: asset("tokens.css"))
            .replacingOccurrences(of: "/*ORBS*/", with: asset("orbs.js"))
        test.web.loadHTMLString(page, baseURL: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { exit(2) }
        app.run()
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String:String] else { exit(3) }
        switch body["action"] {
        case "ready":
            web.evaluateJavaScript("""
              ion.show('running', 'Local', 'hello', 'Working');
              const input = document.querySelector('#ask');
              if (!input.disabled) throw Error('active input');
              ion.fold(true);
              if (document.querySelector('#card').offsetHeight !== 52) throw Error('compact size');
              ion.fold(false);
              ion.show('idle', 'Local', 'hello', '<b>example</b>');
              if (document.querySelector('#answer').children.length || input.disabled) throw Error('answer');
              input.value = 'open Search';
              document.querySelector('#comp').requestSubmit();
            """) { _, error in
                if let error { print(error); exit(4) }
            }
        case "submit":
            guard body["text"] == "open Search" else { exit(5) }
            print("Packaged WebKit overlay, fold, text rendering and submission passed")
            exit(0)
        default: break
        }
    }
}
