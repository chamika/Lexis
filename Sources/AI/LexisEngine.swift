import Foundation

enum RewriteStage: String, Sendable {
    case rewriting = "Rewriting…"
    case humanizing = "Humanizing…"
}

/// The two operations Lexis offers, built on any `ChatCompleting` client.
struct LexisEngine: Sendable {
    let client: ChatCompleting
    let proofreadModel: String
    let rewriteModel: String
    let humanizerSkill: String
    var proofreadTemperature: Double? = 0
    var rewriteTemperature: Double? = 0.7

    func proofread(_ text: String) async throws -> String {
        let raw = try await client.complete(
            model: proofreadModel,
            messages: [.system(Prompts.proofreadSystem), .user(Prompts.wrap(text))],
            temperature: proofreadTemperature
        )
        return Prompts.cleanOutput(raw, original: text)
    }

    /// Pass 1 rewrites per the optional instructions; pass 2 runs that result through the humanizer.
    func rewrite(
        _ text: String,
        instructions: String,
        onStage: @Sendable (RewriteStage) async -> Void = { _ in }
    ) async throws -> String {
        await onStage(.rewriting)
        let draft = try await client.complete(
            model: rewriteModel,
            messages: [.system(Prompts.rewriteSystem(instructions: instructions)), .user(Prompts.wrap(text))],
            temperature: rewriteTemperature
        )
        let cleanDraft = Prompts.cleanOutput(draft, original: text)
        try Task.checkCancellation()

        await onStage(.humanizing)
        let hasInstructions = !instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        // With no instructions, the writer's own text is the best voice sample. With instructions
        // (e.g. "more formal") it would pull the result back toward the old voice, so leave it out.
        let sample = hasInstructions ? nil : text.trimmingCharacters(in: .whitespacesAndNewlines)
        let final = try await client.complete(
            model: rewriteModel,
            messages: [
                .system(Prompts.humanizerSystem(skill: humanizerSkill)),
                .user(Prompts.humanizerUser(
                    text: cleanDraft.trimmingCharacters(in: .whitespacesAndNewlines),
                    instructions: instructions,
                    voiceSample: sample)),
            ],
            temperature: rewriteTemperature
        )
        return Prompts.cleanOutput(final, original: text)
    }
}
