import SwiftUI

struct ActionBar: View {
    let actions: [ToolAction]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            ForEach(actions) { action in
                if action.menu.isEmpty {
                    Button(action: action.run) {
                        Text(action.title)
                            .contentTransition(.opacity)
                    }
                    .buttonStyle(BarButtonStyle())
                    .keyboardShortcut(action.shortcut)
                    .disabled(!action.isEnabled)
                } else {
                    Menu(action.title) {
                        ForEach(action.menu) { item in
                            Button(item.title, action: item.run).keyboardShortcut(item.shortcut)
                        }
                    }
                    .menuStyle(.button)
                    .buttonStyle(BarButtonStyle())
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .disabled(!action.isEnabled)
                    // 菜单没打开时快捷键也要生效
                    .background {
                        ForEach(action.menu) { item in
                            Button(item.title, action: item.run)
                                .keyboardShortcut(item.shortcut)
                                .disabled(!action.isEnabled)
                                .opacity(0)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
        .padding(5)
        .glassEffect(.regular.interactive(), in: .capsule)
        .shadow(color: .black.opacity(0.1), radius: 12, y: 4)
        .animation(reduceMotion ? nil : Motion.standard, value: actions.map(\.title))
        .animation(reduceMotion ? nil : Motion.quick, value: actions.map(\.isEnabled))
    }
}

/// 悬停高亮、按下回弹。
private struct BarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Label(configuration: configuration)
    }

    private struct Label: View {
        let configuration: Configuration
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let pressed = configuration.isPressed
            configuration.label
                .padding(.horizontal, 13)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(!isEnabled ? 0 : pressed ? 0.14 : hovering ? 0.08 : 0),
                            in: .capsule)
                .contentShape(.capsule)
                .scaleEffect(pressed && !reduceMotion ? 0.95 : 1)
                .opacity(isEnabled ? 1 : 0.35)
                .onHover { hovering = $0 }
                .animation(reduceMotion ? nil : Motion.quick, value: hovering)
                .animation(reduceMotion ? nil : Motion.standard, value: pressed)
        }
    }
}
