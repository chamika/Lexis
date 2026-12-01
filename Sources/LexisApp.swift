import SwiftUI

@main
struct LexisApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Lexis", systemImage: "text.badge.checkmark") {
            Button("Proofread Clipboard") { appDelegate.proofreadClipboard() }
            Divider()
            Button("Settings…") { appDelegate.showSettings() }
                .keyboardShortcut(",")
            Divider()
            Button("Quit Lexis") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}
