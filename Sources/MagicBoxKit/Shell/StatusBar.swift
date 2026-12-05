import SwiftUI

struct StatusBar: View {
    let status: ToolStatus?

    var body: some View {
        HStack(spacing: 6) {
            if let status {
                Circle()
                    .fill(status.isError ? Color.red : Color.green)
                    .frame(width: 7, height: 7)
                Button(status.text) { status.onClick?() }
                    .buttonStyle(.plain)
                    .disabled(status.onClick == nil)
            }
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .frame(height: 28)
    }
}
