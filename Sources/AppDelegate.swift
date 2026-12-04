import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static private(set) weak var shared: AppDelegate?

    private let serviceProvider = ServiceProvider()
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        // As a unit-test host this is an ad-hoc-signed copy with the same bundle ID. Don't register the
        // Service or open Settings (which checks Accessibility): either would leave TCC/pbs state pinned
        // to this throwaway build instead of the installed app.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return }
        NSApp.servicesProvider = serviceProvider
        NSUpdateDynamicServices()
        DebugSnapshot.installIfEnabled()

        let settings = SettingsStore.shared
        if settings.apiKey.isEmpty && settings.baseURL == settings.provider.defaultBaseURL {
            showSettings()
        }
    }

    func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 520, height: 480),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.title = "Lexis Settings"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(settings: SettingsStore.shared))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// Fallback entry point: proofread whatever text is on the clipboard.
    func proofreadClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            NSSound.beep()
            return
        }
        ProofreadCoordinator.shared.proofread(text, sourceApp: nil)
    }
}
