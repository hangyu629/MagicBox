import Foundation

struct URLParameter: Identifiable, Equatable {
    let id: Int
    let name, value: String
    var isLink: Bool { value.hasPrefix("http://") || value.hasPrefix("https://") }
}

/// 宽松拆分：广告链接常带 {}、[] 宏，系统的 URLComponents 会整条拒绝。
struct URLParts: Equatable {
    var scheme = "", host = "", port = "", path = "", fragment = ""
    var parameters: [URLParameter] = []

    static func parse(_ input: String) -> URLParts? {
        var rest = input.trimmingCharacters(in: .whitespacesAndNewlines)[...]
        guard !rest.isEmpty, !rest.contains(where: \.isNewline) else { return nil }
        var out = URLParts()
        if let hash = rest.firstIndex(of: "#") {
            out.fragment = String(rest[rest.index(after: hash)...])
            rest = rest[..<hash]
        }
        var query: Substring?
        if let mark = rest.firstIndex(of: "?") {
            query = rest[rest.index(after: mark)...]
            rest = rest[..<mark]
        }
        if let separator = rest.range(of: "://") {
            out.scheme = String(rest[..<separator.lowerBound])
            rest = rest[separator.upperBound...]
            let slash = rest.firstIndex(of: "/") ?? rest.endIndex
            var authority = rest[..<slash]
            rest = rest[slash...]
            if let at = authority.lastIndex(of: "@") { authority = authority[authority.index(after: at)...] }
            if let colon = authority.lastIndex(of: ":"), authority[authority.index(after: colon)...].allSatisfy(\.isNumber) {
                out.port = String(authority[authority.index(after: colon)...])
                authority = authority[..<colon]
            }
            out.host = String(authority)
            out.path = String(rest)
        } else if rest.hasPrefix("/") {
            out.path = String(rest)
        } else if query == nil, rest.contains("="), !rest.contains(" ") {
            query = rest
        } else if query != nil {
            out.path = String(rest)
        } else {
            return nil
        }
        func decode(_ s: Substring) -> String { s.removingPercentEncoding ?? String(s) }
        out.parameters = (query ?? "").split(separator: "&").enumerated().map { index, pair in
            let sides = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            return URLParameter(id: index, name: decode(sides[0]), value: sides.count > 1 ? decode(sides[1]) : "")
        }
        return out
    }
}
