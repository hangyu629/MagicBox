import Foundation
import Testing
@testable import MagicBoxKit

private func defaults() -> UserDefaults { UserDefaults(suiteName: "test.\(UUID().uuidString)")! }

@Suite struct CodecTests {
    @Test(arguments: [(Codec.url, "a b&中", "a%20b%26%E4%B8%AD"), (.base64, "你好", "5L2g5aW9"),
                      (.unicode, "a中😀", "a\\u4e2d\\ud83d\\ude00"), (.html, "<a href='x'>&", "&lt;a href=&#39;x&#39;&gt;&amp;")])
    func roundTrips(codec: Codec, plain: String, encoded: String) {
        #expect(codec.encode(plain) == encoded)
        #expect(codec.decode(encoded) == plain)
    }

    @Test func lenientManualDecodingAndFailures() {
        #expect(Codec.base64.decode("5L2g\n5aW9") == "你好")
        #expect(Codec.base64.decode("PDw_Pz4-") == "<<??>>")
        #expect(Codec.base64.decode("not base64!!") == nil)
        #expect(Codec.url.decode("%zz") == nil)
        #expect(Codec.html.decode("&#x4e2d;&#25991;&nbsp;&unknown;") == "中文\u{a0}&unknown;")
    }

    @Test func autoDecodesLayers() {
        let wrapped = Codec.url.encode(Codec.base64.encode("{\"a\":\"中\"}")!)!
        let result = Codec.autoDecode(wrapped)
        #expect(result.output == "{\"a\":\"中\"}")
        #expect(result.chain == [.url, .base64] || result.chain == [.base64])
        #expect(Codec.autoDecode("https%3A%2F%2Fa.com%2F%3Fx%3D1").output == "https://a.com/?x=1")
    }

    @Test(arguments: ["password", "hello world", "12345678", "SELECT * FROM t", "100% sure"])
    func autoLeavesPlainTextAlone(text: String) {
        #expect(Codec.autoDecode(text).chain.isEmpty)
        #expect(Codec.autoDecode(text).output == text)
    }
}

@Suite struct URLPartsTests {
    @Test func splitsAdLinks() throws {
        let parts = try #require(URLParts.parse(
            " https://ads.example.com:8443/v1/track?id=42&cb={CACHEBUSTER}&q=a+b%20c&flag&id=43&u=https%3A%2F%2Fx.io%2Fp%3Fa%3D1#top "))
        #expect(parts.scheme == "https" && parts.host == "ads.example.com" && parts.port == "8443")
        #expect(parts.path == "/v1/track" && parts.fragment == "top")
        #expect(parts.parameters.map(\.name) == ["id", "cb", "q", "flag", "id", "u"])
        #expect(parts.parameters.map(\.value) == ["42", "{CACHEBUSTER}", "a+b c", "", "43", "https://x.io/p?a=1"])
        #expect(parts.parameters.last?.isLink == true)
    }

    @Test func acceptsBareQueryAndRejectsPlainText() {
        #expect(URLParts.parse("a=1&b=2")?.parameters.count == 2)
        #expect(URLParts.parse("/path?x=1")?.path == "/path")
        #expect(URLParts.parse("hello world") == nil)
        #expect(URLParts.parse("") == nil)
    }
}

@MainActor @Suite struct CodecURLToolTests {
    @Test func codecTool() {
        let store = defaults()
        let tool = CodecTool(defaults: store)
        tool.accept("5L2g5aW9")
        #expect(tool.output == "你好")
        #expect(tool.status?.text == "已解码：Base64")
        tool.encoding = true
        tool.codec = .url
        tool.input = "a b"
        #expect(tool.output == "a%20b")
        tool.useOutput()
        #expect(tool.input == "a%20b")
        #expect(CodecTool(defaults: store).input == "a%20b")
    }

    @Test func urlToolDrillsInAndBack() {
        let tool = URLTool(defaults: defaults())
        tool.accept("https://a.com/?u=https%3A%2F%2Fb.com%2F%3Fk%3Dv&n=1&n=2")
        #expect(tool.parametersJSON == "{\n  \"u\": \"https://b.com/?k=v\",\n  \"n\": [\n    \"1\",\n    \"2\"\n  ]\n}")
        tool.open("https://b.com/?k=v")
        #expect(tool.parts?.host == "b.com")
        tool.back()
        #expect(tool.parts?.host == "a.com")
        #expect(tool.status?.text == "3 个参数")
    }
}
