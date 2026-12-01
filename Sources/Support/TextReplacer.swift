import AppKit
import ApplicationServices

@MainActor
enum TextReplacer {
    enum Outcome { case pasted, copiedOnly }

    static func isTrusted(prompt: Bool) -> Bool {
        let options = ["AXTrustedCheckOptionPrompt": prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func copy(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    /// Puts `text` on the pasteboard, re-activates the app the text came from and sends ⌘V,
    /// then restores the previous clipboard. Falls back to copy-only without Accessibility access.
    static func replace(with text: String, in app: NSRunningApplication?) async -> Outcome {
        guard isTrusted(prompt: true) else {
            copy(text)
            return .copiedOnly
        }
        let pb = NSPasteboard.general
        let saved = snapshot(pb)
        copy(text)
        let ourChange = pb.changeCount

        app?.activate()
        try? await Task.sleep(for: .milliseconds(200))
        postCommandV()
        try? await Task.sleep(for: .milliseconds(700))

        // Only restore if nobody else has touched the clipboard in the meantime.
        if pb.changeCount == ourChange { restore(saved, to: pb) }
        return .pasted
    }

    private static func postCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let vKey: CGKeyCode = 0x09
        let down = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private static func snapshot(_ pb: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (pb.pasteboardItems ?? []).map { item in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types { if let data = item.data(forType: type) { dict[type] = data } }
            return dict
        }
    }

    private static func restore(_ items: [[NSPasteboard.PasteboardType: Data]], to pb: NSPasteboard) {
        pb.clearContents()
        guard !items.isEmpty else { return }
        let restored = items.map { dict -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in dict { item.setData(data, forType: type) }
            return item
        }
        pb.writeObjects(restored)
    }
}
