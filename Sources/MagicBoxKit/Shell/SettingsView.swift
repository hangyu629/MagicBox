import SwiftUI

public struct SettingsView: View {
    @AppStorage("json.indent") private var indent = 2

    @AppStorage(Appearance.transparencyKey) private var transparency = 0.0

    @AppStorage(Theme.key) private var theme = Theme.system.rawValue

    @AppStorage(Palette.key) private var palette = Palette.standard.rawValue

    public init() {}

    public var body: some View {
        Form {
            Picker("JSON 缩进", selection: $indent) {
                Text("2 个空格").tag(2)
                Text("4 个空格").tag(4)
            }
            Section("窗口") {
                Picker("主题", selection: $theme) {
                    ForEach(Theme.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .onChange(of: theme) { Theme(stored: theme).apply() }
                IconPicker()
                Picker("配色", selection: $palette) {
                    ForEach(Palette.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                Slider(value: $transparency, in: 0...Appearance.maximum) {
                    Text("透明度 \(Int((transparency * 100).rounded()))%")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 340)
    }
}
