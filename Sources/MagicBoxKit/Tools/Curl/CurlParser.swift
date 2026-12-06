import Foundation

/// 解析 cURL 命令。认不得的选项一律报错，不会悄悄丢掉。
enum CurlParser {
    /// 不影响请求内容、原样保留的选项：(写法, 是否带参数)。
    private static let passthrough: [String: Bool] = [
        "-s": false, "-S": false, "-v": false, "-i": false, "-f": false, "-g": false,
        "--silent": false, "--show-error": false, "--verbose": false, "--include": false, "--fail": false,
        "--globoff": false, "--http1.1": false, "--http2": false,
        "-m": true, "--max-time": true, "--connect-timeout": true, "--retry": true,
    ]
    private static let shortWithValue: Set<Character> = ["X", "H", "d", "u", "b", "A", "e", "m"]
    private static let shortFlags: Set<Character> = ["s", "S", "v", "i", "f", "g", "k", "L", "G", "I"]
    private static let longAliases: [String: String] = [
        "--request": "-X", "--header": "-H", "--data": "-d", "--data-ascii": "-d", "--data-raw": "-d", "--data-binary": "-d",
        "--user": "-u", "--cookie": "-b", "--user-agent": "-A", "--referer": "-e", "--insecure": "-k",
        "--location": "-L", "--get": "-G", "--head": "-I",
    ]

    static func parse(_ text: String) throws -> CurlRequest {
        var words = try ShellWords.split(text)
        if words.first == "$" { words.removeFirst() }
        guard let first = words.first, first == "curl" || first.hasSuffix("/curl") else {
            throw CurlError(message: "命令需要以 curl 开头")
        }
        var request = CurlRequest()
        var explicitMethod: String?, address: String?, data: [String] = [], getMode = false
        var index = 1

        func value(_ name: String, inline: String?) throws -> String {
            if let inline { return inline }
            guard index < words.count else { throw CurlError(message: "选项 \(name) 缺少参数") }
            defer { index += 1 }
            return words[index]
        }

        func apply(_ option: String, _ argument: String?) throws {
            switch option {
            case "-X": explicitMethod = argument
            case "-H":
                guard let argument, let colon = argument.firstIndex(of: ":") else {
                    throw CurlError(message: "请求头需要写成 名称: 值（\(argument ?? "")）")
                }
                request.headers.append(CurlHeader(name: String(argument[..<colon]),
                                                  value: String(argument[argument.index(after: colon)...]).trimmingPrefix(while: \.isWhitespace)))
            case "-d":
                guard let argument else { return }
                if argument.hasPrefix("@") { throw CurlError(message: "不支持从文件读取请求体（\(argument)）") }
                data.append(argument)
            case "-u": request.user = argument ?? ""
            case "-b":
                guard let argument, argument.contains("=") else { throw CurlError(message: "-b 只支持直接写 Cookie 内容") }
                request.cookie = argument
            case "-A": request.userAgent = argument ?? ""
            case "-e": request.referer = argument ?? ""
            case "-k": request.insecure = true
            case "-L": request.location = true
            case "-G": getMode = true
            case "-I": explicitMethod = "HEAD"
            default: break
            }
        }

        while index < words.count {
            let word = words[index]
            index += 1
            if word == "--compressed" { request.compressed = true; continue }
            if word == "--url" { address = try value(word, inline: nil); continue }
            if word == "--json" || word.hasPrefix("--json=") {
                let body = try value("--json", inline: word.hasPrefix("--json=") ? String(word.dropFirst(7)) : nil)
                if body.hasPrefix("@") { throw CurlError(message: "不支持从文件读取请求体（\(body)）") }
                data.append(body)
                for (name, content) in [("Content-Type", "application/json"), ("Accept", "application/json")]
                where !request.headers.contains(where: { $0.name.lowercased() == name.lowercased() }) {
                    request.headers.append(CurlHeader(name: name, value: content))
                }
                continue
            }
            if word.hasPrefix("--") {
                let parts = word.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let name = String(parts[0]), inline = parts.count > 1 ? String(parts[1]) : nil
                if let takesValue = passthrough[name] {
                    request.extras.append(name)
                    if takesValue { request.extras.append(try value(name, inline: inline)) }
                } else if let short = longAliases[name] {
                    try apply(short, shortWithValue.contains(Character(String(short.dropFirst()))) ? try value(name, inline: inline) : nil)
                } else {
                    throw CurlError(message: "不支持选项 \(name)")
                }
            } else if word.hasPrefix("-"), word.count > 1 {
                let letters = Array(word.dropFirst())
                var k = 0
                while k < letters.count {
                    let letter = letters[k]
                    k += 1
                    if shortWithValue.contains(letter) {
                        let attached = String(letters[k...])
                        let argument = try value("-\(letter)", inline: attached.isEmpty ? nil : attached)
                        if let takesValue = passthrough["-\(letter)"], takesValue {
                            request.extras += ["-\(letter)", argument]
                        } else {
                            try apply("-\(letter)", argument)
                        }
                        break
                    } else if shortFlags.contains(letter) {
                        if passthrough["-\(letter)"] != nil { request.extras.append("-\(letter)") } else { try apply("-\(letter)", nil) }
                    } else {
                        throw CurlError(message: "不支持选项 -\(letter)")
                    }
                }
            } else {
                guard address == nil else { throw CurlError(message: "只支持一个地址") }
                address = word
            }
        }
        guard let address, !address.isEmpty else { throw CurlError(message: "没有找到请求地址") }

        var rest = Substring(address)
        if let hash = rest.firstIndex(of: "#") {
            request.fragment = String(rest[rest.index(after: hash)...])
            rest = rest[..<hash]
        }
        var segments: [Substring] = []
        if let mark = rest.firstIndex(of: "?") {
            segments = rest[rest.index(after: mark)...].split(separator: "&", omittingEmptySubsequences: true)
            rest = rest[..<mark]
        }
        request.url = String(rest)
        if getMode { segments += data.flatMap { $0.split(separator: "&", omittingEmptySubsequences: true) } }
        else { request.body = data.joined(separator: "&") }
        request.params = segments.map { segment in
            let sides = segment.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            func decode(_ s: Substring) -> String { s.removingPercentEncoding ?? String(s) }
            return CurlParam(name: decode(sides[0]), value: sides.count > 1 ? decode(sides[1]) : "", raw: String(segment))
        }
        request.method = explicitMethod ?? request.impliedMethod
        return request
    }
}

private extension String {
    func trimmingPrefix(while predicate: (Character) -> Bool) -> String { String(drop(while: predicate)) }
}
