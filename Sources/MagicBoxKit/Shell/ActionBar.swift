import SwiftUI

struct ActionBar: View {
    let actions: [ToolAction]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(actions) { action in
                Button(action: action.run) {
                    Text(action.title)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(action.shortcut)
                .disabled(!action.isEnabled)
                .opacity(action.isEnabled ? 1 : 0.35)
            }
        }
        .padding(5)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}
