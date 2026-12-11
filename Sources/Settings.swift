import AVFoundation
import SwiftUI
import Speech

private enum Pane: String, CaseIterable {
    case general = "General", voice = "Voice", intelligence = "Intelligence"
    case apps = "Apps & Search", appearance = "Box & Display", about = "About"
    var icon: (String, Color) {
        switch self {
        case .general: return ("gearshape.fill", .gray)
        case .voice: return ("waveform", .red)
        case .intelligence: return ("sparkles", .purple)
        case .apps: return ("square.grid.2x2.fill", .blue)
        case .appearance: return ("macwindow", .indigo)
        case .about: return ("info.circle", .teal)
        }
    }
}

private final class PanelState: ObservableObject {
    @Published var pane = Pane.general
    @Published var testing = false
    @Published var result = ""
    @Published var languages = [String]()
}

struct Settings: View {
    @AppStorage("provider") private var provider = Provider.apple.rawValue
    @AppStorage("model") private var model = ""
    @AppStorage("search") private var search = SearchEngine.off.rawValue
    @AppStorage("locale") private var locale = "en-US"
    @AppStorage("float") private var floats = true
    @AppStorage("wake") private var wake = false
    @AppStorage("editor") private var editor = ""
    @AppStorage("motion") private var motion = true
    @ObservedObject private var panel = PanelState()
    @Environment(\.accessibilityReduceMotion) private var reduced

    private func icon(_ item: Pane, size: CGFloat) -> some View {
        Image(systemName: item.icon.0).font(.system(size: size * 0.58, weight: .medium))
            .foregroundStyle(.white).frame(width: size, height: size)
            .background(item.icon.1.gradient, in: RoundedRectangle(cornerRadius: size * 0.26))
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 9) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ION").font(.headline)
                        Text("Personal assistant").font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(.bottom, 16)
                ForEach(Pane.allCases, id: \.self) { item in
                    Button {
                        withAnimation(reduced ? nil : .easeOut(duration: 0.18)) { panel.pane = item }
                    } label: {
                        HStack(spacing: 9) {
                            icon(item, size: 22)
                            Text(item.rawValue)
                            Spacer()
                        }.padding(.horizontal, 9).frame(height: 34).contentShape(Rectangle())
                            .background(panel.pane == item ? Color.primary.opacity(0.09) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 8))
                            .overlay(alignment: .leading) {
                                if panel.pane == item { Capsule().fill(Color.accentColor).frame(width: 3, height: 16) }
                            }
                    }.buttonStyle(.plain).accessibilityAddTraits(panel.pane == item ? .isSelected : [])
                }
                Spacer()
                Label(Host.description, systemImage: "cpu").font(.caption).foregroundStyle(.secondary).padding(8)
            }.padding(12).padding(.top, 10).frame(width: 208).background(.thinMaterial)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    icon(panel.pane, size: 34)
                    Text(panel.pane.rawValue).font(.title2.bold())
                }.padding(.horizontal, 24).padding(.top, 24)
                Form { content }.formStyle(.grouped).id(panel.pane)
            }.frame(width: 510)
        }.frame(height: 495)
        .task {
            panel.languages = await SpeechTranscriber.installedLocales.map {
                $0.identifier.replacingOccurrences(of: "_", with: "-")
            }.sorted()
        }
    }

    @ViewBuilder private var content: some View {
        switch panel.pane {
        case .general:
            Section("Keyboard shortcuts") {
                LabeledContent("Hold to talk", value: "⌃ ⌥ Space")
                LabeledContent("Show ION", value: "⌘ 1")
                LabeledContent("Settings", value: "⌘ ,")
                LabeledContent("Cancel or dismiss", value: "Esc")
            }
            Section("Hands-free") {
                Toggle("Listen for “Hey ION”", isOn: $wake)
                Text("When enabled, ION keeps the microphone active while idle, including when hidden. Speech is recognized on this Mac.").foregroundStyle(.secondary)
            }
        case .voice:
            Section("On-device recognition") {
                Toggle("Listen for “Hey ION”", isOn: $wake)
                Picker("Speech language", selection: $locale) {
                    ForEach(Array(Set(panel.languages + [locale])).sorted(), id: \.self) { id in
                        Text(Locale.current.localizedString(forIdentifier: id) ?? id).tag(id)
                    }
                }
                LabeledContent("Microphone", value: AVCaptureDevice.default(for: .audio)?.localizedName ?? "No input device")
                Text(panel.languages.contains(locale) ? "The speech model is installed." : "Choose an installed speech language or add it in macOS Settings.")
                    .foregroundStyle(.secondary)
            }
            Section("Voice controls") {
                Text("Say “Hey ION, open GitHub and Notes.” Pause after your command to submit it. For manual input, click the orb to start and again to finish.")
                Text("Wake listening uses your microphone until you turn it off or quit ION.").foregroundStyle(.secondary)
            }
        case .intelligence:
            Section("Answer questions") {
                Picker("Model provider", selection: $provider) {
                    ForEach(Provider.allCases, id: \.rawValue) { Text($0.rawValue).tag($0.rawValue) }
                }.onChange(of: provider) { panel.result = "" }
                if provider == Provider.ollama.rawValue {
                    TextField("Installed model", text: $model, prompt: Text("Model name from ollama list"))
                    Text("Questions go to Ollama on this Mac at 127.0.0.1:11434.")
                } else if provider == Provider.apple.rawValue { Text(Provider.appleStatus) }
                if provider != Provider.rules.rawValue {
                    HStack {
                        Button(panel.testing ? "Testing…" : "Test model") {
                            panel.testing = true
                            panel.result = ""
                            Task {
                                defer { panel.testing = false }
                                do {
                                    _ = try await Provider.selected.answer("Reply with OK.")
                                    panel.result = "Model responded."
                                } catch { panel.result = error.localizedDescription }
                            }
                        }
                        Text(panel.result).foregroundStyle(.secondary)
                    }
                }
            }.disabled(panel.testing)
        case .apps:
            Section("App names") {
                TextField("My editor", text: $editor, prompt: Text("Installed app name"))
                LabeledContent("GitHub", value: "GitHub Desktop")
                LabeledContent("Chrome", value: "Google Chrome")
                LabeledContent("VS Code", value: "Visual Studio Code")
            }
            Section("Browser") {
                Picker("Web search", selection: $search) {
                    ForEach(SearchEngine.allCases, id: \.rawValue) { Text($0.rawValue).tag($0.rawValue) }
                }
                Text("“Search for” sends your query to this service. “Open Search” launches the installed app.").foregroundStyle(.secondary)
            }
        case .appearance:
            Section("Assistant window") {
                Toggle("Keep ION above other windows", isOn: $floats)
                Toggle("Animate the orb", isOn: $motion)
                Text("ION follows Reduce Motion and pauses animation when hidden. Click the minus button to collapse the window to the orb.").foregroundStyle(.secondary)
            }
        case .about:
            Section("This device") {
                LabeledContent("ION", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                LabeledContent("System", value: Host.name)
                LabeledContent("Processor", value: Host.architecture)
                LabeledContent("App control", value: "macOS Workspace")
            }
            Section {
                Button("Open licenses and acknowledgments") {
                    NSWorkspace.shared.open(Bundle.main.resourceURL!.appendingPathComponent("licenses"))
                }
            }
        }
    }
}
