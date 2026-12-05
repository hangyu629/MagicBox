import Foundation
import JSONCore
import Testing
@testable import MagicBoxKit

@MainActor func tempModel(_ directory: URL? = nil) -> JSONModel {
    let dir = directory ?? FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    return JSONModel(fileURL: dir.appending(path: "json.txt"),
                     defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!)
}

@MainActor @Suite struct JSONModelTests {
    @Test func autoFormatOnlyWhenEmptyOrAllSelected() {
        #expect(JSONModel.shouldAutoFormat(existing: "", selection: NSRange(location: 0, length: 0)))
        #expect(JSONModel.shouldAutoFormat(existing: " \n", selection: NSRange(location: 2, length: 0)))
        #expect(JSONModel.shouldAutoFormat(existing: "abc", selection: NSRange(location: 0, length: 3)))
        #expect(!JSONModel.shouldAutoFormat(existing: "abc", selection: NSRange(location: 0, length: 2)))
        #expect(!JSONModel.shouldAutoFormat(existing: "abc", selection: NSRange(location: 3, length: 0)))
    }

    @Test func invalidTextYieldsNilAndUnchanged() async {
        let model = tempModel()
        model.text = "{oops"
        await model.validate()
        #expect(model.formatted() == nil)
        #expect(model.minified() == nil)
        #expect(model.text == "{oops")
    }

    @Test func formatsWithDefaultIndent() async {
        let model = tempModel()
        #expect(model.indent == 2)
        model.text = #"{"a":1}"#
        await model.validate()
        #expect(model.formatted() == "{\n  \"a\": 1\n}")
    }

    @Test func staleResultDiscarded() {
        let model = tempModel()
        model.text = "1"
        let old = model.revision
        model.text = "2"
        model.apply(.success(JSONNode(kind: .null, range: 0..<1)), for: old)
        #expect(model.document == nil)
    }

    @Test func textPersists() {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let model = tempModel(dir)
        model.text = "[\"保存\"]"
        model.flush()
        #expect(tempModel(dir).text == "[\"保存\"]")
    }
}
