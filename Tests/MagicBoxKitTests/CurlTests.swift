import Foundation
import Testing
@testable import MagicBoxKit

@Suite struct ShellWordsTests {
    @Test(arguments: [
        ("curl 'a b' \"c d\" e\\ f", ["curl", "a b", "c d", "e f"]),
        ("a \\\n  b\\\nc", ["a", "bc"]),
        (#"x "q\"s\\\$" 'it'\''s' ''"#, ["x", #"q"s\$"#, "it's", ""]),
        (#"$'a\n\tb\x41\u4e2d\'' z"#, ["a\n\tbA中'", "z"]),
        ("a # comment\nb", ["a", "b"]),
    ])
    func splits(text: String, words: [String]) throws {
        #expect(try ShellWords.split(text) == words)
    }

    @Test(arguments: ["a 'x", "a \"x", "a | b", "a > f", "a && b", "a ; b", "echo $TOKEN", "echo \"${X}\"", "echo $(date)"])
    func refuses(text: String) {
        #expect(throws: CurlError.self) { try ShellWords.split(text) }
    }
}

@Suite struct CurlParseTests {
    private let chrome = """
    curl 'https://api.example.com/v1/items?q=a+b&x=%20&flag&page=2' \\
      -H 'accept: application/json' \\
      -H 'authorization: Bearer abc.def.ghi' \\
      -H 'content-type: application/json' \\
      -b 'sid=1; theme=dark' \\
      --data-raw $'{"name":"caf\\u00e9","n":1}' \\
      --compressed
    """

    @Test func parsesBrowserCopy() throws {
        let r = try CurlParser.parse(chrome)
        #expect(r.method == "POST" && r.url == "https://api.example.com/v1/items")
        #expect(r.params.map(\.name) == ["q", "x", "flag", "page"])
        #expect(r.params.map(\.value) == ["a+b", " ", "", "2"])
        #expect(r.headers.map(\.name) == ["accept", "authorization", "content-type"])
        #expect(r.body == #"{"name":"café","n":1}"# && r.cookie == "sid=1; theme=dark" && r.compressed)
    }

    @Test func optionsClustersAndForms() throws {
        let r = try CurlParser.parse("curl -sSLk -XPUT --header='A: 1' -u me:pw -A ua -e http://r -m 5 --url http://h/p -d a=1 -d b=2")
        #expect(r.method == "PUT" && r.url == "http://h/p" && r.body == "a=1&b=2")
        #expect(r.headers == [CurlHeader(name: "A", value: "1")] && r.user == "me:pw")
        #expect(r.userAgent == "ua" && r.referer == "http://r" && r.insecure && r.location)
        #expect(r.extras == ["-s", "-S", "-m", "5"])
        let get = try CurlParser.parse("curl -G http://h/p?x=1 -d a=2 -d b=3")
        #expect(get.method == "GET" && get.body.isEmpty && get.params.map(\.name) == ["x", "a", "b"])
        #expect(try CurlParser.parse("curl -I http://h").method == "HEAD")
        let json = try CurlParser.parse(#"curl --json '{"a":1}' http://h"#)
        #expect(json.headers.map(\.name) == ["Content-Type", "Accept"] && json.body == #"{"a":1}"#)
        #expect(try CurlParser.parse("$ curl http://h").url == "http://h")
    }

    @Test(arguments: ["curl", "wget http://h", "curl -F a=b http://h", "curl -d @file http://h", "curl --nope http://h",
                      "curl -H", "curl http://a http://b", "curl http://h | jq", "curl -T f http://h", "curl -H 'novalue' http://h",
                      "curl http://h -o out"])
    func refusesWhatItCannotRepresent(text: String) {
        #expect(throws: CurlError.self) { try CurlParser.parse(text) }
    }
}

@Suite struct CurlBuildTests {
    @Test(arguments: [
        "curl 'https://a.com/p?q=a+b&x=%20&flag' -H 'A: b' -X DELETE",
        "curl -sS -X PATCH 'http://h/p' -H 'Content-Type: application/json' -d '{\"k\":\"it'\\''s\"}' -k -L --compressed",
        "curl -u me:pw -b 'a=1' -A 'my agent' -e http://r -I http://h",
        "curl http://h/p?a=1#frag",
        "curl --max-time 5 --http1.1 http://h -d $'line1\\nline2'",
    ])
    func rebuildIsStable(text: String) throws {
        let first = try CurlParser.parse(text)
        let rebuilt = first.build()
        #expect(try CurlParser.parse(rebuilt) == first, "\(rebuilt)")
        #expect(try CurlParser.parse(rebuilt).build() == rebuilt)
    }

    @Test func formatsAndOnlyAddsMethodWhenNeeded() throws {
        var r = CurlRequest()
        #expect(r.build().isEmpty)
        r.url = "https://a.com/x"
        #expect(r.build() == "curl 'https://a.com/x'")
        r.headers = [CurlHeader(name: "A", value: "b")]
        r.body = "k=v"
        r.method = "POST"
        #expect(r.build() == "curl 'https://a.com/x' \\\n  -H 'A: b' \\\n  -d 'k=v'")
        r.method = "PUT"
        #expect(r.build().contains("-X PUT"))
        r.method = "GET"
        #expect(r.build().contains("-X GET"))
    }

    @Test func editedParametersAreEncodedUntouchedOnesKeepRawText() throws {
        var r = try CurlParser.parse("curl 'http://h/p?a=1+2&b=%20'")
        r.params[1].value = "x y&z"
        #expect(r.build() == "curl 'http://h/p?a=1+2&b=x%20y%26z'")
        r.params.append(CurlParam(name: "c d", value: "é"))
        #expect(r.build().contains("&c%20d=%C3%A9"))
    }

    @Test func redaction() throws {
        let r = try CurlParser.parse("curl 'http://h/p?token=abc&q=1&Api_Key=zz' -H 'Authorization: Bearer x' -H 'X-Trace: 1' -H 'cookie: a=1' -u me:pw -b 's=1'")
        let safe = r.redacted()
        #expect(safe.params.map(\.value) == ["<已隐藏>", "1", "<已隐藏>"])
        #expect(safe.headers.map(\.value) == ["<已隐藏>", "1", "<已隐藏>"])
        #expect(safe.user == "me:<已隐藏>" && safe.cookie == "<已隐藏>")
        #expect(r.params[0].value == "abc")
    }
}

@MainActor @Suite struct CurlToolTests {
    @Test func staysInSyncBothWays() {
        let tool = CurlTool()
        tool.curl = "curl 'http://h/p?a=1' -H 'A: b'"
        #expect(tool.request.url == "http://h/p" && tool.request.headers.count == 1)
        #expect(tool.curl == "curl 'http://h/p?a=1' -H 'A: b'", "用户输入的写法不被改动")
        tool.request.method = "POST"
        #expect(tool.curl == "curl -X POST 'http://h/p?a=1' \\\n  -H 'A: b'")
        tool.curl = "curl -F x=y http://h"
        #expect(tool.status?.isError == true)
        #expect(tool.request.method == "POST", "解析失败时保留上一次的结果")
    }

    @Test func acceptAndActions() {
        let tool = CurlTool()
        tool.accept("curl http://h -d '{\"a\":1}'")
        #expect(tool.request.body == "{\"a\":1}")
        #expect(tool.detect("curl http://h") > 0.9 && tool.detect("hello") == 0 && tool.detect("$ curl x") > 0.9)
        #expect(tool.actions.map(\.id) == ["format", "redact", "clear", "copy"])
        tool.formatBody()
        #expect(tool.request.body == "{\n  \"a\": 1\n}")
    }
}
