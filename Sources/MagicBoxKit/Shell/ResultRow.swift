import SwiftUI

/// “名称 + 值”的结果行，点击复制。
struct ResultRow: View {
    let label, value: String
    var labelWidth: CGFloat = 80
    var highlighted = false
    let copied: Bool
    let copy: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: copy) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .foregroundStyle(.secondary)
                    .frame(width: labelWidth, alignment: .leading)
                Text(value)
                    .font(.system(size: 14, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .foregroundStyle(.secondary)
                    .opacity(hovering || copied ? 1 : 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(highlighted ? Color.green.opacity(0.18) : Color.primary.opacity(hovering ? 0.06 : 0),
                        in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("点击复制")
    }
}
