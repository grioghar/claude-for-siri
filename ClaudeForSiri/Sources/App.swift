import AppIntents
import SwiftUI

@main
struct ClaudeForSiriApp: App {
    init() {
        ClaudeShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup("Claude for Siri") {
            SetupView()
                .frame(width: 460)
                .fixedSize()
        }
        .windowResizability(.contentSize)
    }
}

struct SetupView: View {
    @State private var apiKey = Keychain.read() ?? ""
    @AppStorage("model") private var model = "claude-opus-5-5"
    @AppStorage("effort") private var effort = "low"
    @State private var status = ""
    @State private var testQuestion = "In one sentence, who are you?"
    @State private var testing = false

    var body: some View {
        Form {
            Section("Anthropic API key") {
                SecureField("sk-ant-…", text: $apiKey)
                HStack {
                    Button("Save key") {
                        status = Keychain.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                            ? "Saved to Keychain." : "Couldn't save to Keychain."
                    }
                    .disabled(apiKey.isEmpty)
                    Link("Get a key", destination: URL(string: "https://console.anthropic.com/settings/keys")!)
                }
            }

            Section("Model") {
                Picker("Model", selection: $model) {
                    ForEach(Settings.models, id: \.self) { Text($0) }
                }
                Picker("Effort", selection: $effort) {
                    ForEach(Settings.efforts, id: \.self) { Text($0) }
                }
                Text("Siri gives an app limited time to answer, so low effort is the default.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Test") {
                TextField("Question", text: $testQuestion)
                Button(testing ? "Asking…" : "Ask Claude") {
                    testing = true
                    Task {
                        do { status = try await ClaudeClient.shared.ask(testQuestion, continuing: false) }
                        catch { status = error.localizedDescription }
                        testing = false
                    }
                }
                .disabled(testing)
            }

            Section("Use it with Siri") {
                Text("Say “Ask Claude for Siri”, “Talk to Claude for Siri”, or “New Claude for Siri conversation”. Siri will ask for your question and read Claude's answer aloud. The same actions appear in the Shortcuts app.")
                    .font(.callout)
                Link("Open Shortcuts", destination: URL(string: "shortcuts://")!)
            }

            if !status.isEmpty {
                Text(status).textSelection(.enabled).font(.callout)
            }
        }
        .formStyle(.grouped)
        .padding(.vertical, 8)
    }
}
