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

    private func allTools() -> AppState {
        let store = { UserDefaults(suiteName: "test.\(UUID().uuidString)")! }
        return AppState(tools: [JSONTool(model: tempModel()), SQLTool(model: tempSQLModel()),
                                TextDiffTool(model: tempDiffModel()), TimestampTool(defaults: store()),
                                HashTool(defaults: store()), CodecTool(defaults: store()), URLTool(defaults: store())],
                        defaults: store())
    }

    @Test(arguments: [
        (#"{"a":1}"#, "json"), ("[1,2]", "json"), (#"{"d":"{"a":1}"}"#, "json"), (#"{\"a\":1}"#, "json"),
        ("{oops", "json"),
        ("select * from t where id = 1", "sql"), ("-- c\nUPDATE t SET a=1", "sql"), ("insert into t values (1)", "sql"),
        ("1796325420", "timestamp"), ("1796325420123", "timestamp"), ("2026-12-03 19:17:00", "timestamp"),
        ("https://a.com/p?x=1", "url"),
        ("https%3A%2F%2Fa.com", "codec"), ("5L2g5aW977yM5LiW55WM", "codec"), ("a\\u4e2d", "codec"),
    ])
    func recognises(text: String, tool: String) {
        let state = allTools()
        #expect(state.open(URL(string: "magicbox://clipboard")!, clipboard: { text }))
        #expect(state.selectedID == tool, "\(text) → \(state.selectedID ?? "-")")
    }

    @Test(arguments: ["hello world", "Update the document today", "select a seat", "42", ""])
    func unknownContentAsksInsteadOfGuessing(text: String) {
        let state = allTools()
        state.selectedID = "hash"
        _ = state.open(URL(string: "magicbox://clipboard")!, clipboard: { text })
        #expect(state.selectedID == "hash" && state.isPaletteShown)
    }

    @Test func recognisedContentIsFilledIn() {
        let state = allTools()
        _ = state.open(URL(string: "magicbox://clipboard")!, clipboard: { "select 1 from t" })
        let sql = state.selected as! SQLTool
        #expect(sql.model.text == "SELECT\n  1\nFROM t")
    }

    @Test func alfredListHasSmartItemAndOnePerTool() throws {
        let (state, _, _, _) = make()
        let object = try JSONSerialization.jsonObject(with: AlfredList.data(for: state.tools)) as! [String: Any]
        let items = object["items"] as! [[String: Any]]
        #expect(items.map { $0["arg"] as! String }
            == ["magicbox://clipboard", "magicbox://json", "magicbox://sql", "magicbox://text-diff"])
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
