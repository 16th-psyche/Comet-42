import AppKit
import SwiftUI

/// Comet 42's vintage-print look: muted inks on grained paper, like a 1970s risograph poster.
/// Charcoal paper in Dark mode, cream paper in Light mode. Every surface takes its colours from
/// here, never from raw colour literals, so both papers and Increase Contrast stay consistent.
///
/// Every text colour clears WCAG AA (4.5:1) against both paper stops and `surface`.
struct Theme {
    let isDark: Bool
    let highContrast: Bool

    // MARK: Paper

    var paperTop: Color { isDark ? Color(hex: 0x1B1916) : Color(hex: 0xF2EAD8) }
    var paperBottom: Color { isDark ? Color(hex: 0x221F1A) : Color(hex: 0xEAE0CA) }
    /// A solid stand-in for the paper, for window backgrounds AppKit draws.
    var base: Color { isDark ? Color(hex: 0x1E1C18) : Color(hex: 0xEEE5D1) }

    // MARK: Ink

    var text: Color { isDark ? Color(hex: 0xECE2CC) : Color(hex: 0x2A241C) }
    var textSecondary: Color {
        if highContrast { return text.opacity(0.85) }
        return isDark ? Color(hex: 0xA89E8A) : Color(hex: 0x625846)
    }

    /// The main accent: a faded rust, the colour of the one action a screen most wants.
    var accent: Color { isDark ? Color(hex: 0xE4744A) : Color(hex: 0xA3421E) }
    /// The second ink: a weathered teal, for context, attachments and the model.
    var teal: Color { isDark ? Color(hex: 0x6AA9A1) : Color(hex: 0x285F5B) }
    /// Highlights and warnings: mustard.
    var mustard: Color { isDark ? Color(hex: 0xD9AE4A) : Color(hex: 0x7A5610) }
    var warning: Color { mustard }

    /// Titles: rust, printed with a slight teal misregistration (see `printShadow`).
    var title: Color { accent }

    // MARK: Surfaces

    /// Chips, cards and wells: a slightly different sheet laid on the paper.
    var surface: Color { text.opacity(highContrast ? 0.14 : 0.06) }
    var surfaceHover: Color { accent.opacity(highContrast ? 0.28 : 0.14) }
    /// The footer's band, a shade deeper than the panel.
    var floor: Color { isDark ? Color.black.opacity(0.22) : Color(hex: 0x2A241C).opacity(0.05) }
    /// Dividers and outlines.
    var border: Color { text.opacity(highContrast ? 0.6 : 0.16) }
    var chipBorder: Color { text.opacity(highContrast ? 0.7 : 0.3) }
    /// The panel's and pop-ups' outer edge.
    var edge: Color { text.opacity(highContrast ? 0.8 : 0.22) }
    /// An inset well for code and commands, like a typeset block.
    var well: Color { isDark ? Color.black.opacity(0.28) : Color(hex: 0x2A241C).opacity(0.07) }
    /// The ink of hard offset shadows under stamps and tags.
    var shadowInk: Color { isDark ? Color.black.opacity(0.7) : Color(hex: 0x2A241C).opacity(0.85) }

    /// Text drawn on the rust stamp.
    var onAccent: Color { isDark ? Color(hex: 0x1B1916) : Color(hex: 0xF6EEDD) }

    /// Grain, halftone and misregistration; all off for Increase Contrast.
    var printEffects: Bool { !highContrast }

    // MARK: Fills

    /// The three bands of the 70s stripe, top to bottom. These are printing inks for decoration
    /// (rules, the sun, the comet), brighter than the text inks, and never carry text.
    var stripeColours: [Color] {
        isDark
            ? [Color(hex: 0xD9AE4A), Color(hex: 0xE0893F), Color(hex: 0xE4744A)]
            : [Color(hex: 0xD6A23A), Color(hex: 0xD2702C), Color(hex: 0xB84A24)]
    }

    var background: LinearGradient {
        LinearGradient(colors: [paperTop, paperBottom], startPoint: .top, endPoint: .bottom)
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
        let hex: UInt32 = dark ? 0x1E1C18 : 0xEEE5D1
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
            .tint(theme.accent)
    }
}

extension View {
    /// Resolves the palette for this view tree's appearance and contrast, and tints native
    /// controls (toggles, sliders, checkboxes, progress) to match. Apply at each window's root.
    func themed() -> some View { modifier(Themed()) }
}
