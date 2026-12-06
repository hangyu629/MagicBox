import SwiftUI

public struct RootView: View {
    @State private var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Palette.key) private var palette = Palette.standard.rawValue

    public init(state: AppState) {
        _state = State(initialValue: state)
    }

    public var body: some View {
        NavigationSplitView {
            Sidebar(state: state)
        } detail: {
            if let tool = state.selected {
                ToolContainer(tool: tool)
                    .id(tool.id)
                    .navigationTitle(tool.name)
            } else {
                Text("还没有工具").foregroundStyle(.secondary)
            }
        }
        .overlay {
            if state.isPaletteShown {
                CommandPalette(state: state)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
            }
        }
        .animation(reduceMotion ? nil : Motion.standard, value: state.isPaletteShown)
        .frame(minWidth: 720, minHeight: 460)
        .tint(Palette(stored: palette).accent.map { Color(nsColor: $0) })
        .containerBackground(for: .window) { WindowBackdrop() }
        .onChange(of: palette) { NotificationCenter.default.post(name: Palette.didChange, object: nil) }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    }
}

private struct ToolContainer: View {
    let tool: any Tool

    var body: some View {
        VStack(spacing: 0) {
            tool.makeView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    if !tool.actions.isEmpty {
                        ActionBar(actions: tool.actions).padding(.bottom, 14)
                    }
                }
            StatusBar(status: tool.status)
        }
    }
}
