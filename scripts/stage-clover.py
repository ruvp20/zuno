#!/usr/bin/env python3
"""Stage the pinned MIT Clover runtime as Zuno."""
import base64
import plistlib
import re
import shutil
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = root / 'vendor' / 'clover'
stage = Path(sys.argv[1])
app = Path(sys.argv[2])
contents = app / 'Contents'
resources = contents / 'Resources'
version = '1.0.2'

def replace_once(text, original, new):
    if text.count(original) != 1:
        raise ValueError(f'Expected one upstream anchor: {original[:100]}')
    return text.replace(original, new, 1)

def brand(text):
    return (re.sub(r'\bClover\b', 'Zuno', text)
            .replace('CLOVER_', 'ZUNO_')
            .replace('CloverCommit', 'ZunoCommit')
            .replace('CloverSource', 'ZunoSource')
            .replace('org.hackyard.clover', 'com.ruvp20.ion')
            .replace('.config/clover', '.config/zuno')
            .replace('/tmp/clover-', '/tmp/zuno-')
            .replace('clover.raise', 'zuno.raise')
            .replace('clover.notify', 'zuno.notify'))

swift = brand((source / 'Clover.swift').read_text())
swift = replace_once(swift, 'import Cocoa\n', 'import Cocoa\nimport ServiceManagement\nimport os\n')
swift = replace_once(swift, '"hotkeyMods": controlKey | optionKey, "hotkeyLabel": "⌃⌥Space", "login": true',
                     '"hotkeyMods": controlKey | optionKey | shiftKey, "hotkeyLabel": "⌃⌥⇧Space", "login": false')
swift = replace_once(swift, '"client": "claude", "model": "haiku"', '"client": "direct", "model": "haiku"')
swift = replace_once(swift, '"autoUpdate": true', '"autoUpdate": false')
swift = replace_once(swift, '"stats": true', '"stats": false')
swift = replace_once(swift, '"support": true, "comeBack": true', '"support": false, "comeBack": false')
swift = replace_once(swift, '"improveAsked": false', '"improveAsked": true')
swift = replace_once(swift, 'let dir = ProcessInfo', '''NSWindow.allowsAutomaticWindowTabbing = false

let dir = ProcessInfo''')
# Ask only from an opted-in wake listener, a voice request or the setup UI.
swift = replace_once(swift, '        SFSpeechRecognizer.requestAuthorization { _ in }\n', '')
swift = replace_once(swift, '        prepareSpeech()\n        AVCaptureDevice.requestAccess(for: .audio) { _ in }',
                     '        prepareSpeech()')
swift = replace_once(swift, '        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {',
                     '''        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                AVCaptureDevice.requestAccess(for: .audio) { _ in }
            }''')
swift = replace_once(swift, '        guard whisper || dictate || SFSpeechRecognizer.authorizationStatus() == .authorized else {',
                     '''        guard whisper || dictate || SFSpeechRecognizer.authorizationStatus() == .authorized else {
            if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
                SFSpeechRecognizer.requestAuthorization { _ in }
            }''')
menu_begin = swift.index('// The menu bar mark:')
menu_end = swift.index('final class MenuBar:', menu_begin)
swift = swift[:menu_begin] + '''// A template version of the Zuno particle ring for the menu bar.
func zunoMark(size: CGFloat = 18, filled: Bool = false) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
        for index in 0..<16 {
            let angle = CGFloat(index) * .pi / 8
            let radius = size * (filled ? 0.325 : 0.34)
            let dot = size * (filled ? 0.068 : 0.045 + 0.012 * (1 + sin(angle)))
            NSColor.black.withAlphaComponent(filled ? 1 : 0.50 + 0.24 * (1 + cos(angle))).setFill()
            NSBezierPath(ovalIn: NSRect(x: rect.midX + cos(angle) * radius - dot,
                                      y: rect.midY + sin(angle) * radius - dot,
                                      width: 2 * dot, height: 2 * dot)).fill()
        }
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Zuno"
    return image
}

''' + swift[menu_end:].replace('cloverMark(', 'zunoMark(')
version_begin = swift.index('    static let version: String = {')
version_end = swift.index('    static func check(', version_begin)
swift = (swift[:version_begin]
         + f'    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "{version}"\n'
         + swift[version_end:])
swift = replace_once(swift, r'        if why != wakeWhy { wakeWhy = why; NSLog("Wake word: %@", why.isEmpty ? "listening" : "waits (\(why))") }   // app.err shows why it is not listening',
                     r'''        if why != wakeWhy {
            wakeWhy = why
            Logger(subsystem: "com.ruvp20.ion", category: "Wake").notice("Wake word: \(why.isEmpty ? "listening" : why, privacy: .public)")
        }''')
swift = replace_once(swift, '                    wakeBackoff = 1\n                    stopWake(); handsFree',
                     '''                    wakeBackoff = 1
                    Logger(subsystem: "com.ruvp20.ion", category: "Wake").notice("Wake word: matched")
                    stopWake(); handsFree''')
swift = replace_once(swift, 'request.contextualStrings = [Self.wakeName]', '''let name = Self.wakeName
        request.contextualStrings = [name, "Hey " + name]''')
# Capture at the hardware rate on macOS 27. Clover's command listener already
# converts incoming PCM to the selected model's format.
swift = replace_once(swift, 'kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 1,',
                     'kAudioFormatLinearPCM, AVNumberOfChannelsKey: 1,')
swift = replace_once(swift, 'if let result, Self.hasWakeWord(result.bestTranscription.formattedString, word: Self.wakeName) {',
                     '''if let result, ([result.bestTranscription] + result.transcriptions.prefix(2)).contains(where: {
                    Self.hasWakeWord($0.formattedString, word: Self.wakeName)
                }) {''')
swift = replace_once(swift, r'        text.range(of: #"(?i)(?<![\p{L}\p{N}_])"# + NSRegularExpression.escapedPattern(for: word) + #"(?![\p{L}\p{N}_])"#, options: .regularExpression) != nil',
                     r'''        let name = word.caseInsensitiveCompare("Zuno") == .orderedSame
            ? #"(?:zuno|zoo[ -]?(?:no|know)|zunoh|suno|hey[ ,]+zulu)"# : NSRegularExpression.escapedPattern(for: word)
        return text.range(of: #"(?i)(?<![\p{L}\p{N}_])"# + name + #"(?![\p{L}\p{N}_])"#, options: .regularExpression) != nil''')
old_login = r'''        if k == "login" {   // the LaunchAgent build.sh installed: enabled = starts at login
            if ProcessInfo.processInfo.environment["ZUNO_DIR"] != nil { Prefs.set("login",false); push(); return }
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            p.arguments = [v as? Bool == true ? "enable" : "disable", "gui/\(getuid())/com.ruvp20.ion"]; try? p.run()
        }'''
swift = replace_once(swift, old_login, '''        if k == "login" {
            do {
                if v as? Bool == true { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
                if SMAppService.mainApp.status == .requiresApproval {
                    send("notice", ["text": "Approve Zuno in System Settings → Login Items."])
                }
            } catch {
                Prefs.set("login", SMAppService.mainApp.status == .enabled)
                send("notice", ["text": error.localizedDescription])
            }
            push()
        }''')
old_start = '''if !UserDefaults.standard.bool(forKey: "onboarded") { DispatchQueue.main.async { onboarding.open() } }
else { Onboarding.plan { c in if c["ok"] as? Bool != true { onboarding.open(automatic: true) } } }   // set up once, but Claude signed out since'''
swift = replace_once(swift, old_start, '''let preferences = UserDefaults.standard
if preferences.object(forKey: "onboarded") == nil, preferences.string(forKey: "wakeName") != nil {
    // Carry over Zuno's wake opt-in. The Clover fork owns a separate settings file.
    Prefs.set("wakeWordName", "Zuno")
    Prefs.set("wakeWord", preferences.bool(forKey: "wake"))
    preferences.set(true, forKey: "onboarded")
}
if !preferences.bool(forKey: "onboarded") { DispatchQueue.main.async { onboarding.open() } }''')
swift = replace_once(swift, 'Updater.schedule()\n', '''if Prefs.bool("wakeWord") { DispatchQueue.main.async { app.enableWakeWord() } }
''')
swift = replace_once(swift, '''        if k == "microphone" { app.stopWake() }''',
                     '''        if k == "microphone" || k == "wakeWordName" { app.stopWake(); app.wakeTick() }''')
swift = replace_once(swift, '''    static let src = Bundle.main.object(forInfoDictionaryKey: "ZunoSource") as? String ?? ""''',
                     '''    static let src = "" // Updates are built separately from startup.''')
swift = replace_once(swift, '''        if src.isEmpty || ProcessInfo.processInfo.environment["ZUNO_DIR"] != nil { status = "Preview build"; done(); return }''',
                     '''        if src.isEmpty || ProcessInfo.processInfo.environment["ZUNO_DIR"] != nil {
            status = "Built from the Zuno checkout."
            NSWorkspace.shared.open(URL(string: "https://github.com/ruvp20/AION/releases")!)
            done(); return
        }''')
swift = swift.replace('https://github.com/joinhackyard/clover")!)', 'https://github.com/ruvp20/AION")!)')

# Check the macOS grant before entering any ScreenCaptureKit path. The OS can
# invalidate a grant after a change of signing identity, even under the same app name.
swift = replace_once(swift, '''        case "screen":
            // First click: only macOS's own prompt (its button lands on the right list). Opening Settings at the
            // same time put people in the wrong section; later clicks, when macOS won't prompt again, open Settings.
            if UserDefaults.standard.bool(forKey: "askedScreen") { if !CGPreflightScreenCaptureAccess() { settings("ScreenCapture") } }
            else { UserDefaults.standard.set(true, forKey: "askedScreen"); if CGRequestScreenCaptureAccess() { screenGrantedDuringSetup = true } else { help("ScreenCapture") } }
''', '''        case "screen":
            if !CGPreflightScreenCaptureAccess() { settings("ScreenCapture") }
''')
swift = replace_once(swift, '''            await Self.captureStop?.value
            let all = try? await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:false)
            guard let self, generation == token, shown else { return }
''', '''            await Self.captureStop?.value
            guard let self, generation == token, shown else { return }
            guard CGPreflightScreenCaptureAccess() else { starting = false; return }
            let all = try? await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:false)
            guard generation == token, shown else { return }
''')
swift = replace_once(swift, '        let capturing = (try? capture.run()) != nil',
                     '        let capturing = CGPreflightScreenCaptureAccess() && (try? capture.run()) != nil')
swift = replace_once(swift, 'if [4, 5].contains(CommandLine.arguments.count), CommandLine.arguments[1] == "--look" {\n',
                     '''if [4, 5].contains(CommandLine.arguments.count), CommandLine.arguments[1] == "--look" {
    guard CGPreflightScreenCaptureAccess() else { exit(EX_NOPERM) }
    guard !NSScreen.screens.isEmpty else { exit(1) }
''')
swift = replace_once(swift, '   // ScreenCaptureKit needs a window-server connection; without it the fallback screencapture shows the box',
                     '   // ScreenCaptureKit needs a window-server connection.')
swift = replace_once(swift, 'if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "--text" {\n',
                     '''if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "--text" {
    guard CGPreflightScreenCaptureAccess() else { exit(EX_NOPERM) }
''')
# The accurate Vision model can stall while initializing in the short-lived
# window reader on macOS 27. Use Vision's fast model for UI text.
swift = replace_once(swift, '            let req = VNRecognizeTextRequest(); req.usesLanguageCorrection = false\n',
                     '''            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .fast
            req.usesLanguageCorrection = false
''')
swift = replace_once(swift, '    static func fingerprint(_ map: Map, around spot: CGPoint? = nil) -> [UInt8] {\n',
                     '''    static func fingerprint(_ map: Map, around spot: CGPoint? = nil) -> [UInt8] {
        guard CGPreflightScreenCaptureAccess() else { return [] }
''')
swift = replace_once(swift, '        self.format = format; self.feed = feed; self.micFeed = micFeed\n',
                     '''        guard CGPreflightScreenCaptureAccess() else { throw NSError(domain: "Meeting", code: Int(EX_NOPERM)) }
        self.format = format; self.feed = feed; self.micFeed = micFeed
''')
swift = replace_once(swift, '''                    let all = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
''', '''                    guard CGPreflightScreenCaptureAccess() else {
                        js("error", "Allow Zuno in System Settings → Screen & System Audio Recording.")
                        return
                    }
                    let all = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
''')
(stage / 'main.swift').write_text(swift)

for name in ('clover.py', 'clover_engine.py'):
    text = brand((source / name).read_text())
    if name == 'clover.py':
        text = replace_once(text, "|clover|please", "|zuno|please")
        text = replace_once(text, '''    exact = [a for a in apps if key(a) == key(w)]''',
                            '''    requested = key(w)
    if requested in {'github', 'githup', 'geitub', 'geethub', 'geethubdekstop', 'geethubdesktop'} and 'GitHub Desktop' in apps:
        return 'GitHub Desktop'
    exact = [a for a in apps if key(a) == requested]''')
        text = replace_once(text, '''        # Zuno.app takes it, leaving its own box out; plain screencapture is the fallback (box included)
        try:
            r = subprocess.run([APP, '--look', str(i), path] + ([str(window['windowID'])] if i == home else []), capture_output=True, text=True)
        except FileNotFoundError:
            r = subprocess.CompletedProcess([APP], 1, stdout='')
        if r.returncode:
            subprocess.run(['screencapture', '-x', '-D', str(i), '-t', 'jpg', path])
            subprocess.run(['sips', '-Z', '1280', '-s', 'formatOptions', '70', path], capture_output=True)
''', '''        # The signed app checks Screen Recording access before capturing.
        try:
            r = subprocess.run([APP, '--look', str(i), path] + ([str(window['windowID'])] if i == home else []), capture_output=True, text=True)
        except FileNotFoundError:
            return None
        if r.returncode or not os.path.isfile(path):
            Path(path).unlink(missing_ok=True)
            return None
''')
        text = replace_once(text, 'if os.path.exists(r[0])]\n    if target:', 'if r is not None]\n    if target:')
        text = text.replace('github.com/joinhackyard/clover/issues/new', 'github.com/ruvp20/AION/issues/new')
    target = resources / name
    target.write_text(text)
    target.chmod(0o755)

shutil.copytree(source / 'ui', resources / 'ui', ignore=shutil.ignore_patterns('AppIcon.icns'))
logo = (root / 'Resources' / 'Zuno.png').read_bytes()
logo_url = 'data:image/png;base64,' + base64.b64encode(logo).decode('ascii')
logo_image = f'<image x="-32" y="-32" width="64" height="64" href="{logo_url}"/>'
(resources / 'Zuno.png').write_bytes(logo)
for page in (resources / 'ui').glob('*.html'):
    html = brand(page.read_text())
    html = html.replace('Zuno by Hackyard', 'Zuno · based on Clover by Hackyard')
    if page.name in {'settings.html', 'onboarding.html'}:
        html = re.sub(r'(<symbol id="clover"[^>]*>).*?(</symbol>)',
                      lambda match: match[1] + logo_image + match[2], html, count=1, flags=re.S)
    if page.name == 'onboarding.html':
        html = re.sub(r'(<svg id="heromark"[^>]*>).*?(</svg>)',
                      lambda match: match[1] + logo_image + match[2], html, count=1, flags=re.S)
    if page.name == 'settings.html':
        html = html.replace('by <em>Hackyard</em>', 'based on <em>Clover</em>')
        html = html.replace('by <b>Hackyard</b> · open source', 'Based on <b>Clover by Hackyard</b> · MIT')
        html = html.replace('github.com/joinhackyard/clover</span>', 'github.com/ruvp20/AION</span>')
        html = html.replace('<div class="row" id="autoUpdateRow">', '<div class="row" id="autoUpdateRow" style="display:none">')
        html = html.replace('Check for updates', 'Published releases').replace('Check Now</button>', 'View Releases</button>')
    page.write_text(html)
shutil.copytree(source / 'ui' / 'sounds', resources / 'sounds')
shutil.copy2(source / 'ui' / 'sounds' / 'Bloom.wav', resources)
for name in ('LICENSE', 'THIRD_PARTY_NOTICES.md'):
    shutil.copy2(source / name, resources)
shutil.copy2(root / 'docs' / 'PROGRESS.md', resources)

info = {
    'CFBundleIdentifier': 'com.ruvp20.ion', 'CFBundleName': 'Zuno', 'CFBundleDisplayName': 'Zuno',
    'CFBundleExecutable': 'Zuno', 'CFBundleVersion': '1000002', 'CFBundleShortVersionString': version,
    'CFBundlePackageType': 'APPL', 'CFBundleIconFile': 'Zuno.icns', 'LSUIElement': True, 'LSMinimumSystemVersion': '26.0',
    'LSMultipleInstancesProhibited': True, 'ZunoCommit': '6a61800f0ce7f9aa47696c81ffae052e41605138',
    'NSMicrophoneUsageDescription': 'Zuno uses the microphone for voice requests and the optional wake word.',
    'NSSpeechRecognitionUsageDescription': 'Zuno listens for its name and transcribes your words on this Mac.',
    'NSAppleEventsUsageDescription': 'Zuno controls Finder, Chrome, Music and other apps you ask it to use.',
    'NSCalendarsFullAccessUsageDescription': 'Zuno reads calendar details and makes changes you request. Relevant details may go to your chosen AI model.',
}
(contents / 'Info.plist').write_bytes(plistlib.dumps(info))
