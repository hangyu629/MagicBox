import Foundation
import Testing
@testable import MagicBoxKit

private let shanghai = TimeZone(identifier: "Asia/Shanghai")!
private let utc = TimeZone(identifier: "UTC")!

@Suite struct TimeParserTests {
    private func parse(_ s: String, zone: TimeZone = shanghai) -> ParsedTime? { TimeParser.parse(s, zone: zone) }

    @Test(arguments: [("1796325420", "秒时间戳"), ("1796325420123", "毫秒时间戳"),
                      ("1796325420123456", "微秒时间戳"), ("1796325420123456789", "纳秒时间戳")])
    func detectsUnitByLength(input: String, kind: String) throws {
        let result = try #require(parse(input))
        #expect(result.kind == kind)
        #expect(Int(result.date.timeIntervalSince1970) == 1_796_325_420)
    }

    @Test func acceptsWrappingNoiseAndDecimals() throws {
        #expect(parse(" \"1796325420\", ")?.date.timeIntervalSince1970 == 1_796_325_420)
        #expect(parse("1796325420.5")?.date.timeIntervalSince1970 == 1_796_325_420.5)
        #expect(parse("0")?.date.timeIntervalSince1970 == 0)
    }

    @Test func parsesDatesWithAndWithoutZone() throws {
        #expect(parse("2026-12-03T19:17:00Z")?.date.timeIntervalSince1970 == 1_796_325_420)
        #expect(parse("2026-12-04 03:17:00")?.date.timeIntervalSince1970 == 1_796_325_420)
        #expect(parse("2026/12/3 19:17", zone: utc)?.date.timeIntervalSince1970 == 1_796_325_420)
        #expect(parse("2026-12-04T03:17:00+0800", zone: utc)?.date.timeIntervalSince1970 == 1_796_325_420)
        #expect(parse("1970-01-01", zone: utc)?.date.timeIntervalSince1970 == 0)
    }

    @Test(arguments: ["", "abc", "2026-02-30", "2026-13-01", "2026-12-03 25:00", "12345678901234567890123"])
    func rejectsInvalid(input: String) { #expect(parse(input) == nil) }

    @Test func rows() throws {
        let now = Date(timeIntervalSince1970: 1_796_325_420 + 3 * 86_400)
        let rows = TimeParser.rows(try #require(parse("1796325420123")), now: now, local: shanghai)
        let values = Dictionary(uniqueKeysWithValues: rows.map { ($0.label, $0.value) })
        #expect(values["本地时间"] == "2026-12-04 03:17:00.123 +08:00")
        #expect(values["UTC"] == "2026-12-03 19:17:00.123")
        #expect(values["ISO 8601"] == "2026-12-03T19:17:00.123Z")
        #expect(values["秒"] == "1796325420")
        #expect(values["毫秒"] == "1796325420123")
        #expect(values["星期"] == "星期五")
        #expect(values["相对现在"] == "2 天前")
    }
}

@MainActor @Suite struct TimestampToolTests {
    private func make() -> TimestampTool {
        TimestampTool(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!)
    }

    @Test func statusActionsAndPersistence() {
        let defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        let tool = TimestampTool(defaults: defaults)
        #expect(tool.status == nil)
        tool.accept("1796325420\n")
        #expect(tool.input == "1796325420")
        #expect(tool.status?.text == "识别为秒时间戳")
        #expect(tool.primary?.label == "本地时间")
        tool.input = "2026-12-03T19:17:00Z"
        #expect(tool.primary?.value == "1796325420")
        tool.input = "nope"
        #expect(tool.status?.isError == true)
        #expect(tool.actions.map(\.id) == ["now", "utc", "clear", "copy"])
        #expect(TimestampTool(defaults: defaults).input == "nope")
    }

    @Test func utcSwitchChangesInterpretation() {
        let tool = make()
        tool.input = "1970-01-01 00:00:00"
        tool.assumeUTC = true
        #expect(tool.result?.date.timeIntervalSince1970 == 0)
    }
}
