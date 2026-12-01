import AppKit

/// Opt-in verification hook: `defaults write dev.chamika.Lexis LexisDebugSnapshots -bool YES`, then post the
/// distributed notification `dev.chamika.Lexis.snapshot` with the output PNG path as its object.
/// The app renders its own visible panel, so no Screen Recording permission is needed. Off by default.
@MainActor
enum DebugSnapshot {
    private static var observer: NSObjectProtocol?

    static func installIfEnabled() {
        guard UserDefaults.standard.bool(forKey: "LexisDebugSnapshots") else { return }
        observer = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("dev.chamika.Lexis.snapshot"), object: nil, queue: .main
        ) { note in
            let path = note.object as? String
            MainActor.assumeIsolated { if let path { snapshot(to: path) } }
        }
        // `dev.chamika.Lexis.rewrite` with the instructions as its object presses Rewrite on the open panel.
        rewriteObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("dev.chamika.Lexis.rewrite"), object: nil, queue: .main
        ) { note in
            let instructions = note.object as? String ?? ""
            MainActor.assumeIsolated { ProofreadCoordinator.shared.debugRewrite(instructions: instructions) }
        }
    }
    private static var rewriteObserver: NSObjectProtocol?

    private static func snapshot(to path: String) {
        guard let window = NSApp.windows.first(where: { $0 is ResultPanel && $0.isVisible })
                ?? NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }),
              let view = window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
