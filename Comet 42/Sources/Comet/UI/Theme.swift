import AppKit
import SwiftUI

/// Comet 42's synthwave look: neon on a night sky in Dark mode ("Midnight"), the same accents on
/// a pale sunrise in Light mode ("Sunrise"). Every surface takes its colours from here, never
/// from raw colour literals, so both palettes and Increase Contrast stay consistent.
///
/// Every text colour clears WCAG AA (4.5:1) against both background stops and `surface`.
struct Theme {
    let isDark: Bool
    let highContrast: Bool

    // MARK: Palette

    var backgroundTop: Color { isDark ? Color(hex: 0x1A0B3D) : Color(hex: 0xFFF6EE) }
    var backgroundBottom: Color { isDark ? Color(hex: 0x0B0620) : Color(hex: 0xF3E8FF) }
    /// A solid stand-in for the gradient, for window backgrounds AppKit draws.
    var base: Color { isDark ? Color(hex: 0x130830) : Color(hex: 0xF9EFF7) }

    var text: Color { isDark ? Color(hex: 0xF4ECFF) : Color(hex: 0x2A1446) }
    var textSecondary: Color {
        if highContrast { return text.opacity(0.85) }
        return isDark ? Color(hex: 0xB8A6D9) : Color(hex: 0x5E4880)
    }

    var magenta: Color { isDark ? Color(hex: 0xFF3EA5) : Color(hex: 0xAD1159) }
    var cyan: Color { isDark ? Color(hex: 0x2DE2E6) : Color(hex: 0x006570) }
    /// Warnings and notices: the orange of the sunset.
    var warning: Color { isDark ? Color(hex: 0xFF9E3D) : Color(hex: 0x9A4306) }
    var violet: Color { isDark ? Color(hex: 0x8B5CF6) : Color(hex: 0x6D3FD6) }

    /// Chips, cards and wells.
    var surface: Color {
        if isDark { return Color(hex: 0xFFFFFF).opacity(highContrast ? 0.16 : 0.07) }
        return Color(hex: 0x6D3FD6).opacity(highContrast ? 0.18 : 0.09)
    }
    var surfaceHover: Color { magenta.opacity(highContrast ? 0.3 : 0.16) }
    /// The footer's floor, a shade deeper than the panel.
    var floor: Color { isDark ? Color.black.opacity(0.28) : Color(hex: 0x6D3FD6).opacity(0.06) }
    /// Dividers and outlines.
    var border: Color {
        if highContrast { return text.opacity(0.6) }
        return isDark ? Color(hex: 0xB8A6D9).opacity(0.22) : Color(hex: 0x5E4880).opacity(0.22)
    }
    var chipBorder: Color { highContrast ? text.opacity(0.7) : magenta.opacity(isDark ? 0.45 : 0.35) }
    var grid: Color { magenta.opacity(isDark ? 0.22 : 0.16) }
    /// A dark "terminal" well for code and commands.
    var terminal: Color { isDark ? Color.black.opacity(0.42) : Color(hex: 0x2A1446).opacity(0.07) }

    /// Text drawn on top of the sunset gradient.
    var onSunset: Color { Color(hex: 0x1A0B3D) }

    var glowsEnabled: Bool { !highContrast }
    var showsGrid: Bool { !highContrast }

    // MARK: Gradients

    /// Yellow through orange to magenta: buttons and fills that carry dark text.
    var sunset: LinearGradient {
        LinearGradient(
            colors: [Color(hex: 0xFFD23F), Color(hex: 0xFF9E3D), Color(hex: 0xFF3EA5)],
            startPoint: .leading, endPoint: .trailing)
    }

    /// The full horizon, into violet: rules, rings and decoration only, never under text.
    var horizon: LinearGradient {
        LinearGradient(
            colors: [Color(hex: 0xFFD23F), Color(hex: 0xFF9E3D), Color(hex: 0xFF3EA5), Color(hex: 0x8B5CF6)],
            startPoint: .leading, endPoint: .trailing)
    }

    /// Headings and titles drawn in the gradient; deepened in Sunrise so they read on pale.
    var headline: LinearGradient {
        isDark
            ? LinearGradient(
                colors: [Color(hex: 0xFFD23F), Color(hex: 0xFF7AB8)], startPoint: .leading, endPoint: .trailing)
            : LinearGradient(
                colors: [Color(hex: 0xB4380C), Color(hex: 0xAD1159), Color(hex: 0x6D3FD6)],
                startPoint: .leading, endPoint: .trailing)
    }

    var background: LinearGradient {
        LinearGradient(colors: [backgroundTop, backgroundBottom], startPoint: .top, endPoint: .bottom)
    }

    /// The panel's edge: magenta into cyan.
    var neonEdge: LinearGradient {
        LinearGradient(colors: [magenta, violet, cyan], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func resolve(scheme: ColorScheme, contrast: ColorSchemeContrast, forceHighContrast: Bool = false)
        -> Theme
    {
        Theme(isDark: scheme == .dark, highContrast: contrast == .increased || forceHighContrast)
    }
}

extension Theme {
    /// The window colour AppKit paints behind a themed window's content (and under its title
    /// bar), following the window's own appearance.
    static let windowBackground = NSColor(name: "CometWindowBackground") { appearance in
        let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let hex: UInt32 = dark ? 0x130830 : 0xF9EFF7
        return NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// Plain keys, not `@Entry`: the Command Line Tools ship no SwiftUI macro plugin.
private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme(isDark: true, highContrast: false)
}

/// The demo's `--contrast`: Increase Contrast can't be switched on for one app.
enum ThemeOverride {
    nonisolated(unsafe) static var forceHighContrast = false
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

private struct Themed: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let theme = Theme.resolve(
            scheme: scheme, contrast: contrast, forceHighContrast: ThemeOverride.forceHighContrast)
        content
            .environment(\.theme, theme)
            .tint(theme.magenta)
    }
}

extension View {
    /// Resolves the palette for this view tree's appearance and contrast, and tints native
    /// controls (toggles, sliders, checkboxes, progress) to match. Apply at each window's root.
    func themed() -> some View { modifier(Themed()) }
}
