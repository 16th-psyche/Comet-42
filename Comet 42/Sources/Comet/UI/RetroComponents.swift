import AppKit
import CoreImage
import SwiftUI

// The vintage-print building blocks every window shares: grained paper, the 70s stripe,
// halftone, typewriter labels, rubber stamps and paper tags. Colours come from `Theme`.

// MARK: - Paper

/// The paper behind a window or the panel.
struct RetroBackground: View {
    enum Kind {
        /// The floating panel: plain paper; the footer draws its own halftone band.
        case panel
        /// Settings and the welcome steps: paper with a halftone wash along the bottom.
        case window
        /// The Settings sidebar: a slightly darker sheet than the pages beside it.
        case sidebar
        /// The welcome page's hero: a banded sun over a halftone field, on the 70s stripe.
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
                if theme.printEffects {
                    VStack {
                        Spacer()
                        HalftoneField(color: theme.text.opacity(theme.isDark ? 0.07 : 0.08))
                            .frame(height: 120)
                    }
                }
            case .sidebar:
                theme.floor
            case .scene:
                GeometryReader { proxy in
                    let horizon = proxy.size.height * 0.7
                    let sun = min(proxy.size.width * 0.42, proxy.size.height * 0.95)
                    ZStack(alignment: .topLeading) {
                        StripedSun()
                            .frame(width: sun, height: sun)
                            .position(x: proxy.size.width * 0.58, y: horizon - sun * 0.08)
                            .mask(alignment: .top) { Rectangle().frame(height: horizon) }
                        if theme.printEffects {
                            HalftoneField(color: theme.accent.opacity(theme.isDark ? 0.35 : 0.3), rising: true)
                                .frame(height: proxy.size.height - horizon - 12)
                                .offset(y: horizon + 12)
                        }
                        StripeRule(height: 9).offset(y: horizon)
                    }
                }
            }
            if theme.printEffects { PaperGrain() }
        }
        .accessibilityHidden(true)
    }
}

/// Paper grain: fine speckle plus a softer mottle, drawn from one noise tile made at launch.
struct PaperGrain: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            if let tile = PaperTexture.tile {
                Image(nsImage: tile)
                    .resizable(resizingMode: .tile)
                    .opacity(theme.isDark ? 0.10 : 0.16)
                    .blendMode(theme.isDark ? .screen : .multiply)
            }
            // A soft vignette, as if the sheet were lit from the middle.
            RadialGradient(
                colors: [.clear, (theme.isDark ? Color.black : Color(hex: 0x5A4426)).opacity(theme.isDark ? 0.28 : 0.10)],
                center: .center, startRadius: 120, endRadius: 900)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The noise tile behind `PaperGrain`, made once with Core Image so the app ships no images.
enum PaperTexture {
    static let tile: NSImage? = make(side: 256)

    private static func make(side: Int) -> NSImage? {
        let extent = CGRect(x: 0, y: 0, width: side, height: side)
        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage?.cropped(to: extent) else { return nil }
        // Grey speckle: take one channel, flatten its contrast so the grain stays quiet.
        let speckle = noise.applyingFilter(
            "CIColorMatrix",
            parameters: [
                "inputRVector": CIVector(x: 0.5, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0.5, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0.5, y: 0, z: 0, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: 0.25, y: 0.25, z: 0.25, w: 0)
            ])
        // A mottle from the same noise, blurred, so the sheet isn't perfectly even.
        let mottle = speckle.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 6])
            .cropped(to: extent)
        let combined = speckle.applyingFilter(
            "CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: mottle])
        let context = CIContext(options: [.workingColorSpace: NSNull()])
        guard let image = context.createCGImage(combined, from: extent) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: side / 2, height: side / 2))
    }
}

/// A field of halftone dots that grow toward one edge, like a printed gradient.
struct HalftoneField: View {
    var color: Color
    /// Dots grow toward the top instead of the bottom.
    var rising = false
    var spacing: CGFloat = 7

    var body: some View {
        Canvas { context, size in
            let rows = Int(size.height / spacing) + 1
            let columns = Int(size.width / spacing) + 1
            for row in 0...rows {
                let y = CGFloat(row) * spacing
                let t = size.height > 0 ? y / size.height : 0
                let weight = rising ? 1 - t : t
                let radius = spacing * 0.42 * max(0, min(1, weight))
                guard radius > 0.35 else { continue }
                let shift = row.isMultiple(of: 2) ? 0 : spacing / 2
                for column in 0...columns {
                    let x = CGFloat(column) * spacing + shift
                    context.fill(
                        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                        with: .color(color))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The poster sun: flat bands of mustard, orange and rust, sliced by stripes that widen toward
/// its base.
struct StripedSun: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            var slices = Path()
            var y = size.height * 0.36
            var gap: CGFloat = size.height * 0.018
            while y < size.height {
                slices.addRect(CGRect(x: 0, y: y, width: size.width, height: gap))
                y += gap + size.height * 0.07
                gap *= 1.3
            }
            context.clipToLayer { layer in
                layer.fill(Path(ellipseIn: rect), with: .color(.black))
                layer.blendMode = .destinationOut
                layer.fill(slices, with: .color(.black))
            }
            // Flat inks, not a gradient: a print has only the colours it was inked with.
            // The bands sit where the horizon leaves most of the disc showing.
            let edges: [CGFloat] = [0, 0.3, 0.46, 1]
            for (index, colour) in theme.stripeColours.enumerated() {
                let band = CGRect(
                    x: 0, y: size.height * edges[index], width: size.width,
                    height: size.height * (edges[index + 1] - edges[index]) + 1)
                context.fill(Path(band), with: .color(colour))
            }
        }
        .opacity(theme.isDark ? 0.92 : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The 70s stripe: three bands of mustard, orange and rust.
struct StripeRule: View {
    var height: CGFloat = 3
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: height >= 4 ? max(1, height / 8) : 0) {
            ForEach(Array(theme.stripeColours.enumerated()), id: \.offset) { _, colour in
                Rectangle().fill(colour)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: - Type

private struct RetroLabel: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight

    func body(content: Content) -> some View {
        content
            .scaledFont(named: Self.face(for: weight), size * 1.12)
            .textCase(.uppercase)
            .tracking(size * 0.07)
    }

    /// The condensed cut: typewriter character in the width of the old monospaced labels, so
    /// button rows keep their words instead of falling back to icons.
    static func face(for weight: Font.Weight) -> String {
        switch weight {
        case .bold, .heavy, .black, .semibold: return "AmericanTypewriter-CondensedBold"
        default: return "AmericanTypewriter-Condensed"
        }
    }
}

private struct RetroTitle: ViewModifier {
    let size: CGFloat
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .scaledFont(named: "Futura-CondensedExtraBold", size)
            .textCase(.uppercase)
            .tracking(size * 0.03)
            .foregroundStyle(theme.title)
            .printShadow(theme.teal.opacity(0.75), offset: max(1, size / 14))
    }
}

extension View {
    /// Chrome labels (buttons, chips, hints, section headers): typewriter capitals with a little
    /// air. Answers and the question box stay in the system font, which reads better at length.
    func retroLabel(_ size: CGFloat = 11, weight: Font.Weight = .semibold) -> some View {
        modifier(RetroLabel(size: size, weight: weight))
    }

    /// Titles and the wordmark: condensed poster capitals in rust, slightly misregistered.
    func retroTitle(_ size: CGFloat) -> some View {
        modifier(RetroTitle(size: size))
    }

    /// A hard, unblurred offset: a second ink printed a little off, or a stamp's shadow.
    /// Dropped under Increase Contrast.
    func printShadow(_ color: Color? = nil, offset: CGFloat = 2, enabled: Bool = true) -> some View {
        modifier(PrintShadow(color: color, offset: offset, enabled: enabled))
    }
}

private struct PrintShadow: ViewModifier {
    let color: Color?
    let offset: CGFloat
    let enabled: Bool
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let on = enabled && theme.printEffects
        content.shadow(color: on ? (color ?? theme.shadowInk) : .clear, radius: 0, x: on ? offset : 0, y: on ? offset : 0)
    }
}

/// A Settings section title: typewriter capitals in rust.
struct RetroSectionHeader: View {
    let title: String
    init(_ title: String) { self.title = title }
    @Environment(\.theme) private var theme

    var body: some View {
        Text(title)
            .retroLabel(10.5, weight: .bold)
            .foregroundStyle(theme.accent)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Buttons

/// The block of shadow under a stamp or a lifted tag: offset down and right, no blur.
private struct OffsetBlock: View {
    let offset: CGFloat
    let radius: CGFloat
    @Environment(\.theme) private var theme

    var body: some View {
        if theme.printEffects && offset > 0 {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(theme.shadowInk)
                .offset(x: offset, y: offset)
        }
    }
}

/// The one action a screen most wants: a rust rubber stamp with a hard shadow; it presses down.
struct StampButtonStyle: ButtonStyle {
    var size: CGFloat = 11.5
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        Stamp(configuration: configuration, size: size, compact: compact)
    }

    private struct Stamp: View {
        let configuration: Configuration
        let size: CGFloat
        let compact: Bool
        @Environment(\.theme) private var theme
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            let pressed = configuration.isPressed
            let lift: CGFloat = pressed ? 0.5 : (hovering ? 3 : 2)
            configuration.label
                .retroLabel(size, weight: .bold)
                .foregroundStyle(theme.onAccent)
                .padding(.horizontal, compact ? 8 : 12)
                .padding(.vertical, compact ? 4 : 6)
                .background(theme.accent, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(theme.highContrast ? theme.text : theme.shadowInk.opacity(0.5), lineWidth: theme.highContrast ? 1.5 : 1)
                }
                .offset(x: 2 - lift, y: 2 - lift)
                .background(OffsetBlock(offset: 2, radius: 4))
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(RoundedRectangle(cornerRadius: 4))
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.08), value: pressed)
        }
    }
}

/// Secondary actions: an ink outline on the paper that lifts onto a shadow under the pointer.
struct InkButtonStyle: ButtonStyle {
    var size: CGFloat = 11.5
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        InkButton(configuration: configuration, size: size, compact: compact)
    }

    private struct InkButton: View {
        let configuration: Configuration
        let size: CGFloat
        let compact: Bool
        @Environment(\.theme) private var theme
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            let raised = hovering && isEnabled && !configuration.isPressed
            configuration.label
                .retroLabel(size)
                .foregroundStyle(theme.text)
                .padding(.horizontal, compact ? 8 : 11)
                .padding(.vertical, compact ? 4 : 5)
                .background(
                    configuration.isPressed ? theme.surfaceHover : theme.paperTop,
                    in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(theme.text.opacity(theme.highContrast ? 1 : 0.55), lineWidth: 1.25)
                }
                .offset(x: raised ? -1 : 0, y: raised ? -1 : 0)
                .background(OffsetBlock(offset: raised ? 1.5 : 0, radius: 4))
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(RoundedRectangle(cornerRadius: 4))
                .onHover { hovering = $0 }
        }
    }
}

/// Presets and attachments: paper tags that lift onto a shadow under the pointer.
struct TagChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TagChip(configuration: configuration)
    }

    private struct TagChip: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            configuration.label
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(TagBackground(highlighted: hovering && isEnabled, pressed: configuration.isPressed))
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(RoundedRectangle(cornerRadius: 4))
                .onHover { hovering = $0 }
        }
    }
}

/// The tag shape on its own, for chips that are not buttons (attachments).
struct TagBackground: View {
    var highlighted = false
    var pressed = false
    @Environment(\.theme) private var theme

    var body: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(pressed ? theme.surfaceHover : theme.paperTop)
            .overlay {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(highlighted ? theme.surfaceHover : theme.surface)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(highlighted ? theme.accent : theme.chipBorder, lineWidth: 1)
            }
            .background(OffsetBlock(offset: highlighted && !pressed ? 2 : 0, radius: 4))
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
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(theme.surfaceHover)
                        .overlay {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .strokeBorder(theme.accent.opacity(theme.highContrast ? 1 : 0.45), lineWidth: 1)
                        }
                        .overlay(alignment: .leading) {
                            Rectangle().fill(theme.accent).frame(width: 3).padding(.vertical, 5)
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
