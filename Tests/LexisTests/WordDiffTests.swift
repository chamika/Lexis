import XCTest
@testable import Lexis

final class WordDiffTests: XCTestCase {
    private func render(_ segs: [DiffSegment]) -> String {
        segs.map { s in
            switch s.kind {
            case .equal: return s.text
            case .delete: return "[-\(s.text)-]"
            case .insert: return "{+\(s.text)+}"
            }
        }.joined()
    }

    private func reconstruct(_ segs: [DiffSegment], keep: DiffSegment.Kind) -> String {
        segs.filter { $0.kind == .equal || $0.kind == keep }.map(\.text).joined()
    }

    func testTokenizeKeepsWhitespaceAndPunctuation() {
        XCTAssertEqual(WordDiff.tokenize("I don't  know, ok?"),
                       ["I", " ", "don't", "  ", "know", ",", " ", "ok", "?"])
    }

    func testIdenticalTextHasNoChanges() {
        let segs = WordDiff.diff("Hello world.", "Hello world.")
        XCTAssertEqual(segs, [.init(kind: .equal, text: "Hello world.")])
        XCTAssertEqual(WordDiff.changeCount(segs), 0)
    }

    func testWordSubstitutions() {
        let segs = WordDiff.diff("I has teh cat.", "I have the cat.")
        XCTAssertEqual(render(segs), "I [-has-]{+have+} [-teh-]{+the+} cat.")
        XCTAssertEqual(WordDiff.changeCount(segs), 2)
    }

    func testPunctuationOnlyChange() {
        XCTAssertEqual(render(WordDiff.diff("Hello world", "Hello, world.")), "Hello{+,+} world{+.+}")
    }

    func testWhitespaceChangeIsVisible() {
        XCTAssertEqual(render(WordDiff.diff("a  b", "a b")), "a[-  -]{+ +}b")
    }

    func testEmptyInputs() {
        XCTAssertEqual(WordDiff.diff("", ""), [])
        XCTAssertEqual(render(WordDiff.diff("", "new")), "{+new+}")
        XCTAssertEqual(render(WordDiff.diff("old", "")), "[-old-]")
    }

    func testUnicodeAndEmojiRoundTrip() {
        let old = "Café 👍🏽 naïve résumé teh end"
        let new = "Café 👍🏽 naïve résumé the end."
        let segs = WordDiff.diff(old, new)
        XCTAssertEqual(reconstruct(segs, keep: .delete), old)
        XCTAssertEqual(reconstruct(segs, keep: .insert), new)
        XCTAssertEqual(WordDiff.changeCount(segs), 2)
    }

    func testMultilineRoundTrip() {
        let old = "Line one has eror.\n\n- item won\n- item two"
        let new = "Line one has an error.\n\n- item one\n- item two"
        let segs = WordDiff.diff(old, new)
        XCTAssertEqual(reconstruct(segs, keep: .delete), old)
        XCTAssertEqual(reconstruct(segs, keep: .insert), new)
    }
}
