import SwiftUI

struct TimestampView: View {
    @Bindable var tool: TimestampTool
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                current
                TextField("时间戳或日期", text: $tool.input)
                    .textFieldStyle(.plain)
                    .font(.system(size: 22, design: .monospaced))
                    .autocorrectionDisabled()
                    .focused($focused)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 12))
                // 相对时间要跟着走
                TimelineView(.periodic(from: .now, by: 1)) { _ in results }
            }
            .frame(maxWidth: 620)
            .padding(24)
            .padding(.bottom, 60)
            .frame(maxWidth: .infinity)
        }
        .onAppear { focused = true }
    }

    private var current: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = String(Int64(context.date.timeIntervalSince1970))
            HStack(spacing: 10) {
                Text("当前时间戳").foregroundStyle(.secondary)
                Text(seconds)
                    .font(.system(size: 15, weight: .medium, design: .monospaced))
                    .contentTransition(.numericText())
                Spacer()
                Button(tool.copied == "current" ? "已复制 ✓" : "复制") { tool.copy(seconds, id: "current") }
                    .controlSize(.small)
            }
        }
    }

    private var results: some View {
        VStack(spacing: 0) {
            ForEach(tool.rows) { row in
                ResultRow(label: row.label, value: row.value, copied: tool.copied == row.id) { tool.copy(row.value, id: row.id) }
                Divider().opacity(0.5)
            }
        }
    }
}
