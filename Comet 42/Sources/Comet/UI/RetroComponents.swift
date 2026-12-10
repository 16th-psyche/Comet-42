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
            PaperGrain()
        }
        .accessibilityHidden(true)
    }
}

/// Paper grain: fine speckle plus a softer mottle, drawn from one noise tile made at launch.
struct PaperGrain: View {
    @Environment(\.theme) private var theme

    var body: some View {
        // Increase Contrast prints on smooth paper.
        if theme.printEffects {
            ZStack {
                if let tile = PaperTexture.tile {
                    Image(nsImage: tile)
                        .resizable(resizingMode: .tile)
                        .opacity(theme.isDark ? 0.10 : 0.08)
                        .blendMode(theme.isDark ? .screen : .multiply)
                }
                // A soft vignette, as if the sheet were lit from the middle.
                RadialGradient(
                    colors: [.clear, theme.vignetteInk], center: .center, startRadius: 120, endRadius: 900)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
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
            // Every dot goes into one path, filled once: thousands of separate fills are slow.
            var dots = Path()
            for row in 0...rows {
                let y = CGFloat(row) * spacing
                let t = size.height > 0 ? y / size.height : 0
                let weight = rising ? 1 - t : t
                let radius = spacing * 0.42 * max(0, min(1, weight))
                guard radius > 0.35 else { continue }
                let shift = row.isMultiple(of: 2) ? 0 : spacing / 2
                for column in 0...columns {
                    let x = CGFloat(column) * spacing + shift
                    dots.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                }
            }
            context.fill(dots, with: .color(color))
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
    @Environment(\.uiScale) private var scale

    func body(content: Content) -> some View {
        content
            .scaledFont(named: Self.face(for: weight), size)
            .textCase(.uppercase)
            .tracking(size * scale * 0.07)
    }

    /// Futura, the titles' family: open geometric capitals that stay legible at label sizes and
    /// still read as a 1970s poster. Medium carries almost every label; Bold is kept for the few
    /// that ask for emphasis. Futura's round capitals need a little more tracking in all-caps.
    static func face(for weight: Font.Weight) -> String {
        switch weight {
        case .bold, .heavy, .black: return "Futura-Bold"
        default: return "Futura-Medium"
        }
    }
}

private struct RetroTitle: ViewModifier {
    let size: CGFloat
    @Environment(\.theme) private var theme
    @Environment(\.uiScale) private var scale

    func body(content: Content) -> some View {
        content
            .scaledFont(named: "Futura-CondensedExtraBold", size)
            .textCase(.uppercase)
            .tracking(size * scale * 0.05)
            .foregroundStyle(theme.title)
    }
}

extension View {
    /// Chrome labels (buttons, chips, hints, section headers): typewriter capitals with a little
    /// air. Answers and the question box stay in the system font, which reads better at length.
    func retroLabel(_ size: CGFloat = 11, weight: Font.Weight = .semibold) -> some View {
        modifier(RetroLabel(size: size, weight: weight))
    }

    /// Titles and the wordmark: condensed poster capitals in solid rust.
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

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled && theme.printEffects {
            // Flatten first: without the compositing group SwiftUI shadows every child on its
            // own, so a tile's glyph or a slip's text would cast its own smudged copy.
            content.compositingGroup().shadow(color: color ?? theme.shadowInk, radius: 0, x: offset, y: offset)
        } else {
            content
        }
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
            let lift: CGFloat = pressed ? 0.5 : (hovering && isEnabled ? 3 : 2)
            configuration.label
                .retroLabel(size, weight: .bold)
                .foregroundStyle(theme.onAccent)
                .padding(.horizontal, compact ? 8 : 12)
                .padding(.vertical, compact ? 4 : 6)
                .background(theme.accent, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                        .strokeBorder(theme.highContrast ? theme.text : theme.shadowInk.opacity(0.5), lineWidth: theme.highContrast ? 1.5 : 1)
                }
                .offset(x: 2 - lift, y: 2 - lift)
                .background(OffsetBlock(offset: 2, radius: Theme.Radius.control))
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.08), value: lift)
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
                // Pressed: an accent wash over the paper, never see-through to what's behind.
                .background {
                    RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                        .fill(theme.paperTop)
                        .overlay {
                            if configuration.isPressed {
                                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                                    .fill(theme.surfaceHover)
                            }
                        }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                        .strokeBorder(theme.text.opacity(theme.highContrast ? 1 : 0.55), lineWidth: 1.25)
                }
                .offset(x: raised ? -1 : 0, y: raised ? -1 : 0)
                .background(OffsetBlock(offset: raised ? 1.5 : 0, radius: Theme.Radius.control))
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.08), value: raised)
        }
    }
}

/// Presets and attachments: paper tags that lift onto a shadow under the pointer.
struct TagChipStyle: ButtonStyle {
    /// A dashed outline: an offer, such as an image that could be attached, not a thing in hand.
    var dashed = false

    func makeBody(configuration: Configuration) -> some View {
        TagChip(configuration: configuration, dashed: dashed)
    }

    /// The padding every tag shares, so preset chips and attachment chips line up.
    static let padding = EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)

    private struct TagChip: View {
        let configuration: Configuration
        let dashed: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            let lifted = hovering && isEnabled && !configuration.isPressed
            configuration.label
                .padding(TagChipStyle.padding)
                .background(
                    TagBackground(highlighted: hovering && isEnabled, pressed: configuration.isPressed, dashed: dashed))
                .offset(x: lifted ? -1 : 0, y: lifted ? -1 : 0)
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.08), value: lifted)
        }
    }
}

/// The tag shape on its own, for chips that are not buttons (attachments).
struct TagBackground: View {
    var highlighted = false
    var pressed = false
    var dashed = false
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
        shape
            .fill(theme.paperTop)
            .overlay { shape.fill(highlighted || pressed ? theme.surfaceHover : theme.surface) }
            .overlay {
                shape.strokeBorder(
                    highlighted ? theme.accent : theme.chipBorder,
                    style: StrokeStyle(lineWidth: 1, dash: dashed && !highlighted ? [3, 2] : []))
            }
            .background(OffsetBlock(offset: highlighted && !pressed ? 2 : 0, radius: Theme.Radius.control))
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
                    RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                        .fill(theme.surfaceHover)
                        .overlay {
                            RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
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

// MARK: - Icon buttons

/// Small icon-only buttons (close, pin, attach, remove): an ink glyph that sits on a faint rust
/// wash under the pointer, with at least a 24pt square to hit. Give each one an
/// `.accessibilityLabel` and a `.help`.
struct IconButtonStyle: ButtonStyle {
    var size: CGFloat = 13
    var weight: Font.Weight = .medium
    /// The smallest side of the square that takes clicks and draws the hover wash.
    var hitSize: CGFloat = 24

    func makeBody(configuration: Configuration) -> some View {
        IconButton(configuration: configuration, size: size, weight: weight, hitSize: hitSize)
    }

    private struct IconButton: View {
        let configuration: Configuration
        let size: CGFloat
        let weight: Font.Weight
        let hitSize: CGFloat
        @Environment(\.theme) private var theme
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.uiScale) private var scale
        @State private var hovering = false

        var body: some View {
            let lit = hovering && isEnabled
            configuration.label
                .scaledFont(size, weight: weight)
                .foregroundStyle(lit ? theme.text : theme.textSecondary)
                .frame(minWidth: hitSize * scale, minHeight: hitSize * scale)
                .background {
                    RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                        .fill(lit ? theme.surfaceHover : .clear)
                }
                .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
                .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.08), value: lit)
        }
    }
}

// MARK: - Status

/// A spinner printed in teal: an arc that turns. Still under Reduce Motion.
struct InkSpinner: View {
    var size: CGFloat = 12
    @Environment(\.theme) private var theme
    @Environment(\.uiScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turning = false

    var body: some View {
        let side = size * scale
        Circle()
            .trim(from: 0.08, to: 0.78)
            .stroke(theme.teal, style: StrokeStyle(lineWidth: max(1.5, side / 7), lineCap: .round))
            .frame(width: side, height: side)
            .rotationEffect(.degrees(turning ? 360 : 0))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { turning = true }
            }
            .accessibilityHidden(true)
    }
}

/// Work in progress: "Reading selection…", "Thinking…". One look everywhere.
struct LoadingLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            InkSpinner()
            Text(text).retroLabel(10.5).foregroundStyle(theme.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
    }
}

/// Something went wrong: a mustard warning mark and the message in plain type, so it reads as
/// a sentence. One look everywhere.
struct ErrorLabel: View {
    let text: String
    var size: CGFloat = 12.5
    init(_ text: String, size: CGFloat = 12.5) {
        self.text = text
        self.size = size
    }
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill")
                .scaledFont(size - 1, weight: .semibold)
                .foregroundStyle(theme.warning)
                .accessibilityHidden(true)
            Text(text)
                .scaledFont(size)
                .foregroundStyle(theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Fields

extension View {
    /// A text field printed as a typeset well: plain field, inked outline.
    func paperField() -> some View { modifier(PaperField()) }
}

private struct PaperField: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .foregroundStyle(theme.text)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(theme.well, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .strokeBorder(theme.chipBorder, lineWidth: 1)
            }
    }
}

// MARK: - Pop-overs

extension View {
    /// A pop-over printed on the app's paper instead of the system glass. Use it for every
    /// pop-over: it carries the theme and the reader's text size into the pop-over, which has
    /// an environment of its own.
    func paperPopover<PopoverContent: View>(
        isPresented: Binding<Bool>, arrowEdge: Edge = .bottom,
        @ViewBuilder content: @escaping () -> PopoverContent
    ) -> some View {
        modifier(PaperPopoverPresenter(isPresented: isPresented, arrowEdge: arrowEdge, popover: content))
    }
}

private struct PaperPopoverPresenter<PopoverContent: View>: ViewModifier {
    @Binding var isPresented: Bool
    let arrowEdge: Edge
    let popover: () -> PopoverContent
    @Environment(\.theme) private var theme
    @Environment(\.uiScale) private var scale

    func body(content: Content) -> some View {
        content.popover(isPresented: $isPresented, arrowEdge: arrowEdge) {
            popover()
                .modifier(PaperSheet())
                .environment(\.theme, theme)
                .environment(\.uiScale, scale)
                .tint(theme.accent)
        }
    }
}

private struct PaperSheet: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .foregroundStyle(theme.text)
            .background {
                ZStack {
                    theme.background
                    PaperGrain()
                }
                // Past the pop-over's edges, under its arrow too.
                .padding(-20)
            }
            .background(PlainPopover(isDark: theme.isDark))
    }
}

/// Takes the frosted glass out of the pop-over that hosts this view. A pop-over is vibrant by
/// default, which washes every colour inside it towards grey; with a plain appearance and its
/// glass hidden, the paper and inks print as they do in the panel.
struct PlainPopover: NSViewRepresentable {
    let isDark: Bool

    func makeNSView(context: Context) -> Fixer { Fixer(isDark: isDark) }

    func updateNSView(_ nsView: Fixer, context: Context) {
        if nsView.isDark != isDark {
            nsView.isDark = isDark
            nsView.apply()
        }
    }

    final class Fixer: NSView {
        var isDark: Bool

        init(isDark: Bool) {
            self.isDark = isDark
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
            // AppKit can finish building the pop-over's frame after this view arrives.
            DispatchQueue.main.async { [weak self] in self?.apply() }
        }

        func apply() {
            guard let window else { return }
            window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
            guard let frame = window.contentView?.superview else { return }
            Self.hideGlass(in: frame)
        }

        /// The glass views AppKit may put behind a pop-over: the vibrant material, and the
        /// newer glass effect where the system has it.
        private static let glassClasses: [AnyClass] =
            [NSVisualEffectView.self] + (NSClassFromString("NSGlassEffectView").map { [$0] } ?? [])

        private static func hideGlass(in view: NSView) {
            for child in view.subviews {
                if glassClasses.contains(where: { child.isKind(of: $0) }) {
                    (child as? NSVisualEffectView)?.state = .inactive
                    child.isHidden = true
                } else {
                    hideGlass(in: child)
                }
            }
        }
    }
}
