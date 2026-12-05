import SwiftUI

@MainActor @Observable public final class AppState {
    public let tools: [any Tool]
    private let defaults: UserDefaults
    public var selectedID: String? {
        didSet { defaults.set(selectedID, forKey: "selectedTool") }
    }
    public var isPaletteShown = false

    public init(tools: [any Tool], defaults: UserDefaults = .standard) {
        self.tools = tools
        self.defaults = defaults
        let saved = defaults.string(forKey: "selectedTool")
        selectedID = tools.contains { $0.id == saved } ? saved : tools.first?.id
    }

    public var selected: (any Tool)? {
        tools.first { $0.id == selectedID }
    }
}
