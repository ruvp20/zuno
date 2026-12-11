import AppKit
import WebKit

@main @MainActor
final class OverlayTest: NSObject, WKScriptMessageHandler {
    let overlay = WKWebView(frame: NSRect(x: 0, y: 0, width: 412, height: 500))
    let settings = WKWebView(frame: NSRect(x: 0, y: 0, width: 810, height: 620))
    var submitted = false
    var settingsLoaded = false

    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let test = OverlayTest()
        for channel in ["h", "c"] { test.overlay.configuration.userContentController.add(test, name: channel) }
        test.settings.configuration.userContentController.add(test, name: "st")
        let root = URL(fileURLWithPath: "dist/AION.app/Contents/Resources/ui", isDirectory: true)
        test.overlay.loadHTMLString(try AtticusPage.load("ui.html", root: root), baseURL: nil)
        test.settings.loadHTMLString(try AtticusPage.load("settings.html", root: root), baseURL: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { exit(2) }
        app.run()
    }

    func check() {
        if submitted && settingsLoaded {
            print("Atticus orb, escaped answers, native command submission, and settings tabs passed")
            exit(0)
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String:Any] else { return }
        if message.name == "c" {
            if body["ready"] != nil {
                overlay.evaluateJavaScript("""
                  if (!document.querySelector('#orb').width) throw Error('orb');
                  aion.show('running', 'Local', 'hello', '');
                  aion.show('idle', 'Local', 'hello', '<b>example</b>');
                  if (document.querySelector('#thread .a b')) throw Error('unsafe answer');
                  const input = document.querySelector('#ask');
                  input.value = 'open Search';
                  input.dispatchEvent(new KeyboardEvent('keydown', {key:'Enter'}));
                """) { _, error in
                    if let error { print(error); exit(4) }
                }
            } else if body["send"] as? String == "open Search" {
                submitted = true
                check()
            }
        } else if body["aion"] as? String == "ready" {
            settings.evaluateJavaScript("""
              if (document.querySelectorAll('nav button[data-s]').length < 10) throw Error('missing tabs');
              if (document.querySelector('[data-k="wakeWord"]').disabled) throw Error('wake toggle');
              st.tab('voice');
              if (!document.querySelector('#voice').classList.contains('on')) throw Error('voice tab');
            """) { _, error in
                if let error { print(error); exit(5) }
                self.settingsLoaded = true
                self.check()
            }
        }
    }
}
