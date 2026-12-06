import JSONCore
import SwiftUI

struct ExtractPanel: View {
    let tool: JSONTool
    @Bindable var model: ExtractModel
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let displayLimit = 2000

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                TextField("字段名，如 msgs 或 watch.msgs", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, design: .monospaced))
                    .autocorrectionDisabled()
                    .focused($focused)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.06), in: .capsule)
                Button { model.close() } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)) }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("关闭 Esc")
            }
            HStack(spacing: 14) {
                Toggle("区分大小写", isOn: $model.caseSensitive)
                Toggle("展开数组", isOn: $model.flatten)
            }
            .toggleStyle(.checkbox)
            .font(.caption)
            Text(model.line.isEmpty ? "输入字段名，汇总它在整份 JSON 里的所有值" : model.line)
                .font(.caption)
                .foregroundStyle(.secondary)
            Divider().opacity(0.5)
            results
            if let summary = model.summary, !summary.entries.isEmpty {
                Menu("复制") {
                    Button("去重后的值") { tool.copy(model.copyText(.values)) }
                    Button("带次数的清单") { tool.copy(model.copyText(.counts)) }
                    Button("JSON 数组") { tool.copy(model.copyText(.json)) }
                }
                .menuStyle(.button)
                .controlSize(.small)
                .fixedSize()
            }
        }
        .padding(12)
        .frame(width: 360)
        .frame(maxHeight: 520)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: Palette.current.color(.background)).opacity(0.93), in: .rect(cornerRadius: 18))
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .onExitCommand { model.close() }
        .onChange(of: model.focusRequest, initial: true) { focused = true }
    }

    @ViewBuilder private var results: some View {
        if let entries = model.summary?.entries, !entries.isEmpty {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(entries.prefix(Self.displayLimit)) { entry in row(entry) }
                    if entries.count > Self.displayLimit {
                        Text("只显示前 \(Self.displayLimit) 种").font(.caption).foregroundStyle(.tertiary).padding(8)
                    }
                }
            }
            .frame(maxHeight: 380)
        }
    }

    private func row(_ entry: FieldSummary.Entry) -> some View {
        Button { model.jump(to: entry) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("×\(entry.count)")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, alignment: .trailing)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.text.count > 300 ? String(entry.text.prefix(300)) + "…" : entry.text)
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(entry.kind == .string ? Color.primary : Color.secondary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    Text(model.position(of: entry).map { "第 \($0)/\(entry.count) 处 · " } ?? "" + (entry.paths.first ?? ""))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 5)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("复制值") { tool.copy(entry.text) }
            if let path = entry.paths.first { Button("复制路径") { tool.copy(path) } }
        }
    }
}
