import Testing
@testable import JSONCore

@Suite struct RepairTests {
    private let broken = #"{"id":"a","ext":{"diagnostic":"{\n\t"watch" : [\n\t\t{ "msgs" : ["x}y"], "slots" : [] }\n\t]\n}"},"z":1}"#

    @Test func escapesQuotesInNestedJSON() throws {
        let fixed = try #require(JSONRepair.escapeNestedQuotes(broken))
        #expect(fixed.contains(#"{\n\t\"watch\" : ["#))
        #expect(fixed.hasSuffix(#"\n}"},"z":1}"#))
        _ = try JSONParser.parse(fixed)
    }

    @Test func nothingToOfferForValidOrUnfixableText() {
        #expect(JSONRepair.escapeNestedQuotes(#"{"a":"{\"b\":1}"}"#) == nil)
        #expect(JSONRepair.escapeNestedQuotes("{oops") == nil)
        #expect(JSONRepair.escapeNestedQuotes(#"{"a":"{","b":"}",}"#) == nil)
        #expect(JSONRepair.escapeNestedQuotes(#"{"a":"{"b": oops}"}"#) == nil)
    }

    @Test func leavesLegitimateBraceStringsAlone() throws {
        let fixed = try #require(JSONRepair.escapeNestedQuotes(#"{"a":"{","b":"[1]","c":"{"d":"😀"}"}"#))
        #expect(fixed == #"{"a":"{","b":"[1]","c":"{\"d\":\"😀\"}"}"#)
    }
}
