import SwiftUI

struct CommandPalette: View {
    let state: AppState
    @State private var query = ""
    @State private var index = 0
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var results: [any Tool] { searchTools(query, in: state.tools) }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.12)
                .ignoresSafeArea()
                .onTapGesture { close() }

            VStack(spacing: 0) {
                TextField("搜索工具", text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .padding(14)
                    .focused($focused)
                    .onSubmit { choose(index) }
                    .onKeyPress(.downArrow) { move(1) }
                    .onKeyPress(.upArrow) { move(-1) }
                    .onKeyPress(.escape) { close(); return .handled }
                    .onChange(of: query) { index = 0 }
                Divider()
                VStack(spacing: 2) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { n, tool in
                        HStack {
                            ToolIcon(tool: tool)
                            Text(tool.name)
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(n == index ? Color.accentColor.opacity(0.22) : .clear,
                                    in: .rect(cornerRadius: 8))
                        .contentShape(.rect)
                        .onTapGesture { choose(n) }
                    }
                    if results.isEmpty {
                        Text("没有匹配的工具").foregroundStyle(.secondary).padding(8)
                    }
                }
                .padding(6)
                .animation(reduceMotion ? nil : Motion.quick, value: index)
            }
            .frame(width: 420)
            // 玻璃下垫半透明底，保证浮层盖在密集文字上仍可读
            .background(Color(nsColor: Palette.current == .standard ? .windowBackgroundColor : Palette.current.color(.background))
                .opacity(0.7), in: .rect(cornerRadius: 20))
            .glassEffect(.regular, in: .rect(cornerRadius: 20))
            .shadow(color: .black.opacity(0.18), radius: 24, y: 10)
            .padding(.top, 70)
        }
        .onAppear { focused = true }
        .onExitCommand { close() }
    }

    private func move(_ delta: Int) -> KeyPress.Result {
        if !results.isEmpty { index = (index + delta + results.count) % results.count }
        return .handled
    }

    private func choose(_ n: Int) {
        guard results.indices.contains(n) else { return }
        state.selectedID = results[n].id
        close()
    }

    private func close() { state.isPaletteShown = false }
}
