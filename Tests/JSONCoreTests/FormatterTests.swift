import Testing
import JSONCore

private let sample = #"{"a":[1,{}],"b":[]}"#
private let pretty = "{\n  \"a\": [\n    1,\n    {}\n  ],\n  \"b\": []\n}"

@Suite struct FormatterTests {
    @Test func formats() throws {
        #expect(JSONFormatter.format(try JSONParser.parse(sample), indent: 2) == pretty)
    }
    @Test func indent4() throws {
        #expect(JSONFormatter.format(try JSONParser.parse("[1]"), indent: 4) == "[\n    1\n]")
    }
    @Test func minifyRemovesAllInsignificantWhitespace() throws {
        #expect(JSONFormatter.minify(try JSONParser.parse(" { \"a b\" : [ 1 , true , null ] }\n")) == #"{"a b":[1,true,null]}"#)
    }
    @Test func roundTripKeepsLexemes() throws {
        let compact = #"{"n":12345678901234567890,"f":1.50e+3,"s":"中\/","n":1}"#
        let formatted = JSONFormatter.format(try JSONParser.parse(compact), indent: 2)
        #expect(JSONFormatter.minify(try JSONParser.parse(formatted)) == compact)
    }
}
