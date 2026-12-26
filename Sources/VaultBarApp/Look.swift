import PadinaDesignSystem
import SwiftUI

extension Theme {
    /// The shared look (PadinaDesignSystem) with the browns of the app's icon. Everything but the accent comes from the package.
    static let look = PDTheme(accent: PDAccent(light: 0x6B2A12, dark: 0xF3B77A))
}

extension View {
    /// The root of an app window: rounded type for the system's own controls, the accent, the package's background and
    /// system tooltips.
    func windowLook() -> some View {
        fontDesign(.rounded).tint(Theme.look.accent)
            .scrollContentBackground(.hidden).background(Theme.look.window)
            .environment(\.pdTheme, Theme.look).environment(\.pdFloats, .system)
    }
}
