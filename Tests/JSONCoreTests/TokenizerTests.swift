import Testing
import JSONCore

@Suite struct TokenizerTests {
    @Test func tokensDistinguishKeyFromString() {
        let kinds = JSONTokenizer.tokens(in: #"{"a" : "b", "c": [1, true]}"#).map(\.kind)
        #expect(kinds == [.punctuation, .key, .punctuation, .string, .punctuation, .key, .punctuation,
                          .punctuation, .number, .punctuation, .literal, .punctuation, .punctuation])
    }
    @Test func tokensOnInvalidInput() {
        let tokens = JSONTokenizer.tokens(in: #"{"a": "未闭合"#)
        #expect(tokens.map(\.kind) == [.punctuation, .key, .punctuation, .string])
        #expect(tokens.last?.range == 6..<10)
        #expect(JSONTokenizer.tokens(in: "xyz @ \"\\").last?.kind == .string)
    }
    @Test func tokenRangesWithEmoji() {
        let number = JSONTokenizer.tokens(in: #"["😀",1]"#).first { $0.kind == .number }
        #expect(number?.range == 6..<7)
    }
}
