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
    @ObservationIgnored var onCancel: (() -> Void)?
}

/// A small pill near the bottom of the screen: progress for a direct preset, or a short report.
final class HUDController {
    private let state = HUDState()
    private lazy var panel: NSPanel = makePanel()
    private var hideTask: Task<Void, Never>?

    func progress(_ message: String, onCancel: @escaping () -> Void) {
        state.message = message
        state.tone = .neutral
        state.isProgress = true
        state.onCancel = onCancel
        present(autoHide: false)
    }

    func show(_ message: String, tone: HUDState.Tone = .neutral) {
        state.message = message
        state.tone = tone
        state.isProgress = false
        state.onCancel = nil
        present(autoHide: true, seconds: tone == .danger ? 4 : 1.6)
    }

    func hide() {
        hideTask?.cancel()
        panel.orderOut(nil)
    }

    private func present(autoHide: Bool, seconds: Double = 1.6) {
        hideTask?.cancel()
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
        panel.hasShadow = true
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
        let accent = state.tone == .danger ? theme.warning : theme.teal
        HStack(spacing: 10) {
            if state.isProgress {
                ProgressView().controlSize(.small)
            } else {
                Image(
                    systemName: state.tone == .danger
                        ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
                )
                .foregroundStyle(accent)
            }
            Text(state.message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.text)
                .lineLimit(3)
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
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(
                theme.highContrast ? theme.accent : theme.edge, lineWidth: theme.highContrast ? 1.5 : 1)
        }
        .printShadow(offset: 3)
        .padding(10)
    }
}
