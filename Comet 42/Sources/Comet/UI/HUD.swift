import AppKit
import SwiftUI

@Observable
final class HUDState {
    enum Tone {
        case neutral
        case danger
    }

    var message = ""
    var tone = Tone.neutral
    var isProgress = false
    /// When the current work began, for the elapsed time on a long run.
    var startedAt = Date()
    /// The reader's text size, as in the panel.
    var scale: CGFloat = 1
    @ObservationIgnored var onCancel: (() -> Void)?
    @ObservationIgnored var onHover: (Bool) -> Void = { _ in }
    @ObservationIgnored var onDismiss: () -> Void = {}
}

/// A paper slip near the bottom of the screen the reader is working on: progress for a direct
/// preset, then a short report. It slides in, resizes in place when the work finishes, stays as
/// long as its message takes to read (longer while the pointer rests on it) and slides out.
final class HUDController {
    /// Reads the reader's text size each time the slip appears.
    var textScale: () -> Double = { 1 }
    private let state = HUDState()
    private lazy var panel: NSPanel = makePanel()
    private var hideTask: Task<Void, Never>?
    /// The current auto-hide delay, so hovering can restart it.
    private var hideDelay: Double?
    private var hovering = false
    /// Bumped on every change, so a slide-out that finishes late can't hide a newer message.
    private var generation = 0
    private var isShown = false

    /// The bottom of the slip sits this far above the bottom of the visible screen (the Dock).
    private static let lift: CGFloat = 56
    /// How far it travels as it slides in and out.
    private static let travel: CGFloat = 10

    var windowNumber: Int { panel.windowNumber }

    func progress(_ message: String, onCancel: @escaping () -> Void) {
        if !state.isProgress || !isShown { state.startedAt = Date() }
        update(message: message, tone: .neutral, isProgress: true, onCancel: onCancel)
        present(hideAfter: nil)
        Self.announce(message)
    }

    func show(_ message: String, tone: HUDState.Tone = .neutral) {
        update(message: message, tone: tone, isProgress: false, onCancel: nil)
        present(hideAfter: Self.readingTime(message, tone: tone))
        Self.announce(message)
    }

    func hide() {
        hideTask?.cancel()
        hideDelay = nil
        slideOut()
    }

    /// Long enough to read the message, not so long that a "Copied" lingers.
    private static func readingTime(_ message: String, tone: HUDState.Tone) -> Double {
        let words = Double(message.split(whereSeparator: \.isWhitespace).count)
        switch tone {
        case .neutral: return min(max(1.2 + words * 0.3, 1.8), 5)
        case .danger: return min(max(2.5 + words * 0.35, 4.5), 12)
        }
    }

    /// VoiceOver users can't see the slip appear, so it is said out loud.
    private static func announce(_ message: String) {
        AccessibilityNotification.Announcement(message).post()
    }

    private func update(message: String, tone: HUDState.Tone, isProgress: Bool, onCancel: (() -> Void)?) {
        generation += 1
        hideTask?.cancel()
        state.scale = CGFloat(textScale())
        state.onCancel = onCancel
        // The words swap at once (a cross-fade would print old and new over each other while the
        // slip resizes); only the mark animates, and the window eases to its new size.
        state.message = message
        state.tone = tone
        state.isProgress = isProgress
    }

    private func present(hideAfter seconds: Double?) {
        hideDelay = seconds
        if isShown {
            // Already up (or still fading out): stay, and let the host resize it in place.
            panel.animator().alphaValue = 1
            contentDidResize()
        } else {
            slideIn()
        }
        scheduleHide()
    }

    private func scheduleHide() {
        hideTask?.cancel()
        guard let seconds = hideDelay, !hovering else { return }
        let expected = generation
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, self.generation == expected else { return }
            self.slideOut()
        }
    }

    // MARK: Placement

    /// The screen under the pointer: where the reader is working, on any display.
    private var screen: NSScreen? {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    /// Centred, its bottom edge held at the same height whatever its size.
    private func restingFrame(for size: NSSize) -> NSRect {
        guard let visible = screen?.visibleFrame else { return NSRect(origin: .zero, size: size) }
        return NSRect(
            x: (visible.midX - size.width / 2).rounded(), y: visible.minY + Self.lift,
            width: size.width, height: size.height)
    }

    private var contentSize: NSSize {
        panel.contentView?.layoutSubtreeIfNeeded()
        return panel.contentView?.fittingSize ?? NSSize(width: 260, height: 64)
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    // MARK: Motion

    private func slideIn() {
        isShown = true
        let expected = generation
        // Measure after SwiftUI has laid out the new message, so it appears at its own size.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isShown, self.generation == expected else { return }
            self.animateIn()
        }
    }

    private func animateIn() {
        let target = restingFrame(for: contentSize)
        let start = reduceMotion ? target : target.offsetBy(dx: 0, dy: -Self.travel)
        panel.setFrame(start, display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 1
        }
    }

    private func slideOut() {
        guard isShown else { return }
        isShown = false
        let expected = generation
        let end = reduceMotion ? panel.frame : panel.frame.offsetBy(dx: 0, dy: -Self.travel / 2)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(end, display: true)
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                // A new message arrived while it faded: it is already sliding back in.
                guard let self, self.generation == expected, !self.isShown else { return }
                self.panel.orderOut(nil)
            }
        }
    }

    /// The content changed size (a new message, the spinner becoming a check mark, the elapsed
    /// time appearing): grow or shrink around the same bottom centre.
    private func contentDidResize() {
        guard isShown else { return }
        let target = restingFrame(for: contentSize)
        guard target != panel.frame else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = reduceMotion ? 0 : 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(target, display: true)
        }
    }

    private func pointer(inside: Bool) {
        hovering = inside
        if inside {
            hideTask?.cancel()
        } else if let delay = hideDelay {
            // A moment after the pointer leaves, not the whole wait again.
            hideDelay = min(delay, 1.5)
            scheduleHide()
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 260, height: 64),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        // The slip draws its own hard print shadow; a soft window shadow would double it.
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        state.onHover = { [weak self] in self?.pointer(inside: $0) }
        state.onDismiss = { [weak self] in self?.hide() }
        let host = HUDHostingView(rootView: AnyView(HUDView(state: state).themed()))
        host.sizingOptions = [.intrinsicContentSize]
        host.onResize = { [weak self] in self?.contentDidResize() }
        panel.contentView = host
        return panel
    }
}

/// Tells the controller when SwiftUI changes the slip's size, so the window follows it. Measuring
/// right after setting the text is too early: SwiftUI lays out the new text on its next pass.
private final class HUDHostingView: NSHostingView<AnyView> {
    var onResize: () -> Void = {}

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        DispatchQueue.main.async { [weak self] in self?.onResize() }
    }
}

private struct HUDView: View {
    let state: HUDState
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            mark
                .frame(width: 16 * state.scale, height: 16 * state.scale)
                .animation(.easeOut(duration: 0.2), value: state.isProgress)
            Text(state.message)
                .scaledFont(13, weight: .medium)
                .foregroundStyle(theme.text)
                // Progress is a preset name: one line. A report can wrap; an error says it all.
                .lineLimit(state.isProgress ? 1 : (state.tone == .danger ? 6 : 2))
                .truncationMode(.tail)
                .frame(maxWidth: 380 * state.scale, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if state.isProgress {
                Elapsed(since: state.startedAt)
                if let onCancel = state.onCancel {
                    Button("Cancel", action: onCancel)
                        .buttonStyle(InkButtonStyle(size: 10, compact: true))
                        .help("Stop this preset")
                }
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, state.isProgress ? 10 : 16)
        .padding(.vertical, 10)
        .frame(minWidth: 180 * state.scale, minHeight: 40 * state.scale, alignment: .leading)
        // A paper slip with a hard shadow, the panel's look in miniature.
        .background {
            ZStack {
                theme.background
                PaperGrain()
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        }
        .overlay(alignment: .leading) {
            // The tone as a printed bar too, not only as the colour of the mark.
            Rectangle()
                .fill(state.tone == .danger && !state.isProgress ? theme.warning : theme.teal)
                .frame(width: 3)
                .padding(.vertical, 8)
                .opacity(state.isProgress ? 0.6 : 1)
        }
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(
                theme.highContrast ? theme.accent : theme.edge, lineWidth: theme.highContrast ? 1.5 : 1)
        }
        .printShadow(offset: 3)
        .contentShape(Rectangle())
        .onHover { state.onHover($0) }
        .onTapGesture {
            // A finished report goes away on a click; work in progress keeps its Cancel button.
            if !state.isProgress { state.onDismiss() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(state.message)
        // Room for the print shadow, so the window never clips it.
        .padding(EdgeInsets(top: 4, leading: 4, bottom: 8, trailing: 8))
        .environment(\.uiScale, state.scale)
    }

    @ViewBuilder
    private var mark: some View {
        if state.isProgress {
            InkSpinner(size: 13)
                .transition(.opacity)
        } else {
            Image(systemName: state.tone == .danger ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .scaledFont(13, weight: .semibold)
                .foregroundStyle(state.tone == .danger ? theme.warning : theme.teal)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
                .accessibilityHidden(true)
        }
    }
}

/// How long a preset has been running, once it's long enough to wonder: "12s".
private struct Elapsed: View {
    let since: Date
    @Environment(\.theme) private var theme

    var body: some View {
        TimelineView(.periodic(from: since, by: 1)) { context in
            let seconds = Int(context.date.timeIntervalSince(since))
            if seconds >= 3 {
                // Typewriter face, but not the label capitals: "12s", not "12S".
                Text("\(seconds)s")
                    .scaledFont(named: "AmericanTypewriter", 11)
                    .monospacedDigit()
                    .foregroundStyle(theme.textSecondary)
                    .accessibilityLabel("\(seconds) seconds")
            }
        }
    }
}
