import Foundation
import Testing
@testable import MagicBoxKit

@MainActor @Suite struct HashToolTests {
    private func make(_ defaults: UserDefaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!) -> HashTool {
        HashTool(defaults: defaults)
    }
    private func value(_ tool: HashTool, _ label: String) -> String? { tool.rows.first { $0.label == label }?.value }

    @Test func knownVectors() {
        let tool = make()
        tool.input = "hello"
        #expect(value(tool, "MD5") == "5d41402abc4b2a76b9719d911017c592")
        #expect(value(tool, "SHA-1") == "aaf4c61ddcc5e8a2dabede0f3b482cd9aea9434d")
        #expect(value(tool, "SHA-256") == "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")
        #expect(value(tool, "SHA-512")?.count == 128)
        tool.uppercase = true
        #expect(value(tool, "MD5") == "5D41402ABC4B2A76B9719D911017C592")
    }

    @Test func hmacWhenKeyGiven() {
        let tool = make()
        tool.input = "The quick brown fox jumps over the lazy dog"
        tool.key = "key"
        #expect(value(tool, "HMAC-MD5") == "80070713463e7749b90c2dc24911e275")
        #expect(value(tool, "HMAC-SHA-256") == "f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8")
    }

    @Test func comparesHexOrBase64() {
        let tool = make()
        tool.input = "hello"
        tool.expected = "  5D41402ABC4B2A76B9719D911017C592\n"
        #expect(tool.match == "MD5")
        tool.expected = "XUFAKrxLKna5cZ2REBfFkg=="
        #expect(tool.match == "MD5")
        tool.expected = "deadbeef"
        #expect(tool.match == nil)
        #expect(tool.status?.isError == true)
    }

    @Test func whitespaceIsSignificantUnlessIgnored() {
        let tool = make()
        tool.input = "hello\n"
        #expect(value(tool, "MD5") != "5d41402abc4b2a76b9719d911017c592")
        #expect(tool.status?.text.contains("首尾空白") == true)
        tool.trim = true
        #expect(value(tool, "MD5") == "5d41402abc4b2a76b9719d911017c592")
    }

    @Test func keyIsNeverPersisted() {
        let defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        let tool = make(defaults)
        tool.accept("abc")
        tool.key = "secret-key"
        #expect(make(defaults).input == "abc")
        #expect(make(defaults).key.isEmpty)
        #expect(!defaults.dictionaryRepresentation().values.contains { "\($0)".contains("secret-key") })
        #expect(tool.actions.map(\.id) == ["case", "trim", "clear", "copy"])
    }
}
