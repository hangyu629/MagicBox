import Foundation

enum Codec: String, CaseIterable, Sendable {
    case url = "URL", base64 = "Base64", unicode = "Unicode", html = "HTML 实体"

    private static let urlSafe = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")
    private static let named: [String: String] = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
                                                  "nbsp": "\u{a0}"]

    func encode(_ text: String) -> String? {
        switch self {
        case .url: text.addingPercentEncoding(withAllowedCharacters: Self.urlSafe)
        case .base64: Data(text.utf8).base64EncodedString()
        case .unicode: text.utf16.map { $0 < 0x80 ? String(UnicodeScalar(UInt8($0))) : String(format: "\\u%04x", $0) }.joined()
        case .html:
            text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
                .replacingOccurrences(of: "'", with: "&#39;")
        }
    }

    /// 解不了返回 nil。
    func decode(_ text: String) -> String? {
        switch self {
        case .url: text.removingPercentEncoding
        case .base64: Self.base64(text)
        case .unicode: Self.unescapeUnicode(text)
        case .html: Self.unescapeHTML(text)
        }
    }

    private static func base64(_ text: String) -> String? {
        var clean = text.filter { !$0.isWhitespace }
            .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while clean.count % 4 != 0 { clean += "=" }
        guard let data = Data(base64Encoded: clean) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func unescapeUnicode(_ text: String) -> String {
        let units = Array(text.utf16)
        var out: [UInt16] = []
        var i = 0
        while i < units.count {
            if units[i] == 0x5C, i + 5 < units.count, units[i + 1] == 0x75,
               let value = UInt16(String(decoding: units[(i + 2)...(i + 5)], as: UTF16.self), radix: 16) {
                out.append(value)
                i += 6
            } else {
                out.append(units[i])
                i += 1
            }
        }
        return String(decoding: out, as: UTF16.self)
    }

    private static func unescapeHTML(_ text: String) -> String {
        var out = ""
        var rest = text[...]
        while let amp = rest.firstIndex(of: "&") {
            out += rest[..<amp]
            rest = rest[amp...]
            guard let end = rest.prefix(12).firstIndex(of: ";") else {
                out.append(rest.removeFirst())
                continue
            }
            let name = String(rest[rest.index(after: amp)..<end])
            var value = named[name]
            if name.hasPrefix("#") {
                let hex = name.hasPrefix("#x") || name.hasPrefix("#X")
                value = UInt32(name.dropFirst(hex ? 2 : 1), radix: hex ? 16 : 10)
                    .flatMap(UnicodeScalar.init).map(String.init)
            }
            if let value {
                out += value
                rest = rest[rest.index(after: end)...]
            } else {
                out.append(rest.removeFirst())
            }
        }
        return out + rest
    }

    /// 看起来确实是这种编码才返回结果，宁可漏掉。
    private func confidentDecode(_ text: String) -> String? {
        let looksRight = switch self {
        case .unicode: text.range(of: #"\\u[0-9a-fA-F]{4}"#, options: .regularExpression) != nil
        case .html: text.range(of: #"&(#\d+|#x[0-9a-fA-F]+|amp|lt|gt|quot|apos|nbsp);"#, options: .regularExpression) != nil
        case .url: text.range(of: #"%[0-9a-fA-F]{2}"#, options: .regularExpression) != nil
        case .base64:
            text.count >= 8 && text.count % 4 != 1
                && text.range(of: #"^[A-Za-z0-9+/_-]+={0,2}$"#, options: .regularExpression) != nil
        }
        guard looksRight, let output = decode(text), output != text else { return nil }
        let readable = output.unicodeScalars.allSatisfy {
            $0 == "\n" || $0 == "\r" || $0 == "\t" || $0.properties.generalCategory != .control
        }
        return readable ? output : nil
    }

    /// 逐层解码，最多 5 层。
    static func autoDecode(_ text: String) -> (output: String, chain: [Codec]) {
        var current = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var chain: [Codec] = []
        while chain.count < 5 {
            guard let (codec, next) = [Codec.unicode, .html, .url, .base64].lazy
                .compactMap({ codec in codec.confidentDecode(current).map { (codec, $0) } }).first else { break }
            chain.append(codec)
            current = next
        }
        return (chain.isEmpty ? text : current, chain)
    }
}
