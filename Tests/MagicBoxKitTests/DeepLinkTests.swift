import AppKit
import Testing
@testable import MagicBoxKit

@MainActor @Suite struct DeepLinkTests {
    private func make() -> (AppState, JSONTool, SQLTool, TextDiffTool) {
        let json = JSONTool(model: tempModel())
        let sql = SQLTool(model: tempSQLModel())
        let diff = TextDiffTool(model: tempDiffModel())
        let state = AppState(tools: [json, sql, diff], defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!)
        return (state, json, sql, diff)
    }

    @Test func switchesToKnownToolOnly() {
        let (state, _, sql, _) = make()
        state.isPaletteShown = true
        #expect(state.open(URL(string: "magicbox://sql")!, clipboard: { "select 1" }))
        #expect(state.selectedID == "sql" && !state.isPaletteShown)
        #expect(sql.model.text.isEmpty, "没带 paste 参数时不读剪贴板")
        #expect(!state.open(URL(string: "magicbox://nope")!, clipboard: { nil }))
        #expect(!state.open(URL(string: "https://sql")!, clipboard: { nil }))
        #expect(state.selectedID == "sql")
    }

    @Test func pasteReplacesAndFormats() async {
        let (state, json, sql, _) = make()
        sql.editor.pane.undoManager.groupsByEvent = false
        _ = state.open(URL(string: "magicbox://sql?paste=1")!, clipboard: { "select 1" })
        #expect(sql.model.text == "SELECT\n  1")
        _ = state.open(URL(string: "magicbox://sql?paste=1")!, clipboard: { "select 2" })
        #expect(sql.model.text == "SELECT\n  2")
        sql.editor.pane.undoManager.undo()
        sql.editor.pane.undoManager.undo()
        #expect(sql.model.text == "SELECT\n  1")
        json.editor.undoManager.groupsByEvent = false
        _ = state.open(URL(string: "magicbox://json?paste=1")!, clipboard: { #"{"a":1}"# })
        for _ in 0..<100 where !json.model.text.contains("\n") { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(json.model.text == "{\n  \"a\": 1\n}")
        // 剪贴板为空不清掉内容
        _ = state.open(URL(string: "magicbox://sql?paste=1")!, clipboard: { "" })
        #expect(sql.model.text == "SELECT\n  1")
    }

    @Test func diffFillsLeftThenRight() {
        let (state, _, _, diff) = make()
        let url = URL(string: "magicbox://text-diff?paste=1")!
        _ = state.open(url, clipboard: { "a" })
        _ = state.open(url, clipboard: { "b" })
        #expect(diff.model.left == "a" && diff.model.right == "b")
    }

    @Test func alfredListCoversEveryTool() throws {
        let (state, _, _, _) = make()
        let object = try JSONSerialization.jsonObject(with: AlfredList.data(for: state.tools)) as! [String: Any]
        let items = object["items"] as! [[String: Any]]
        #expect(items.map { $0["arg"] as! String } == [
            "magicbox://json", "magicbox://json?paste=1", "magicbox://sql", "magicbox://sql?paste=1",
            "magicbox://text-diff", "magicbox://text-diff?paste=1",
        ])
        #expect((items[2]["match"] as! String).contains("mysql"))
    }
}

@MainActor @Suite struct AlfredIconTests {
    @Test func writesAnIconPerTool() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let tools: [any Tool] = [JSONTool(model: tempModel()), SQLTool(model: tempSQLModel())]
        AlfredList.write(tools, to: dir)
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: dir.appending(path: "alfred.json"))) as! [String: Any]
        for item in object["items"] as! [[String: Any]] {
            let path = try #require((item["icon"] as? [String: String])?["path"])
            #expect(NSImage(contentsOfFile: path)?.representations.first?.pixelsWide == 256)
        }
    }
}
