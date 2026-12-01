import AppKit
import SwiftUI

@MainActor
final class ResultViewModel: ObservableObject {
    enum Mode: Equatable { case proofread, rewrite }
    enum Phase: Equatable {
        case working(String)
        case done
        case failed(String)
    }

    let original: String
    let sourceApp: NSRunningApplication?
    private let engineProvider: () throws -> LexisEngine
    var onClose: () -> Void = {}

    @Published private(set) var mode: Mode = .proofread
    @Published private(set) var phase: Phase = .working("Proofreading…")
    @Published private(set) var result: String = ""
    @Published private(set) var segments: [DiffSegment] = []
    @Published var showDiff = true
    @Published var instructions = ""
    @Published var notice: String?

    private var task: Task<Void, Never>?

    init(original: String, sourceApp: NSRunningApplication?, engineProvider: @escaping () throws -> LexisEngine) {
        self.original = original
        self.sourceApp = sourceApp
        self.engineProvider = engineProvider
    }

    var isWorking: Bool { if case .working = phase { return true } else { return false } }
    var hasResult: Bool { phase == .done && !result.isEmpty }
    var changeCount: Int { WordDiff.changeCount(segments) }
    var unchanged: Bool { hasResult && result == original }

    func startProofread() {
        mode = .proofread
        showDiff = true
        run(status: "Proofreading…") { engine, _ in try await engine.proofread(self.original) }
    }

    func startRewrite() {
        mode = .rewrite
        showDiff = false
        let instructions = self.instructions
        run(status: RewriteStage.rewriting.rawValue) { engine, setStatus in
            try await engine.rewrite(self.original, instructions: instructions) { stage in
                await setStatus(stage.rawValue)
            }
        }
    }

    private func run(status: String, _ work: @escaping (LexisEngine, @escaping @Sendable (String) async -> Void) async throws -> String) {
        task?.cancel()
        notice = nil
        phase = .working(status)
        let engine: LexisEngine
        do { engine = try engineProvider() } catch {
            phase = .failed(error.localizedDescription)
            return
        }
        let setStatus: @Sendable (String) async -> Void = { [weak self] s in
            await MainActor.run { self?.phase = .working(s) }
        }
        task = Task { [weak self] in
            do {
                let output = try await work(engine, setStatus)
                guard let self, !Task.isCancelled else { return }
                self.result = output
                self.segments = WordDiff.diff(self.original, output)
                self.phase = .done
            } catch is CancellationError {
                return
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.phase = .failed(error.localizedDescription)
            }
        }
    }

    func copy() {
        guard hasResult else { return }
        TextReplacer.copy(result)
        notice = "Copied to clipboard"
    }

    func replace() {
        guard hasResult else { return }
        let text = result
        let app = sourceApp
        close()
        Task { @MainActor in
            let outcome = await TextReplacer.replace(with: text, in: app)
            if outcome == .copiedOnly {
                let alert = NSAlert()
                alert.messageText = "Copied — press ⌘V to paste"
                alert.informativeText = "To replace text automatically, allow Lexis in System Settings → Privacy & Security → Accessibility."
                alert.runModal()
            }
        }
    }

    func cancel() { close() }

    func close() {
        task?.cancel()
        task = nil
        onClose()
    }
}
