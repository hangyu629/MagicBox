import MagicBoxKit
import SwiftUI

@main
struct MagicBoxApp: App {
    private let state = AppState(tools: ToolRegistry.makeTools())

    var body: some Scene {
        Window("MagicBox", id: "main") {
            RootView(state: state)
        }
        .defaultSize(width: 960, height: 620)
        .commands { TextEditingCommands() }
    }
}
