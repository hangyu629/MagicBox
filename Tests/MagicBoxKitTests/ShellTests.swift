import SwiftUI
import Testing
@testable import MagicBoxKit

@MainActor final class FakeTool: Tool {
    let id: String, name: String, keywords: [String]
    let symbol = "star"
    init(_ id: String, _ name: String, _ keywords: [String]) {
        self.id = id; self.name = name; self.keywords = keywords
    }
    func detect(_ text: String) -> Double { 0 }
    func makeView() -> AnyView { AnyView(EmptyView()) }
    var actions: [ToolAction] { [] }
    var status: ToolStatus? { nil }
}

@MainActor @Suite struct ShellTests {
    let tools: [any Tool] = [FakeTool("json", "JSON", ["格式化", "Pretty"]), FakeTool("time", "时间戳", ["date"])]

    @Test func searchMatchesNameAndKeywords() {
        #expect(searchTools("js", in: tools).map(\.id) == ["json"])
        #expect(searchTools("PRETTY", in: tools).map(\.id) == ["json"])
        #expect(searchTools("时间", in: tools).map(\.id) == ["time"])
        #expect(searchTools("zzz", in: tools).isEmpty)
    }

    @Test func emptyQueryReturnsAll() {
        #expect(searchTools("  ", in: tools).map(\.id) == ["json", "time"])
    }

    @Test func selectedToolRestored() {
        let defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        #expect(AppState(tools: tools, defaults: defaults).selectedID == "json")
        AppState(tools: tools, defaults: defaults).selectedID = "time"
        #expect(AppState(tools: tools, defaults: defaults).selected?.id == "time")
        defaults.set("gone", forKey: "selectedTool")
        #expect(AppState(tools: tools, defaults: defaults).selectedID == "json")
    }
}
