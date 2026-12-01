import SwiftUI

struct ResultView: View {
    @ObservedObject var model: ResultViewModel
    @FocusState private var promptFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            content
            if let notice = model.notice {
                Label(notice, systemImage: "checkmark.circle").font(.caption).foregroundStyle(.secondary)
            }
            rewriteBar
            Divider()
            buttons
        }
        .padding(16)
        .frame(minWidth: 520, idealWidth: 620, minHeight: 320, idealHeight: 420)
        .onExitCommand { model.cancel() }
    }

    private var header: some View {
        HStack {
            Image(systemName: model.mode == .proofread ? "text.badge.checkmark" : "wand.and.stars")
                .foregroundStyle(.tint)
            Text(model.mode == .proofread ? "Proofread" : "Rewrite").font(.headline)
            if model.hasResult {
                Text(summary).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if model.hasResult && !model.unchanged {
                Picker("", selection: $model.showDiff) {
                    Text("Changes").tag(true)
                    Text("Result").tag(false)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .labelsHidden()
            }
        }
    }

    private var summary: String {
        if model.unchanged { return "· No changes needed" }
        let n = model.changeCount
        return "· \(n) change\(n == 1 ? "" : "s")"
    }

    @ViewBuilder
    private var content: some View {
        Group {
            switch model.phase {
            case .working(let status):
                VStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(status).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let message):
                VStack(alignment: .leading, spacing: 8) {
                    Label("Something went wrong", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange).font(.headline)
                    Text(message).textSelection(.enabled)
                    HStack {
                        Button("Try Again") { model.mode == .proofread ? model.startProofread() : model.startRewrite() }
                        Button("Open Settings…") { AppDelegate.shared?.showSettings() }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            case .done:
                ScrollView {
                    Group {
                        if model.showDiff && !model.unchanged {
                            Text(DiffRenderer.attributed(model.segments))
                        } else {
                            Text(model.result)
                        }
                    }
                    .font(.system(size: 14))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(10)
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor)))
    }

    private var rewriteBar: some View {
        HStack(spacing: 8) {
            TextField("Optional rewrite instructions, e.g. “more concise”, “friendlier”", text: $model.instructions)
                .textFieldStyle(.roundedBorder)
                .focused($promptFocused)
                .onSubmit { if !model.isWorking { model.startRewrite() } }
            Button {
                model.startRewrite()
            } label: {
                Label("Rewrite", systemImage: "wand.and.stars")
            }
            .disabled(model.isWorking)
            if model.mode == .rewrite {
                Button("Proofread") { model.startProofread() }
                    .disabled(model.isWorking)
                    .help("Go back to a spelling and grammar fix only")
            }
        }
    }

    private var buttons: some View {
        HStack {
            Button("Cancel", role: .cancel) { model.cancel() }
            Spacer()
            Button("Copy") { model.copy() }
                .disabled(!model.hasResult)
                .keyboardShortcut("c", modifiers: [.command, .shift])
            Button("Replace") { model.replace() }
                .disabled(!model.hasResult || model.unchanged)
                .keyboardShortcut(.defaultAction)
        }
    }
}
