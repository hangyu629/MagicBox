import SwiftUI

struct StatusBar: View {
    let status: ToolStatus?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            if let status {
                Circle()
                    .fill(status.isError ? Color.red : Color.green)
                    .frame(width: 7, height: 7)
                if let onClick = status.onClick {
                    Button(status.text, action: onClick).buttonStyle(.plain)
                } else {
                    Text(status.text).lineLimit(1)
                }
                if let fix = status.fix {
                    Button(fix.title, action: fix.run)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .transition(.opacity.combined(with: .offset(x: -8)))
                }
            }
            Spacer()
            if let detail = status?.detail {
                Button(action: detail.run) {
                    Text(detail.title)
                        .font(.caption.monospaced())
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                .buttonStyle(.plain)
                .help("点击复制路径")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .frame(height: 28)
        .animation(reduceMotion ? nil : Motion.standard, value: status?.isError)
        .animation(reduceMotion ? nil : Motion.standard, value: status?.fix != nil)
    }
}
