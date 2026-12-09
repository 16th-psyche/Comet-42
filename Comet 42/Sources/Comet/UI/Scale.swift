import SwiftUI

/// A plain key, not `@Entry`: the Command Line Tools ship no SwiftUI macro plugin.
private struct UIScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    /// The reader's text size, 1 being the designed size; every panel font is multiplied by it.
    var uiScale: CGFloat {
        get { self[UIScaleKey.self] }
        set { self[UIScaleKey.self] = newValue }
    }
}

private struct ScaledFont: ViewModifier {
    @Environment(\.uiScale) private var scale
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    /// To the nearest half point, so 10.5 and 11 stay different sizes but scaled text lands on
    /// sizes the font renders cleanly. These sizes are deliberately fixed: the reader's text
    /// size setting (`uiScale`) is the one scale that applies.
    static func snap(_ size: CGFloat) -> CGFloat { (size * 2).rounded() / 2 }

    func body(content: Content) -> some View {
        content.font(.system(size: Self.snap(size * scale), weight: weight, design: design))
    }
}

extension View {
    func scaledFont(
        _ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default
    ) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design))
    }
}

private struct NamedScaledFont: ViewModifier {
    @Environment(\.uiScale) private var scale
    let name: String
    let size: CGFloat

    func body(content: Content) -> some View {
        content.font(.custom(name, fixedSize: ScaledFont.snap(size * scale)))
    }
}

extension View {
    /// A named face (the typewriter labels, the poster titles) at the reader's text size.
    func scaledFont(named name: String, _ size: CGFloat) -> some View {
        modifier(NamedScaledFont(name: name, size: size))
    }
}
