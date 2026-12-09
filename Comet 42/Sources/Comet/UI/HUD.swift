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
    /// The reader's text size, as in the panel.
    var scale: CGFloat = 1
    @ObservationIgnored var onCancel: (() -> Void)?
}

/// A small pill near the bottom of the screen: progress for a direct preset, or a short report.
final class HUDController {
    /// Reads the reader's text size each time the HUD appears.
    var textScale: () -> Double = { 1 }
    private let state = HUDState()
    private lazy var panel: NSPanel = makePanel()
    private var hideTask: Task<Void, Never>?

    func progress(_ message: String, onCancel: @escaping () -> Void) {
        state.message = message
        state.tone = .neutral
        state.isProgress = true
        state.onCancel = onCancel
        present(autoHide: false)
        Self.announce(message)
    }

    func show(_ message: String, tone: HUDState.Tone = .neutral) {
        state.message = message
        state.tone = tone
        state.isProgress = false
        state.onCancel = nil
        // Errors stay long enough to read a sentence or two.
        present(autoHide: true, seconds: tone == .danger ? 4 + Double(message.count) / 25 : 1.6)
        Self.announce(message)
    }

    /// VoiceOver users can't see the slip appear, so it is said out loud.
    private static func announce(_ message: String) {
        AccessibilityNotification.Announcement(message).post()
    }

    func hide() {
        hideTask?.cancel()
        panel.orderOut(nil)
    }

    private func present(autoHide: Bool, seconds: Double = 1.6) {
        hideTask?.cancel()
        state.scale = CGFloat(textScale())
        panel.contentView?.layoutSubtreeIfNeeded()
        let size = panel.contentView?.fittingSize ?? NSSize(width: 260, height: 44)
        let screen = NSScreen.main ?? NSScreen.screens.first
        if let frame = screen?.visibleFrame {
            panel.setFrame(
                NSRect(
                    x: frame.midX - size.width / 2, y: frame.minY + 80, width: size.width,
                    height: size.height), display: true)
        }
        panel.orderFrontRegardless()
        guard autoHide else { return }
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.panel.orderOut(nil)
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 260, height: 44),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        // The slip draws its own hard print shadow; a soft window shadow would double it.
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let host = NSHostingView(rootView: HUDView(state: state).themed())
        host.sizingOptions = [.intrinsicContentSize]
        panel.contentView = host
        return panel
    }
}

private struct HUDView: View {
    let state: HUDState
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            if state.isProgress {
                InkSpinner(size: 13)
            } else {
                Image(
                    systemName: state.tone == .danger
                        ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
                )
                .scaledFont(13, weight: .semibold)
                .foregroundStyle(state.tone == .danger ? theme.warning : theme.teal)
                .accessibilityHidden(true)
            }
            Text(state.message)
                .scaledFont(13, weight: .medium)
                .foregroundStyle(theme.text)
                .lineLimit(state.tone == .danger ? nil : 3)
                .frame(maxWidth: 420, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if state.isProgress, let onCancel = state.onCancel {
                Button("Cancel", action: onCancel)
                    .buttonStyle(InkButtonStyle(size: 10, compact: true))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        // A paper slip with a hard shadow, the panel's look in miniature.
        .background {
            ZStack {
                theme.background
                PaperGrain()
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(
                theme.highContrast ? theme.accent : theme.edge, lineWidth: theme.highContrast ? 1.5 : 1)
        }
        .printShadow(offset: 3)
        .padding(10)
        .environment(\.uiScale, state.scale)
    }
}
