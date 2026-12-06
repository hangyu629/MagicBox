import Foundation

struct ParsedTime: Equatable {
    let date: Date
    /// “毫秒时间戳”“日期”等。
    let kind: String
    var isTimestamp: Bool { kind != "日期" }
}

struct TimeRow: Identifiable, Equatable {
    let label, value: String
    var id: String { label }
}

enum TimeParser {
    private static let dateText = try! NSRegularExpression(pattern:
        #"^(\d{4})[-/](\d{1,2})[-/](\d{1,2})(?:[ T](\d{1,2}):(\d{2})(?::(\d{2})(\.\d+)?)?)?\s*(Z|[+-]\d{2}:?\d{2})?$"#)

    /// `zone` 用于解读不带时区的日期。
    static func parse(_ input: String, zone: TimeZone) -> ParsedTime? {
        // 从日志里复制时常带引号和逗号
        let text = input.trimmingCharacters(in: CharacterSet(charactersIn: "\"',;").union(.whitespacesAndNewlines))
        return timestamp(text) ?? date(text, zone: zone)
    }

    private static func timestamp(_ text: String) -> ParsedTime? {
        let parts = text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let whole = parts[0].hasPrefix("-") ? parts[0].dropFirst() : parts[0][...]
        guard !whole.isEmpty, whole.allSatisfy(\.isASCIIDigit),
              parts.count == 1 || (!parts[1].isEmpty && parts[1].allSatisfy(\.isASCIIDigit)),
              let value = Double(text) else { return nil }
        let (scale, name): (Double, String) = switch whole.count {
        case ...11: (1, "秒")
        case 12...14: (1e3, "毫秒")
        case 15...17: (1e6, "微秒")
        case 18...20: (1e9, "纳秒")
        default: (0, "")
        }
        guard scale > 0 else { return nil }
        return inRange(value / scale).map { ParsedTime(date: $0, kind: name + "时间戳") }
    }

    private static func date(_ text: String, zone: TimeZone) -> ParsedTime? {
        let ns = text as NSString
        guard let match = dateText.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        func group(_ n: Int) -> String? {
            match.range(at: n).location == NSNotFound ? nil : ns.substring(with: match.range(at: n))
        }
        func number(_ n: Int) -> Int { group(n).flatMap { Int($0) } ?? 0 }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        if let suffix = group(8) {
            if suffix == "Z" {
                calendar.timeZone = .gmt
            } else {
                let digits = suffix.dropFirst().filter(\.isASCIIDigit)
                let seconds = (Int(digits.prefix(2)) ?? 0) * 3600 + (Int(digits.suffix(2)) ?? 0) * 60
                guard let offset = TimeZone(secondsFromGMT: suffix.hasPrefix("-") ? -seconds : seconds) else { return nil }
                calendar.timeZone = offset
            }
        }
        let wanted = DateComponents(year: number(1), month: number(2), day: number(3),
                                    hour: number(4), minute: number(5), second: number(6))
        // Calendar 会把 2 月 30 日顺延，所以要反查一遍
        guard let date = calendar.date(from: wanted) else { return nil }
        let got = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        guard got.year == wanted.year, got.month == wanted.month, got.day == wanted.day,
              number(4) < 24, number(5) < 60, number(6) < 60 else { return nil }
        let fraction = group(7).flatMap { Double("0" + $0) } ?? 0
        return inRange(date.timeIntervalSince1970 + fraction).map { ParsedTime(date: $0, kind: "日期") }
    }

    /// 只接受公元 1 到 9999 年。
    private static func inRange(_ seconds: Double) -> Date? {
        (-62_135_596_800...253_402_300_799).contains(seconds) ? Date(timeIntervalSince1970: seconds) : nil
    }

    static func rows(_ time: ParsedTime, now: Date, local: TimeZone) -> [TimeRow] {
        let milliseconds = Int64((time.date.timeIntervalSince1970 * 1000).rounded())
        let date = Date(timeIntervalSince1970: Double(milliseconds) / 1000)
        let fraction = milliseconds % 1000 == 0 ? "" : ".SSS"
        func format(_ pattern: String, _ zone: TimeZone, locale: String = "en_US_POSIX") -> String {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: locale)
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.timeZone = zone
            formatter.dateFormat = pattern
            return formatter.string(from: date)
        }
        return [
            TimeRow(label: "本地时间", value: format("yyyy-MM-dd HH:mm:ss\(fraction) xxx", local)),
            TimeRow(label: "UTC", value: format("yyyy-MM-dd HH:mm:ss\(fraction)", .gmt)),
            TimeRow(label: "ISO 8601", value: format("yyyy-MM-dd'T'HH:mm:ss\(fraction)'Z'", .gmt)),
            TimeRow(label: "秒", value: String(Int64((Double(milliseconds) / 1000).rounded(.down)))),
            TimeRow(label: "毫秒", value: String(milliseconds)),
            TimeRow(label: "星期", value: format("EEEE", local, locale: "zh_CN")),
            TimeRow(label: "相对现在", value: relative(date.timeIntervalSince(now))),
        ]
    }

    static func relative(_ delta: TimeInterval) -> String {
        let size = abs(delta)
        if size < 1 { return "现在" }
        let units: [(Double, String)] = [(31_536_000, "年"), (2_592_000, "个月"), (86_400, "天"),
                                         (3_600, "小时"), (60, "分钟"), (1, "秒")]
        let (length, name) = units.first { size >= $0.0 } ?? (1, "秒")
        return "\(Int(size / length)) \(name)\(delta < 0 ? "前" : "后")"
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
