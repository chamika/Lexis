import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @State private var testStatus: String?
    @State private var testing = false
    @State private var trusted = TextReplacer.isTrusted(prompt: false)

    var body: some View {
        Form {
            Section("API") {
                Picker("Provider", selection: $settings.provider) {
                    ForEach(APIProvider.allCases) { Text($0.displayName).tag($0) }
                }
                .onChange(of: settings.provider) { testStatus = nil }
                TextField("Base URL", text: $settings.baseURL, prompt: Text(settings.provider.defaultBaseURL))
                SecureField("API key", text: $settings.apiKey, prompt: Text(settings.provider.keyPrompt))
                TextField("Proofread model", text: $settings.proofreadModel, prompt: Text(settings.provider.defaultModel))
                TextField("Rewrite model", text: $settings.rewriteModel, prompt: Text("same as proofread"))
                HStack {
                    Button(testing ? "Testing…" : "Test Connection") { test() }.disabled(testing)
                    if let testStatus {
                        Text(testStatus).font(.caption).foregroundStyle(.secondary).lineLimit(2).textSelection(.enabled)
                    }
                }
                Text(settings.provider.help)
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Replace in place") {
                HStack {
                    Image(systemName: trusted ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .foregroundStyle(trusted ? .green : .orange)
                    Text(trusted ? "Accessibility access granted" : "Accessibility access needed to paste results back")
                    Spacer()
                    if !trusted {
                        Button("Grant…") {
                            _ = TextReplacer.isTrusted(prompt: true)
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                        }
                    }
                }
                if !trusted {
                    Text("Already switched on but still shown here? macOS may be holding a grant for an older build. Select Lexis in that list, remove it with –, then click Grant… again.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Usage") {
                Text("Select text in any app, right-click, and choose **Lexis Proofread** (or Services → Lexis Proofread). If it doesn't appear, enable it in System Settings → Keyboard → Keyboard Shortcuts → Services → Text.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        // Poll while not granted: the toggle lives in System Settings, and Lexis gets no event when it flips.
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            if !trusted { trusted = TextReplacer.isTrusted(prompt: false) }
        }
    }

    private func test() {
        testing = true
        testStatus = nil
        Task {
            defer { testing = false }
            do {
                let engine = try settings.makeEngine()
                let out = try await engine.proofread("Thsi sentense have two speling mistake.")
                testStatus = "OK → \(out)"
            } catch {
                testStatus = error.localizedDescription
            }
        }
    }
}
