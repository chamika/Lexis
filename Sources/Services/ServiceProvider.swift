import AppKit

/// Receives the "Lexis Proofread" item from the Services / right-click menu (see NSServices in Info.plist).
@MainActor
final class ServiceProvider: NSObject {
    @objc func proofread(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let text = pboard.string(forType: .string) ?? pboard.string(forType: NSPasteboard.PasteboardType("public.utf8-plain-text"))
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            error.pointee = "Lexis: no text was selected." as NSString
            return
        }
        // Lexis never activates itself, so the frontmost app is the one the text came from.
        let source = NSWorkspace.shared.frontmostApplication
        let sourceApp = source?.bundleIdentifier == Bundle.main.bundleIdentifier ? nil : source
        ProofreadCoordinator.shared.proofread(text, sourceApp: sourceApp)
    }
}
