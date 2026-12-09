import AppKit
import SwiftUI

// The synthwave building blocks every window shares. Colours come from `Theme`.

/// The night (or sunrise) behind a window or the panel.
struct RetroBackground: View {
    enum Kind {
        /// The floating panel: the gradient alone; the footer draws its own grid floor.
        case panel
        /// Settings and the welcome steps: the gradient with a low horizon glow.
        case window
        /// The Settings sidebar: a little deeper than the pages beside it.
        case sidebar
        /// The welcome page's hero: stars, a striped sun on the horizon and a grid floor.
        case scene
    }

    let kind: Kind
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            theme.background
            switch kind {
            case .panel:
                EmptyView()
            case .window:
                horizonGlow(height: 0.45, strength: 0.14)
            case .sidebar:
                (theme.isDark ? Color.black.opacity(0.18) : Color(hex: 0x6D3FD6).opacity(0.05))
                horizonGlow(height: 0.35, strength: 0.12)
            case .scene:
                GeometryReader { proxy in
                    let horizon = proxy.size.height * 0.68
                    let sun = min(proxy.size.width * 0.4, proxy.size.height * 0.8)
                    ZStack(alignment: .topLeading) {
                        Stars().opacity(theme.isDark ? 1 : 0.35)
                        horizonGlow(height: 0.5, strength: 0.22)
                        StripedSun()
                            .frame(width: sun, height: sun)
                            .position(x: proxy.size.width * 0.58, y: horizon - sun * 0.14)
                            .mask(alignment: .top) {
                                Rectangle().frame(height: horizon)
                            }
                            .opacity(theme.isDark ? 0.9 : 0.75)
                        if theme.showsGrid {
                            PerspectiveGrid()
                                .frame(height: proxy.size.height - horizon)
                                .offset(y: horizon)
                        }
                        Rectangle().fill(theme.horizon).frame(height: 2).offset(y: horizon)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// A magenta wash rising from the bottom edge, `height` of the way up.
    private func horizonGlow(height: CGFloat, strength: Double) -> some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 1 - height),
                .init(color: theme.magenta.opacity(theme.isDark ? strength : strength * 0.6), location: 1)
            ],
            startPoint: .top, endPoint: .bottom)
    }
}

/// A floor of neon lines running to a vanishing point above it.
struct PerspectiveGrid: View {
    var lineWidth: CGFloat = 1
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, size in
            let color = theme.grid
            let vanishing = CGPoint(x: size.width / 2, y: -size.height * 1.4)
            let columns = 18
            for index in 0...columns {
                let x = size.width * (CGFloat(index) / CGFloat(columns)) * 2.2 - size.width * 0.6
                var path = Path()
                path.move(to: CGPoint(x: x, y: size.height))
                let t = size.height / (size.height - vanishing.y)
                path.addLine(to: CGPoint(x: x + (vanishing.x - x) * t, y: 0))
                context.stroke(path, with: .color(color), lineWidth: lineWidth)
            }
            // Rows bunch up toward the horizon, as a floor does.
            var y: CGFloat = 0
            var step = size.height / 14
            while y < size.height {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(path, with: .color(color), lineWidth: lineWidth)
                y += step
                step *= 1.35
            }
        }
        .mask(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The synthwave sun: a sunset disc sliced by horizontal bands that widen toward its base.
struct StripedSun: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            var slices = Path()
            var y = size.height * 0.3
            var gap: CGFloat = size.height * 0.014
            while y < size.height {
                slices.addRect(CGRect(x: 0, y: y, width: size.width, height: gap))
                y += gap + size.height * 0.062
                gap *= 1.32
            }
            context.clipToLayer { layer in
                layer.fill(Path(ellipseIn: rect), with: .color(.black))
                layer.blendMode = .destinationOut
                layer.fill(slices, with: .color(.black))
            }
            context.fill(
                Path(rect),
                with: .linearGradient(
                    Gradient(colors: [Color(hex: 0xFFD23F), Color(hex: 0xFF9E3D), Color(hex: 0xFF3EA5)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        }
        .shadow(color: theme.glowsEnabled ? Color(hex: 0xFF3EA5).opacity(0.5) : .clear, radius: 30)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Fixed stars, so every launch draws the same sky.
struct Stars: View {
    @Environment(\.theme) private var theme
    private static let points: [(CGFloat, CGFloat, CGFloat)] = [
        (0.05, 0.42, 1.6), (0.22, 0.30, 1.1), (0.35, 0.08, 1.3), (0.62, 0.14, 1.0), (0.78, 0.06, 1.6),
        (0.9, 0.24, 1.2), (0.14, 0.46, 1.0), (0.86, 0.42, 1.1), (0.48, 0.22, 0.9), (0.7, 0.34, 0.9)
    ]

    var body: some View {
        Canvas { context, size in
            for (x, y, r) in Self.points {
                let rect = CGRect(x: x * size.width - r, y: y * size.height - r, width: r * 2, height: r * 2)
                context.fill(Path(ellipseIn: rect), with: .color(theme.text.opacity(0.7)))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A thin horizon line in the full gradient.
struct SunsetRule: View {
    var height: CGFloat = 2
    @Environment(\.theme) private var theme

    var body: some View {
        Rectangle()
            .fill(theme.horizon)
            .frame(height: height)
            .opacity(theme.isDark ? 0.9 : 0.75)
            .accessibilityHidden(true)
    }
}

// MARK: - Type

private struct RetroLabel: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight

    func body(content: Content) -> some View {
        content
            .scaledFont(size, weight: weight, design: .monospaced)
            .textCase(.uppercase)
            .tracking(size * 0.09)
    }
}

extension View {
    /// Chrome labels (titles, buttons, section headers): monospaced capitals with a little air.
    /// Answers and the question box stay in the system font, which reads better at length.
    func retroLabel(_ size: CGFloat = 11, weight: Font.Weight = .semibold) -> some View {
        modifier(RetroLabel(size: size, weight: weight))
    }

    /// A coloured halo, dropped under Increase Contrast.
    func neonGlow(_ color: Color, radius: CGFloat = 6, enabled: Bool = true) -> some View {
        modifier(NeonGlow(color: color, radius: radius, enabled: enabled))
    }
}

private struct NeonGlow: ViewModifier {
    let color: Color
    let radius: CGFloat
    let enabled: Bool
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content.shadow(color: enabled && theme.glowsEnabled ? color.opacity(0.55) : .clear, radius: radius)
    }
}

/// A Settings section title: monospaced capitals in magenta.
struct RetroSectionHeader: View {
    let title: String
    init(_ title: String) { self.title = title }
    @Environment(\.theme) private var theme

    var body: some View {
        Text(title)
            .retroLabel(10.5)
            .foregroundStyle(theme.magenta)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Buttons

/// The one action a screen most wants: the sunset gradient with dark capitals.
struct SunsetButtonStyle: ButtonStyle {
    var size: CGFloat = 11.5
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        SunsetButton(configuration: configuration, size: size, compact: compact)
    }

    private struct SunsetButton: View {
        let configuration: Configuration
        let size: CGFloat
        let compact: Bool
        @Environment(\.theme) private var theme
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            configuration.label
                .retroLabel(size, weight: .bold)
                .foregroundStyle(theme.onSunset)
                .padding(.horizontal, compact ? 8 : 12)
                .padding(.vertical, compact ? 4 : 6)
                .background(theme.sunset, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay {
                    if theme.highContrast {
                        RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.text, lineWidth: 1.5)
                    }
                }
                .brightness(configuration.isPressed ? -0.08 : (hovering ? 0.04 : 0))
                .neonGlow(Color(hex: 0xFF3EA5), radius: hovering ? 10 : 6)
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(RoundedRectangle(cornerRadius: 7))
                .onHover { hovering = $0 }
        }
    }
}

/// Secondary actions: an outline in cyan.
struct NeonButtonStyle: ButtonStyle {
    var size: CGFloat = 11.5
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        NeonButton(configuration: configuration, size: size, compact: compact)
    }

    private struct NeonButton: View {
        let configuration: Configuration
        let size: CGFloat
        let compact: Bool
        @Environment(\.theme) private var theme
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            configuration.label
                .retroLabel(size)
                .foregroundStyle(theme.cyan)
                .padding(.horizontal, compact ? 8 : 11)
                .padding(.vertical, compact ? 4 : 5)
                .background(
                    theme.cyan.opacity(configuration.isPressed ? 0.22 : (hovering ? 0.12 : 0.04)),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(theme.cyan.opacity(theme.highContrast ? 1 : 0.6), lineWidth: 1)
                }
                .neonGlow(theme.cyan, radius: 5, enabled: hovering)
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(RoundedRectangle(cornerRadius: 7))
                .onHover { hovering = $0 }
        }
    }
}

/// Presets and attachments: a magenta outline that lights up under the pointer.
struct NeonChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        NeonChip(configuration: configuration)
    }

    private struct NeonChip: View {
        let configuration: Configuration
        @Environment(\.theme) private var theme
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            configuration.label
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(NeonChipBackground(highlighted: hovering, pressed: configuration.isPressed))
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(RoundedRectangle(cornerRadius: 7))
                .onHover { hovering = $0 }
        }
    }
}

/// The chip shape on its own, for chips that are not buttons (attachments).
struct NeonChipBackground: View {
    var highlighted = false
    var pressed = false
    @Environment(\.theme) private var theme

    var body: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(pressed ? theme.magenta.opacity(0.3) : (highlighted ? theme.surfaceHover : theme.surface))
            .overlay {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(highlighted ? theme.magenta : theme.chipBorder, lineWidth: 1)
            }
            .neonGlow(theme.magenta, radius: 6, enabled: highlighted)
    }
}

// MARK: - List selection

extension View {
    /// Draws a list row's selection in the theme's colours instead of the system accent.
    /// The list keeps its own selection, so arrow keys, VoiceOver and drag-to-reorder still work;
    /// only the drawing changes.
    func retroRowSelection(_ selected: Bool) -> some View {
        modifier(RetroRowSelection(selected: selected))
    }
}

private struct RetroRowSelection: ViewModifier {
    let selected: Bool
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .foregroundStyle(theme.text)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(theme.surfaceHover)
                        .overlay {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(theme.magenta.opacity(theme.highContrast ? 1 : 0.35), lineWidth: 1)
                        }
                        .overlay(alignment: .leading) {
                            Capsule().fill(theme.cyan).frame(width: 2.5).padding(.vertical, 6)
                                .neonGlow(theme.cyan, radius: 3)
                        }
                        .padding(.horizontal, -8)
                        .padding(.vertical, -3)
                }
            }
            .background(TableHighlightRemover())
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Turns off the system selection drawing of the table that hosts this row. SwiftUI's
/// macOS lists draw selection in the system accent colour whatever the tint, so the
/// theme draws its own instead (`retroRowSelection`).
private struct TableHighlightRemover: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Finder() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class Finder: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            var view = superview
            while let current = view, !(current is NSTableView) { view = current.superview }
            if let table = view as? NSTableView, table.selectionHighlightStyle != .none {
                table.selectionHighlightStyle = .none
            }
        }
    }
}
