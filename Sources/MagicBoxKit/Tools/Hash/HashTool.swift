import AppKit
import CryptoKit
import SwiftUI

struct HashRow: Identifiable, Equatable {
    let label, value: String
    let bytes: Data
    var id: String { label }
}

@MainActor @Observable final class HashTool: Tool {
    let id = "hash"
    let name = "摘要"
    let symbol = "number"
    let keywords = ["md5", "sha", "sha1", "sha256", "hmac", "hash", "哈希", "签名"]

    var input: String { didSet { defaults.set(input, forKey: "hash.input") } }
    /// HMAC 密钥只留在内存里。
    var key = ""
    var expected = ""
    var uppercase: Bool { didSet { defaults.set(uppercase, forKey: "hash.uppercase") } }
    var trim: Bool { didSet { defaults.set(trim, forKey: "hash.trim") } }
    private(set) var copied: String?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        input = defaults.string(forKey: "hash.input") ?? ""
        uppercase = defaults.bool(forKey: "hash.uppercase")
        trim = defaults.bool(forKey: "hash.trim")
    }

    var rows: [HashRow] {
        guard !input.isEmpty else { return [] }
        let data = Data((trim ? input.trimmingCharacters(in: .whitespacesAndNewlines) : input).utf8)
        func digest<H: HashFunction>(_ name: String, _ type: H.Type) -> HashRow {
            let bytes = key.isEmpty
                ? Data(H.hash(data: data))
                : Data(HMAC<H>.authenticationCode(for: data, using: SymmetricKey(data: Data(key.utf8))))
            let hex = bytes.map { String(format: "%02x", $0) }.joined()
            return HashRow(label: (key.isEmpty ? "" : "HMAC-") + name,
                           value: uppercase ? hex.uppercased() : hex, bytes: bytes)
        }
        return [digest("MD5", Insecure.MD5.self), digest("SHA-1", Insecure.SHA1.self),
                digest("SHA-256", SHA256.self), digest("SHA-512", SHA512.self)]
    }

    /// 与比对框一致的算法名。
    var match: String? {
        let wanted = expected.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wanted.isEmpty else { return nil }
        return rows.first {
            $0.value.caseInsensitiveCompare(wanted) == .orderedSame || $0.bytes.base64EncodedString() == wanted
        }?.label
    }

    func detect(_ text: String) -> Double { 0 }
    func accept(_ text: String) { input = text }
    func makeView() -> AnyView { AnyView(HashView(tool: self)) }

    func copy(_ value: String, id: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        copied = id
        Task {
            try? await Task.sleep(for: .milliseconds(1200))
            if copied == id { copied = nil }
        }
    }

    /// ⌘↩ 复制匹配的那项；没有比对时复制 MD5。
    private var primary: HashRow? {
        let all = rows
        return all.first { $0.label == match } ?? all.first
    }

    var actions: [ToolAction] {
        [
            ToolAction(id: "case", title: uppercase ? "大写 ✓" : "大写") { [weak self] in self?.uppercase.toggle() },
            ToolAction(id: "trim", title: trim ? "忽略首尾空白 ✓" : "忽略首尾空白") { [weak self] in
                self?.trim.toggle()
            },
            ToolAction(id: "clear", title: "清空", isEnabled: !input.isEmpty || !key.isEmpty || !expected.isEmpty) {
                [weak self] in
                self?.input = ""
                self?.key = ""
                self?.expected = ""
            },
            ToolAction(id: "copy", title: copied == "primary" ? "已复制 ✓" : "复制 \(primary?.label ?? "") ⌘↩",
                       shortcut: KeyboardShortcut(.return, modifiers: .command),
                       isEnabled: !input.isEmpty) { [weak self] in
                if let row = self?.primary { self?.copy(row.value, id: "primary") }
            },
        ]
    }

    var status: ToolStatus? {
        guard !input.isEmpty else { return nil }
        if !expected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return match.map { ToolStatus(isError: false, text: "与 \($0) 一致") }
                ?? ToolStatus(isError: true, text: "与任何一项都不一致")
        }
        var text = "\(input.utf8.count) 字节"
        if input != input.trimmingCharacters(in: .whitespacesAndNewlines) {
            text += trim ? " · 已忽略首尾空白" : " · 注意：内容含首尾空白或换行"
        }
        return ToolStatus(isError: false, text: text)
    }
}
