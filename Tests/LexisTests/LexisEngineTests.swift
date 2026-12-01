import XCTest
@testable import Lexis

actor FakeChat: ChatCompleting {
    struct Call: Sendable { let model: String; let messages: [ChatMessage]; let temperature: Double? }
    private(set) var calls: [Call] = []
    private var replies: [String]

    init(replies: [String]) { self.replies = replies }

    func complete(model: String, messages: [ChatMessage], temperature: Double?) async throws -> String {
        calls.append(.init(model: model, messages: messages, temperature: temperature))
        return replies.isEmpty ? "" : replies.removeFirst()
    }
}

final class LexisEngineTests: XCTestCase {
    private func engine(_ fake: FakeChat) -> LexisEngine {
        LexisEngine(client: fake, proofreadModel: "proof-m", rewriteModel: "rewrite-m",
                    humanizerSkill: "---\nname: humanizer\n---\n# Humanizer: remove AI writing patterns\nRULES")
    }

    func testProofreadSingleCall() async throws {
        let fake = FakeChat(replies: ["I have the cat."])
        let out = try await engine(fake).proofread("I has teh cat.\n")
        XCTAssertEqual(out, "I have the cat.\n")
        let calls = await fake.calls
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(calls[0].model, "proof-m")
        XCTAssertEqual(calls[0].temperature, 0)
        XCTAssertEqual(calls[0].messages[0].content, Prompts.proofreadSystem)
        XCTAssertEqual(calls[0].messages[1].content, "<text>\nI has teh cat.\n\n</text>")
    }

    func testRewriteIsTwoPassesInOrder() async throws {
        let fake = FakeChat(replies: ["DRAFT from pass one", "FINAL from humanizer"])
        let stages = StageLog()
        let out = try await engine(fake).rewrite("orig text", instructions: "more formal") { await stages.add($0) }
        XCTAssertEqual(out, "FINAL from humanizer")

        let calls = await fake.calls
        XCTAssertEqual(calls.count, 2)
        XCTAssertTrue(calls.allSatisfy { $0.model == "rewrite-m" })
        // Pass 1: rewrite prompt with the instructions, original text.
        XCTAssertTrue(calls[0].messages[0].content.contains("Additional instructions from the writer (follow these):\nmore formal"))
        XCTAssertEqual(calls[0].messages[1].content, "<text>\norig text\n</text>")
        // Pass 2: humanizer system prompt, input is pass 1's output (not the original).
        XCTAssertTrue(calls[1].messages[0].content.contains("RULES"))
        XCTAssertTrue(calls[1].messages[0].content.contains("embedded mode"))
        XCTAssertTrue(calls[1].messages[1].content.hasSuffix("<text>\nDRAFT from pass one\n</text>"))
        XCTAssertTrue(calls[1].messages[1].content.contains("more formal"))
        XCTAssertFalse(calls[1].messages[1].content.contains("<voice_sample>"))
        let logged = await stages.stages
        XCTAssertEqual(logged, [.rewriting, .humanizing])
    }

    func testRewriteWithoutInstructionsUsesOriginalAsVoiceSample() async throws {
        let fake = FakeChat(replies: ["draft", "final"])
        _ = try await engine(fake).rewrite("my own words", instructions: "  ")
        let calls = await fake.calls
        XCTAssertFalse(calls[0].messages[0].content.contains("Additional instructions"))
        XCTAssertTrue(calls[1].messages[1].content.contains("<voice_sample>\nmy own words\n</voice_sample>"))
        XCTAssertFalse(calls[1].messages[1].content.contains("<writer_instructions>"))
    }
}

actor StageLog {
    private(set) var stages: [RewriteStage] = []
    func add(_ s: RewriteStage) { stages.append(s) }
}
