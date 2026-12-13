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
        let panel = AssistantPanel(contentRect: NSRect(x: 100, y: 100, width: 36, height: 36),
                                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.configure()
        precondition(panel.collectionBehavior.contains([.transient, .ignoresCycle]))
        precondition(panel.isExcludedFromWindowsMenu && !panel.canBecomeMain && panel.canBecomeKey)
        precondition(panel.tabbingMode == .disallowed && panel.styleMask.contains(.nonactivatingPanel))
        var moves = 0
        panel.didDrag = { moves += 1 }
        func mouse(_ type: NSEvent.EventType, _ point: NSPoint) {
            panel.sendEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 0,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!)
        }
        for size in [NSSize(width: 36, height: 36), NSSize(width: 412, height: 170)] {
            panel.setContentSize(size)
            let start = panel.frame.origin
            mouse(.leftMouseDown, NSPoint(x: 22, y: size.height - 20))
            mouse(.leftMouseDragged, NSPoint(x: 72, y: size.height - 10))
            mouse(.leftMouseUp, NSPoint(x: 22, y: size.height - 20))
            precondition(panel.frame.origin == NSPoint(x: start.x + 50, y: start.y + 10))
        }
        precondition(moves == 2)
        print("Expanded and compact orb drags and utility panel behavior passed")
        let test = OverlayTest()
        for channel in ["h", "c"] { test.overlay.configuration.userContentController.add(test, name: channel) }
        test.settings.configuration.userContentController.add(test, name: "st")
        let root = URL(fileURLWithPath: "dist/Zuno.app/Contents/Resources/ui", isDirectory: true)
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
                  if (document.querySelector('#point').disabled || !document.querySelector('#point').title.includes('Share a window')) throw Error('screen picker entry point');
                  aion.history([{ask:'<b>old</b>',reply:'<b>answer</b>'}]);
                  if (document.querySelector('#thread b') || document.querySelectorAll('.turn').length !== 1) throw Error('restored history');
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
              const data = {version:'0.4.0',platform:'macOS',status:'Listening for “Zuno” or “Hey Zuno”.',options:{microphone:[['automatic','System default']]},values:{wake:true,wakeName:'Zuno',talkMode:'toggle',volume:0.4,voiceRate:175,microphone:'automatic'}};
              aionSettings(data);
              data.usage = [{service:'Fixture', model:'test', input:13, output:7, cost:0.25, estimated:true, elapsed:80}];
              data.values.wakeEngine = 'continuous';
              data.values.provider = 'OpenAI-compatible API';
              data.values.service = 'Azure OpenAI';
              data.options.service = [['Azure OpenAI','Azure OpenAI']];
              aionSettings(data);
              if (document.querySelector('[data-k=wakeEngine]').value !== 'continuous') throw Error('wake engine');
              const totals = document.getElementById('usageTotals').textContent;
              if (!totals.includes('20') || !totals.includes('$0.25000') || !document.getElementById('usageEntries').textContent.includes('Fixture')) throw Error('usage totals');
              if (document.getElementById('apiPanel').hidden || document.getElementById('azureOptions').hidden) throw Error('provider settings');
              window.showModels(['test']);
              if (document.getElementById('availableModels').options.length !== 2) throw Error('model list');
              const wake = document.querySelector('[data-k=wakeWord]');
              if (!wake.checked || document.querySelector('[data-k=wakeWordName]').value !== 'Zuno') throw Error('saved wake settings');
              const mute = document.querySelector('[data-k=speak]');
              mute.click();
              if (!wake.checked || !mute.checked) throw Error('preference repaint lost another setting');
              if (!document.querySelector('[data-k=talkMode] [data-v=toggle]').classList.contains('on')) throw Error('shortcut mode');
              if (!document.querySelector('[data-k=microphone]').selectedOptions.length) throw Error('microphone list');
              for (const button of document.querySelectorAll('nav [data-s]')) {
                button.click();
                if (!document.getElementById(button.dataset.s).classList.contains('on')) throw Error('navigation '+button.dataset.s);
              }
              st.tab('voice');
              for (const id of ['loadModels','clearUsage','agentsnav','saveRoutine','dictate','meetingClip','saveNote','saveAlias','editRoutines','configureProvider','releases','privacy-speech','whisperDownload']) {
                const control = document.getElementById(id);
                if (control.disabled || !control.onclick) throw Error('missing behavior for '+id);
              }
              if (!document.querySelector('#voice').classList.contains('on')) throw Error('voice tab');
              if (document.querySelector('#zunoPickScreen').disabled || document.querySelector('#zunoTestCue').disabled) throw Error('screen and listening settings');
            """) { _, error in
                if let error { print(error); exit(5) }
                self.settingsLoaded = true
                self.check()
            }
        }
    }
}
