import SwiftUI

/// 右上角的查找替换浮条。（提取面板打开时让出右侧位置。）
struct FindBarHost: View {
    let find: FindController
    var trailingInset: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if find.isShown {
                FindBar(find: find)
                    .padding(.top, 8)
                    .padding(.trailing, 18 + trailingInset)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -8)))
            }
        }
        .animation(reduceMotion ? nil : Motion.standard, value: find.isShown)
    }
}

private struct FindBar: View {
    @Bindable var find: FindController
    @FocusState private var focus: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 计数 52 + 三个图标 22×3 + 间距 4×3
    private static let trailingWidth: CGFloat = 130

    private enum Field { case query, replacement }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                icon("chevron.right", "显示替换") { find.showsReplace.toggle() }
                    .rotationEffect(.degrees(find.showsReplace ? 90 : 0))
                field("查找", text: $find.query, .query)
                    .onKeyPress(keys: [.return]) { press in
                        press.modifiers.contains(.shift) ? find.previous() : find.next()
                        return .handled
                    }
                // 右侧操作区与替换行等宽，两个输入框才对得齐
                HStack(spacing: 4) {
                    Text(find.position)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 52, alignment: .trailing)
                    icon("chevron.up", "上一个 ⇧⌘G") { find.previous() }
                        .keyboardShortcut("g", modifiers: [.command, .shift])
                    icon("chevron.down", "下一个 ⌘G") { find.next() }
                        .keyboardShortcut("g")
                    icon("xmark", "关闭 Esc") { find.close() }
                }
                .frame(width: Self.trailingWidth)
            }
            if find.showsReplace {
                HStack(spacing: 4) {
                    Color.clear.frame(width: 22, height: 1)
                    field("替换为", text: $find.replacement, .replacement)
                        .onSubmit { find.replaceCurrent() }
                    HStack(spacing: 4) {
                        Button { find.replaceCurrent() } label: { Text("替换").frame(maxWidth: .infinity) }
                        Button { find.replaceAll() } label: { Text("全部").frame(maxWidth: .infinity) }
                    }
                    .frame(width: Self.trailingWidth)
                }
                .controlSize(.small)
                .disabled(find.current == nil)
                .transition(.opacity)
            }
        }
        .padding(7)
        .frame(width: 370)
        // 玻璃下垫半透明底，保证盖在正文上仍可读
        .background(Color(nsColor: Palette.current.color(.background)).opacity(0.93), in: .rect(cornerRadius: 18))
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .animation(reduceMotion ? nil : Motion.standard, value: find.showsReplace)
        .onExitCommand { find.close() }
        .onChange(of: find.focusRequest, initial: true) { focus = .query }
    }

    private func field(_ title: String, text: Binding<String>, _ id: Field) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.plain)
            .autocorrectionDisabled()
            .font(.system(size: 13, design: .monospaced))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.06), in: .capsule)
            .focused($focus, equals: id)
    }

    private func icon(_ name: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 22, height: 22)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(help)
    }
}
