import SwiftUI

struct Sidebar: View {
    @Bindable var state: AppState
    @AppStorage(Palette.key) private var palette = Palette.standard.rawValue
    @AppStorage(Appearance.transparencyKey) private var transparency = 0.0

    var body: some View {
        VStack(spacing: 8) {
            Button {
                state.isPaletteShown = true
            } label: {
                HStack {
                    Image(systemName: "magnifyingglass")
                    Text("搜索")
                    Spacer()
                    Text("⌘K").font(.caption)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 8))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .keyboardShortcut("k")
            .padding(.horizontal, 10)

            List(selection: $state.selectedID) {
                ForEach(state.tools.map(\.id), id: \.self) { id in
                    if let tool = state.tools.first(where: { $0.id == id }) {
                        Label { Text(tool.name) } icon: { ToolIcon(tool: tool) }
                            .padding(.vertical, 2)
                            .tag(id as String?)
                    }
                }
            }
            .scrollContentBackground(palette == Palette.standard.rawValue ? .automatic : .hidden)
        }
        // 主题配色时给侧边栏盖一层同色调，透明度照常生效
        .background {
            let current = Palette(stored: palette)
            if current != .standard {
                Color(nsColor: current.color(.sidebar))
                    .opacity(max(0.25, 1 - transparency))
                    .ignoresSafeArea()
            }
        }
        .navigationSplitViewColumnWidth(min: 160, ideal: 185, max: 240)
    }
}
