import SwiftUI

struct Settings: View {
    @AppStorage("provider") private var provider = Provider.apple.rawValue
    @AppStorage("model") private var model = ""
    @AppStorage("search") private var search = SearchEngine.off.rawValue
    @AppStorage("locale") private var locale = "en-US"
    @AppStorage("float") private var floats = true
    @ObservedObject private var probe = Probe()

    var body: some View {
        Form {
            Section("Intelligence") {
                Picker("Answer questions with", selection: $provider) {
                    ForEach(Provider.allCases, id: \.rawValue) { Text($0.rawValue).tag($0.rawValue) }
                }
                if provider == Provider.ollama.rawValue {
                    TextField("Installed model", text: $model, prompt: Text("Model name from ollama list"))
                    Text("ION sends questions to Ollama on this Mac at 127.0.0.1:11434. Choose a local model for offline use.")
                } else if provider == Provider.apple.rawValue {
                    Text(Provider.appleStatus)
                }
                if provider != Provider.rules.rawValue {
                    HStack {
                        Button(probe.testing ? "Testing…" : "Test model") {
                            probe.testing = true
                            probe.result = ""
                            Task {
                                do {
                                    _ = try await Provider.selected.answer("Reply with OK.")
                                    probe.result = "Model responded."
                                } catch { probe.result = error.localizedDescription }
                                probe.testing = false
                            }
                        }.disabled(probe.testing)
                        Text(probe.result).foregroundStyle(.secondary)
                    }
                }
            }.disabled(probe.testing)
            Section("Voice") {
                Picker("Recognition language", selection: $locale) {
                    ForEach(["en-US","en-IN","en-GB","hi-IN","es-ES","fr-FR","de-DE"], id: \.self) { id in
                        Text(Locale.current.localizedString(forIdentifier: id) ?? id).tag(id)
                    }
                }
                Text("Click the orb to speak and click again to finish. Press Escape to cancel. Audio uses on-device recognition.")
            }
            Section("Assistant") {
                Picker("Web search", selection: $search) {
                    ForEach(SearchEngine.allCases, id: \.rawValue) { Text($0.rawValue).tag($0.rawValue) }
                }
                Toggle("Keep ION above other windows", isOn: $floats)
                Text("Try “open Safari and open Notes” or “what time is it?”. Press ⌘1 to return to the assistant.")
            }
            Section {
                Button("Open licenses and acknowledgments") {
                    NSWorkspace.shared.open(Bundle.main.resourceURL!.appendingPathComponent("licenses"))
                }
            }
        }.formStyle(.grouped).frame(width: 490, height: 520)
    }
}


private final class Probe: ObservableObject {
    @Published var testing = false
    @Published var result = ""
}
