import SwiftUI

struct URLToolView: View {
    @Bindable var tool: URLTool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PlainInput(text: $tool.input)
                    .frame(height: 96)
                    .boxed(placeholder: tool.input.isEmpty ? "粘贴链接" : nil)
                if let parts = tool.parts {
                    section("链接", [("协议", parts.scheme), ("主机", parts.host), ("端口", parts.port),
                                    ("路径", parts.path), ("片段", parts.fragment)].filter { !$0.1.isEmpty })
                    if !parts.parameters.isEmpty { parameters(parts.parameters) }
                }
            }
            .frame(maxWidth: 860)
            .padding(24)
            .padding(.bottom, 60)
            .frame(maxWidth: .infinity)
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 12)
    }

    private func section(_ name: String, _ rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            title(name)
            ForEach(rows, id: \.0) { label, value in
                ResultRow(label: label, value: value, labelWidth: 170, copied: tool.feedback.id == label) {
                    tool.feedback.copy(value, id: label)
                }
                Divider().opacity(0.5)
            }
        }
    }

    private func parameters(_ list: [URLParameter]) -> some View {
        // 参数可能上百个
        LazyVStack(alignment: .leading, spacing: 0) {
            title("参数")
            ForEach(list) { parameter in
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    ResultRow(label: parameter.name, value: parameter.value, labelWidth: 170,
                              copied: tool.feedback.id == "p\(parameter.id)") {
                        tool.feedback.copy(parameter.value, id: "p\(parameter.id)")
                    }
                    if parameter.isLink {
                        Button("解析") { tool.open(parameter.value) }.controlSize(.small)
                    }
                }
                Divider().opacity(0.5)
            }
        }
    }
}
