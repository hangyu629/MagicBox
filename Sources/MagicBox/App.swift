import MagicBoxKit
import SwiftUI

@main
struct MagicBoxApp: App {
    private let state = AppState(tools: ToolRegistry.makeTools())

    var body: some Scene {
        Window("MagicBox", id: "main") {
            RootView(state: state)
                .onOpenURL { url in
                    if state.open(url) { NSApp.activate() }
                }
                .onAppear {
                    AlfredList.write(state.tools)
                    // 仅供验收截图：启动参数 -debugAppearance dark|light
                    if let name = UserDefaults.standard.string(forKey: "debugAppearance") {
                        NSApp.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua)
                    }
                }
        }
        .defaultSize(width: 960, height: 620)
        .commands {
            TextEditingCommands()
            CommandMenu("外观") {
                Button("更透明") { adjustTransparency(1) }.keyboardShortcut("=", modifiers: [.command, .option])
                Button("更不透明") { adjustTransparency(-1) }.keyboardShortcut("-", modifiers: [.command, .option])
            }
        }
        Settings { SettingsView() }
    }

    private func adjustTransparency(_ steps: Int) {
        let key = Appearance.transparencyKey
        let value = Appearance.stepped(UserDefaults.standard.double(forKey: key), by: steps)
        UserDefaults.standard.set(value, forKey: key)
    }
}
