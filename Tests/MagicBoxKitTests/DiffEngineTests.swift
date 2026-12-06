import Testing
@testable import MagicBoxKit

@Suite struct DiffEngineTests {
    private func kinds(_ a: String, _ b: String, ignore: Bool = false) -> [String] {
        DiffEngine.compare(a, b, ignoreWhitespace: ignore).rows.map {
            "\($0.left.map(String.init) ?? "-"):\($0.right.map(String.init) ?? "-") \($0.kind)"
        }
    }

    @Test func pairsChangedRemovedAndAdded() {
        #expect(kinds("a\nb\nc\nd", "a\nB\nd\ne") == [
            "0:0 same", "1:1 changed", "2:- removed", "3:2 same", "-:3 added",
        ])
        let result = DiffEngine.compare("a\nb\nc\nd", "a\nB\nd\ne", ignoreWhitespace: false)
        #expect((result.added, result.removed, result.changed) == (1, 1, 1))
        #expect(result.hunks == [1..<3, 4..<5])
    }

    @Test func identicalAndEmpty() {
        #expect(DiffEngine.compare("", "", ignoreWhitespace: false).hunks.isEmpty)
        #expect(kinds("", "x") == ["0:0 changed"] || kinds("", "x") == ["-:0 added"])
        #expect(DiffEngine.compare("x\r\ny", "x\ny", ignoreWhitespace: false).hunks.isEmpty)
    }

    @Test func whitespaceAndLiteralComparison() {
        #expect(!DiffEngine.compare("  a ", "a", ignoreWhitespace: false).hunks.isEmpty)
        #expect(DiffEngine.compare("  a ", "a", ignoreWhitespace: true).hunks.isEmpty)
        #expect(!DiffEngine.compare("é", "e\u{301}", ignoreWhitespace: false).hunks.isEmpty)
    }

    @Test func inlineRangesAreUTF16() {
        let (left, right) = DiffEngine.inline("😀 USD ok", "😀 EUR ok")
        #expect(left.allSatisfy { $0.lowerBound >= 3 && $0.upperBound <= 6 })
        #expect(right.allSatisfy { $0.lowerBound >= 3 && $0.upperBound <= 6 })
        #expect(!left.isEmpty && !right.isEmpty)
    }

    @Test func hugeDifferenceDegradesInsteadOfHanging() {
        let a = (0..<20_000).map { "a\($0)" }.joined(separator: "\n")
        let b = (0..<20_000).map { "b\($0)" }.joined(separator: "\n")
        let result = DiffEngine.compare(a, b, ignoreWhitespace: false)
        #expect(result.truncated)
        #expect(result.changed == 20_000)
    }
}
