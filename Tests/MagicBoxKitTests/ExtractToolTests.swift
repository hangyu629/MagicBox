import AppKit
import Testing
@testable import MagicBoxKit

@MainActor @Suite struct ExtractToolTests {
    private let json = "{\n  \"watch\": [\n    {\"msgs\": [\"X\", \"Y\"]},\n    {\"msgs\": [\"X\"]}\n  ]\n}"

    private func make() async -> JSONTool {
        let model = tempModel()
        model.text = json
        let tool = JSONTool(model: model)
        await model.validate()
        return tool
    }

    @Test func queryProducesSummaryAndStatus() async {
        let tool = await make()
        tool.extract.open(prefill: nil)
        tool.extract.query = "msgs"
        await tool.extract.task?.value
        #expect(tool.extract.summary?.entries.map(\.text) == ["X", "Y"])
        #expect(tool.extract.line == "msgs 出现 2 处，3 个值，去重后 2 种")
        tool.extract.flatten = false
        await tool.extract.task?.value
        #expect(tool.extract.summary?.entries.count == 2)
        tool.extract.query = "nothing"
        await tool.extract.task?.value
        #expect(tool.extract.line == "没有找到 nothing")
    }

    @Test func clickingCyclesThroughOccurrencesAndSelects() async throws {
        let tool = await make()
        tool.extract.open(prefill: nil)
        tool.extract.query = "msgs"
        await tool.extract.task?.value
        let entry = try #require(tool.extract.summary?.entries.first)
        let text = tool.editor.textView.string as NSString
        tool.extract.jump(to: entry)
        #expect(text.substring(with: tool.editor.textView.selectedRange()) == "\"msgs\": [\"X\", \"Y\"]")
        tool.extract.jump(to: entry)
        #expect(text.substring(with: tool.editor.textView.selectedRange()) == "\"msgs\": [\"X\"]")
        tool.extract.jump(to: entry)
        #expect(text.substring(with: tool.editor.textView.selectedRange()).hasPrefix("\"msgs\": [\"X\", "))
    }

    @Test func prefillsFromSelectionAndRefreshesOnEdit() async {
        let tool = await make()
        tool.extract.open(prefill: "msgs")
        await tool.extract.task?.value
        #expect(tool.extract.query == "msgs" && tool.extract.summary?.matchCount == 2)
        tool.model.text = #"{"msgs":"only"}"#
        await tool.model.validate()
        await tool.extract.task?.value
        #expect(tool.extract.summary?.matchCount == 1)
        #expect(tool.extract.copyText(.json) == "[\n  \"only\"\n]")
        #expect(tool.extract.copyText(.counts) == "1\tonly")
        #expect(tool.extract.copyText(.values) == "only")
    }

    @Test func unavailableForInvalidJSON() async {
        let model = tempModel()
        model.text = "{oops"
        let tool = JSONTool(model: model)
        await model.validate()
        #expect(tool.actions.first { $0.id == "extract" }?.isEnabled == false)
    }
}
