import SwiftUI

struct TreeView: View {
    @Bindable var tool: JSONTool

    var body: some View {
        List(selection: $tool.selectedRow) {
            ForEach(tool.tree?.rows ?? []) { row in
                HStack(spacing: 6) {
                    Button {
                        tool.toggle(row.id)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .rotationEffect(.degrees(tool.tree?.isExpanded(row.id) == true ? 90 : 0))
                            .frame(width: 12, height: 16)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .opacity(row.isExpandable ? 1 : 0)
                    Text(row.label).foregroundStyle(.purple)
                    Text(row.preview).foregroundStyle(row.isExpandable ? .secondary : .primary).lineLimit(1)
                }
                .font(.system(size: 13, design: .monospaced))
                .padding(.leading, CGFloat(row.depth) * 18)
                .listRowSeparator(.hidden)
                .tag(row.id)
                .contextMenu {
                    Button("复制路径") { tool.copy(row.path) }
                    Button("复制值") { tool.copy(tool.tree?.valueText(row.id) ?? "") }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 64, for: .scrollContent)
        .onKeyPress(.rightArrow) { setExpanded(true) }
        .onKeyPress(.leftArrow) { setExpanded(false) }
    }

    private func setExpanded(_ expanded: Bool) -> KeyPress.Result {
        guard let id = tool.selectedRow, let tree = tool.tree,
              tree.rows.first(where: { $0.id == id })?.isExpandable == true,
              tree.isExpanded(id) != expanded else { return .ignored }
        tool.toggle(id)
        return .handled
    }
}
