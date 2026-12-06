import Foundation

struct CurlHeader: Identifiable, Equatable {
    var id = UUID()
    var name: String
    var value: String

    init(name: String = "", value: String = "") {
        self.name = name
        self.value = value
    }

    static func == (a: CurlHeader, b: CurlHeader) -> Bool { a.name == b.name && a.value == b.value }
}

/// 地址里的一个查询参数。没改过就按原始写法输出，`+` 和 `%20` 不会被悄悄互换。
struct CurlParam: Identifiable, Equatable {
    var id = UUID()
    var name: String { didSet { raw = nil } }
    var value: String { didSet { raw = nil } }
    var raw: String?

    init(name: String = "", value: String = "", raw: String? = nil) {
        self.name = name
        self.value = value
        self.raw = raw
    }

    static func == (a: CurlParam, b: CurlParam) -> Bool { a.name == b.name && a.value == b.value && a.raw == b.raw }
}

struct CurlRequest: Equatable {
    var method = "GET"
    var url = ""
    var fragment = ""
    var params: [CurlParam] = []
    var headers: [CurlHeader] = []
    var body = ""
    var user = "", cookie = "", userAgent = "", referer = ""
    var insecure = false, location = false, compressed = false
    /// 不影响请求内容、原样保留的选项，如 -s、--max-time 5。
    var extras: [String] = []

    /// 没写 -X 时 cURL 的默认方法。
    var impliedMethod: String { body.isEmpty ? "GET" : "POST" }

    private static let unreserved = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~")

    private static func encode(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? text
    }

    private static func quote(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func bare(_ text: String) -> String {
        !text.isEmpty && text.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-_./:=@%+,".contains($0)) })
            ? text : quote(text)
    }

    var fullURL: String {
        let query = params.compactMap { param -> String? in
            if let raw = param.raw { return raw }
            guard !param.name.isEmpty || !param.value.isEmpty else { return nil }
            return Self.encode(param.name) + "=" + Self.encode(param.value)
        }.joined(separator: "&")
        return url + (query.isEmpty ? "" : "?" + query) + (fragment.isEmpty ? "" : "#" + fragment)
    }

    /// 没有地址时返回空串。
    func build() -> String {
        guard !url.isEmpty else { return "" }
        var head = ["curl"] + extras.map(Self.bare)
        if insecure { head.append("-k") }
        if location { head.append("-L") }
        if compressed { head.append("--compressed") }
        if method == "HEAD", body.isEmpty { head.append("-I") }
        else if method != impliedMethod { head.append("-X " + Self.bare(method)) }
        head.append(Self.quote(fullURL))
        var lines = [head.joined(separator: " ")]
        for header in headers where !header.name.isEmpty {
            lines.append("-H " + Self.quote("\(header.name): \(header.value)"))
        }
        if !user.isEmpty { lines.append("-u " + Self.quote(user)) }
        if !cookie.isEmpty { lines.append("-b " + Self.quote(cookie)) }
        if !userAgent.isEmpty { lines.append("-A " + Self.quote(userAgent)) }
        if !referer.isEmpty { lines.append("-e " + Self.quote(referer)) }
        if !body.isEmpty { lines.append("-d " + Self.quote(body)) }
        return lines.joined(separator: " \\\n  ")
    }

    private static let sensitive = ["token", "key", "secret", "pass", "pwd", "sign", "auth", "cookie", "session"]
    private static let hidden = "<已隐藏>"

    /// 令牌、密码、Cookie 之类换成占位符，方便贴给别人。请求体不处理。
    func redacted() -> CurlRequest {
        func isSensitive(_ name: String) -> Bool { Self.sensitive.contains { name.lowercased().contains($0) } }
        var copy = self
        copy.params = params.map { isSensitive($0.name) ? CurlParam(name: $0.name, value: Self.hidden) : $0 }
        copy.headers = headers.map { isSensitive($0.name) ? CurlHeader(name: $0.name, value: Self.hidden) : $0 }
        if let colon = user.firstIndex(of: ":") { copy.user = user[...colon] + Self.hidden }
        else if !user.isEmpty { copy.user = Self.hidden }
        if !cookie.isEmpty { copy.cookie = Self.hidden }
        return copy
    }
}
