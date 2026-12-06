import Foundation
import JSONCore
import Testing
@testable import MagicBoxKit

private func minified(_ json: String) throws -> String { JSONFormatter.minify(try JSONParser.parse(json)) }
private func fromYAML(_ yaml: String) throws -> String { try minified(Convert.run(.yamlToJSON, yaml)) }

@Suite struct YAMLTests {
    @Test func structuresAnchorsMergeAndDocuments() throws {
        #expect(try fromYAML("name: magic  # c\nlist:\n- 1\n- id: 7\n  tags: [a, \"b, c\"]\nempty:\n")
            == #"{"name":"magic","list":[1,{"id":7,"tags":["a","b, c"]}],"empty":null}"#)
        #expect(try fromYAML("base: &b {x: 1, y: 2}\nc:\n  <<: *b\n  y: 3\nd: *b")
            == #"{"base":{"x":1,"y":2},"c":{"x":1,"y":3},"d":{"x":1,"y":2}}"#)
        #expect(try fromYAML("a: 1\n---\nb: 2") == #"[{"a":1},{"b":2}]"#)
        #expect(try fromYAML("a: |\n  x\n  y\nb: >-\n  one\n  two") == #"{"a":"x\ny\n","b":"one two"}"#)
    }

    @Test func scalarTypes() throws {
        #expect(try fromYAML("[yes, no, True, NULL, 007, +5, .5, 0x1A, .inf, 1.50, \"1\", !!str 2, 12345678901234567890]")
            == #"["yes","no",true,null,"007",5,0.5,26,".inf",1.50,"1","2",12345678901234567890]"#)
    }

    @Test(arguments: ["a: [1, 2", "a: 'x", "a: b: c", "a: 1\na: 2", "a: !Ref x", "a: *nope", "? [1]\n: 2", ""])
    func rejects(yaml: String) {
        #expect(throws: ConvertError.self) { try Convert.run(.yamlToJSON, yaml) }
    }

    @Test func reportsLine() {
        do { _ = try Convert.run(.yamlToJSON, "a: 1\nb: [1,\nc: }") ; Issue.record("应当报错") }
        catch { #expect(((error as? ConvertError)?.line ?? 0) >= 2) }
    }

    @Test func aliasBombIsRefused() {
        var yaml = "a0: &a0 [x,x,x,x,x,x,x,x,x,x]\n"
        for i in 1...8 { yaml += "a\(i): &a\(i) [" + Array(repeating: "*a\(i - 1)", count: 10).joined(separator: ",") + "]\n" }
        #expect(throws: ConvertError.self) { try Convert.run(.yamlToJSON, yaml) }
    }

    @Test(arguments: [
        ##"{"b":1,"a":[1.50,{"x":null,"y":[]},[true,"yes","007",""," pad ","a: b","#c","- d","line1\nline2","中文 😀","{z}","null","1e5","~","=","<<","2026-12-05","0x1F","+1",".5","y","N"]],"o":{}}"##,
        #"[]"#, #""plain""#, #"[[[1]],{"k y":"v\t\u0001"}]"#, #"{"key: colon":1,"- dash":2,"true":3,"123":4,"":5,"<<":6}"#,
    ])
    func jsonSurvivesRoundTrip(json: String) throws {
        let yaml = try Convert.run(.jsonToYAML, json)
        let back = try JSONSerialization.jsonObject(with: Data(Convert.run(.yamlToJSON, yaml).utf8), options: .fragmentsAllowed)
        let original = try JSONSerialization.jsonObject(with: Data(json.utf8), options: .fragmentsAllowed)
        #expect((back as AnyObject).isEqual(original), "\(yaml)")
    }

    @Test func yamlOutputKeepsOrderAndNumberText() throws {
        #expect(try Convert.run(.jsonToYAML, #"{"b":1.50,"a":{"c":[1,{"d":"x","e":"2"}]}}"#)
            == "b: 1.50\na:\n  c:\n  - 1\n  - d: x\n    e: \"2\"")
    }
}

@Suite struct CSVTests {
    @Test func csvToJSON() throws {
        let csv = "id,name,note\r\n007,\"a, b\",\"say \"\"hi\"\"\nbye\"\r\n8,x\r\n"
        #expect(try minified(Convert.run(.csvToJSON, csv))
            == #"[{"id":"007","name":"a, b","note":"say \"hi\"\nbye"},{"id":"8","name":"x","note":""}]"#)
        #expect(try minified(Convert.run(.csvToJSON, "a;b;c\n1;true;007", inferTypes: true))
            == #"[{"a":1,"b":true,"c":"007"}]"#)
        #expect(try minified(Convert.run(.csvToJSON, "a\tb\n1\t2")) == #"[{"a":"1","b":"2"}]"#)
    }

    @Test func nestedCellsComeBackAsStructures() throws {
        let json = #"[{"id":"007","ext":{"watch":[{"msgs":["a,b"]}],"slots":[]},"list":[1,2]}]"#
        let csv = try Convert.run(.jsonToCSV, json)
        #expect(try minified(Convert.run(.csvToJSON, csv)) == json)
        // 单元格里再套一层字符串化的 JSON 也展开；不是合法 JSON 的原样保留
        #expect(try minified(Convert.run(.csvToJSON, "a,b,c\n\"{\"\"d\"\":\"\"[1]\"\"}\",{oops,[x]"))
            == #"[{"a":{"d":[1]},"b":"{oops","c":"[x]"}]"#)
    }

    @Test func jsonToCSV() throws {
        #expect(try Convert.run(.jsonToCSV, #"[{"a":1,"b":"x,y"},{"b":null,"c":{"d":[1]}}]"#)
            == "a,b,c\n1,\"x,y\",\n,,\"{\"\"d\"\":[1]}\"")
        #expect(try Convert.run(.jsonToCSV, #"{"k":"v"}"#) == "k\nv")
        #expect(try Convert.run(.jsonToCSV, "[1,2]") == "value\n1\n2")
    }

    @Test(arguments: [(Convert.Direction.csvToJSON, "a,b\n1,2,3"), (.csvToJSON, "a,a\n1,2"), (.csvToJSON, "a\n\"x"),
                      (.jsonToCSV, "5"), (.jsonToCSV, "[1,{\"a\":1}]"), (.jsonToCSV, "{oops")])
    func rejects(direction: Convert.Direction, input: String) {
        #expect(throws: ConvertError.self) { try Convert.run(direction, input) }
    }
}

@MainActor @Suite struct ConvertToolTests {
    @Test func convertsReversesAndPicksDirection() {
        let store = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        let tool = ConvertTool(defaults: store)
        tool.accept(#"{"a":1}"#)
        #expect(tool.direction == .jsonToYAML && tool.output == "a: 1")
        tool.reverse()
        #expect(tool.direction == .yamlToJSON && tool.output == "{\n  \"a\": 1\n}")
        tool.accept("a,b\n1,2")
        #expect(tool.direction == .csvToJSON)
        tool.accept("k: v")
        #expect(tool.direction == .yamlToJSON)
        tool.input = "a: [1"
        #expect(tool.status?.isError == true && tool.output.isEmpty)
        #expect(ConvertTool(defaults: store).input == "a: [1")
    }
}
