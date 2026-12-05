import SwiftUI

public struct RootView: View {
    @State private var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
    }
}

private struct ToolContainer: View {
    let tool: any Tool

    var body: some View {
        VStack(spacing: 0) {
            tool.makeView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .top) { EdgeFade(edge: .top, height: 14) }
                .overlay(alignment: .bottom) { EdgeFade(edge: .bottom, height: 86) }
                .overlay(alignment: .bottom) {
                    if !tool.actions.isEmpty {
                        ActionBar(actions: tool.actions).padding(.bottom, 14)
                    }
                }
            StatusBar(status: tool.status)
        }
    }
}
