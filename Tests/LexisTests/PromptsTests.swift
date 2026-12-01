import XCTest
@testable import Lexis

final class PromptsTests: XCTestCase {
    func testStripFrontmatter() {
        let md = "---\nname: humanizer\nmetadata:\n  version: \"4\"\n---\n\n# Title\nBody"
        XCTAssertEqual(Prompts.stripFrontmatter(md), "# Title\nBody")
        XCTAssertEqual(Prompts.stripFrontmatter("# No frontmatter"), "# No frontmatter")
    }

    func testBundledHumanizerSkillLoadsAndIsEmbedded() throws {
        let skill = try Prompts.loadHumanizerSkill(bundle: Bundle(for: SettingsStore.self))
        XCTAssertTrue(skill.contains("Humanizer"))
        let system = Prompts.humanizerSystem(skill: skill)
        XCTAssertTrue(system.contains("embedded mode"))
        XCTAssertTrue(system.contains("# Humanizer: remove AI writing patterns"))
        XCTAssertFalse(system.contains("name: humanizer"), "frontmatter should be stripped")
    }

    func testRewriteInstructionsAppendedOnlyWhenPresent() {
        XCTAssertFalse(Prompts.rewriteSystem(instructions: "  \n").contains("Additional instructions"))
        let p = Prompts.rewriteSystem(instructions: "make it formal")
        XCTAssertTrue(p.hasSuffix("Additional instructions from the writer (follow these):\nmake it formal"))
    }

    func testHumanizerUserMessage() {
        let withInstr = Prompts.humanizerUser(text: "Draft", instructions: "shorter", voiceSample: nil)
        XCTAssertTrue(withInstr.contains("<writer_instructions>"))
        XCTAssertFalse(withInstr.contains("<voice_sample>"))
        XCTAssertTrue(withInstr.hasSuffix("<text>\nDraft\n</text>"))
        let withSample = Prompts.humanizerUser(text: "Draft", instructions: "", voiceSample: "orig")
        XCTAssertFalse(withSample.contains("<writer_instructions>"))
        XCTAssertTrue(withSample.contains("<voice_sample>\norig\n</voice_sample>"))
    }

    func testCleanOutput() {
        XCTAssertEqual(Prompts.cleanOutput("  Fixed text. \n", original: "fixd text"), "Fixed text.")
        XCTAssertEqual(Prompts.cleanOutput("Fixed", original: "fixd\n"), "Fixed\n")
        XCTAssertEqual(Prompts.cleanOutput("Fixed", original: "  fixd"), "  Fixed")
        XCTAssertEqual(Prompts.cleanOutput("<text>\nFixed\n</text>", original: "x"), "Fixed")
        XCTAssertEqual(Prompts.cleanOutput("```text\nFixed\n```", original: "x"), "Fixed")
        XCTAssertEqual(Prompts.cleanOutput("\"Fixed\"", original: "fixd"), "Fixed")
        XCTAssertEqual(Prompts.cleanOutput("\"Quoted\"", original: "\"quotd\""), "\"Quoted\"")
        XCTAssertEqual(Prompts.cleanOutput("<think>hmm</think>\nFixed", original: "x"), "Fixed")
    }
}
