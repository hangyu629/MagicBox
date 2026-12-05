import SwiftUI

struct StatusBar: View {
    let status: ToolStatus?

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
            }
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .frame(height: 28)
    }
}
