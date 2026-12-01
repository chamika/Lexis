import AppKit
import SwiftUI

/// Owns the single result panel. A new request replaces any panel already showing.
@MainActor
final class ProofreadCoordinator {
    static let shared = ProofreadCoordinator()

    private var panel: ResultPanel?
    private var model: ResultViewModel?
    private var closeObserver: NSObjectProtocol?

    func proofread(_ text: String, sourceApp: NSRunningApplication?) {
        dismiss()
        let model = ResultViewModel(original: text, sourceApp: sourceApp) {
            try SettingsStore.shared.makeEngine()
        }
        let panel = ResultPanel(rootView: ResultView(model: model))
        model.onClose = { [weak self] in self?.dismiss() }
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.panelDidClose() }
        }
        self.panel = panel
        self.model = model
        panel.positionNearMouse()
        panel.makeKeyAndOrderFront(nil)
        model.startProofread()
    }

    func debugRewrite(instructions: String) {
        model?.instructions = instructions
        model?.startRewrite()
    }

    private func panelDidClose() {
        model?.onClose = {}
        model?.close()
        teardown()
    }

    func dismiss() {
        guard let panel else { return }
        model?.onClose = {}
        model?.close()
        teardown()
        panel.close()
    }

    private func teardown() {
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        closeObserver = nil
        panel = nil
        model = nil
    }
}
