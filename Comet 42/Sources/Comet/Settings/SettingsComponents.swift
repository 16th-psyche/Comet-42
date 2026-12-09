import AppKit
import SwiftUI

// Building blocks shared by Settings and onboarding.

/// A neon sign of a tile: a dark (or pale, by day) square with a glowing rim and a lit glyph.
struct IconTile: View {
    enum Tone { case sunset, magenta, cyan }

    let symbol: String
    var tone: Tone = .sunset
    var size: CGFloat = 22
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        shape
            .fill(theme.isDark ? AnyShapeStyle(theme.background) : AnyShapeStyle(Color.white.opacity(0.7)))
            .frame(width: size, height: size)
            .overlay {
                shape.strokeBorder(
                    theme.highContrast ? AnyShapeStyle(theme.text) : AnyShapeStyle(theme.neonEdge),
                    lineWidth: size >= 30 ? 1.5 : 1)
            }
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(glyph)
                    .neonGlow(glowColour, radius: size * 0.12)
            }
            .accessibilityHidden(true)
    }

    private var glyph: AnyShapeStyle {
        switch tone {
        case .sunset: return theme.isDark ? AnyShapeStyle(theme.sunset) : AnyShapeStyle(theme.headline)
        case .magenta: return AnyShapeStyle(theme.magenta)
        case .cyan: return AnyShapeStyle(theme.cyan)
        }
    }

    private var glowColour: Color { tone == .cyan ? theme.cyan : theme.magenta }
}

/// A toggle with a second line explaining what it does.
struct DescribedToggle: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(theme.textSecondary)
            }
        }
    }
}

/// A shortcut written as key caps, the way macOS menus show them.
struct KeyCaps: View {
    let keys: [String]
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.cyan)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4).fill(theme.terminal))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4).strokeBorder(theme.cyan.opacity(theme.highContrast ? 1 : 0.45)))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct ShortcutTip: View {
    let keys: [String]
    let text: String

    var body: some View {
        LabeledContent {
            KeyCaps(keys: keys)
        } label: {
            Text(text)
        }
    }
}

struct StatusBadge: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
                .neonGlow(color, radius: 3)
            Text(text).retroLabel(9.5, weight: .bold).foregroundStyle(color)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(color.opacity(0.12), in: Capsule())
        .overlay { Capsule().strokeBorder(color.opacity(0.5), lineWidth: 1) }
        .accessibilityElement(children: .combine)
    }
}

/// Click, then press the new chord; every hotkey is paused while recording so any combo lands.
struct HotKeyRecorder: View {
    let chord: HotKeyChord?
    let hotKeys: HotKeyCenter
    var placeholder = "Record Shortcut"
    let onChange: (HotKeyChord) -> Void
    @State private var recording = false
    @State private var monitor: Any?
    @Environment(\.theme) private var theme

    var body: some View {
        Button {
            recording ? stop() : start()
        } label: {
            HStack(spacing: 6) {
                if recording {
                    Image(systemName: "record.circle").foregroundStyle(theme.magenta)
                    Text("Press a shortcut…")
                } else {
                    Text(chord?.displayString ?? placeholder)
                        .font(.system(.body, design: .monospaced).weight(.semibold))
                }
            }
            .frame(minWidth: 130)
        }
        .buttonStyle(NeonButtonStyle(size: 12))
        .help(recording ? "Press the new shortcut, or Esc to cancel" : "Click to record a new shortcut")
        .accessibilityLabel(
            recording ? "Recording shortcut" : chord.map { "Shortcut \($0.displayString)" } ?? placeholder)
        .accessibilityHint("Activate, then press the new key combination")
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        hotKeys.isPaused = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {  // Escape cancels.
                stop()
                return nil
            }
            guard let chord = HotKeyChord(event: event) else { return nil }
            stop()
            onChange(chord)
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        hotKeys.isPaused = false
    }
}

struct ToolCard: View {
    let backend: AIBackend
    let status: BackendStatus
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                IconTile(
                    symbol: backend == .claude ? "sparkle" : "chevron.left.forwardslash.chevron.right",
                    tone: backend == .claude ? .sunset : .cyan, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(backend.title + " CLI").font(.headline)
                    Text(status.version ?? "—").font(.caption).foregroundStyle(theme.textSecondary)
                }
                Spacer()
                if status.phase == .checking {
                    ProgressView().controlSize(.small)
                }
                StatusBadge(text: badgeText, color: color)
            }
            if let path = status.executable?.path {
                Text(path)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .textSelection(.enabled)
            }
            if let command = fixCommand {
                HStack {
                    Text(command)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(theme.isDark ? theme.cyan : theme.text)
                        .textSelection(.enabled)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(theme.terminal, in: RoundedRectangle(cornerRadius: 6))
                        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(theme.border) }
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                    }
                    .buttonStyle(NeonButtonStyle(size: 10, compact: true))
                    .accessibilityLabel("Copy command: \(command)")
                    Spacer()
                }
                Text(status.phase == .notInstalled
                    ? "Run this in Terminal to install, then Check Again."
                    : "Run this in Terminal to sign in, then Check Again.")
                    .font(.caption).foregroundStyle(theme.textSecondary)
            } else if status.isReady, !status.models.isEmpty {
                Text("\(status.models.count) models available")
                    .font(.caption).foregroundStyle(theme.textSecondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var badgeText: String {
        switch status.phase {
        case .ready: return "Ready"
        case .checking, .idle: return "Checking"
        case .signInRequired: return "Signed out"
        case .notInstalled: return "Not installed"
        case .failed: return "Problem"
        }
    }

    private var color: Color {
        switch status.phase {
        case .ready: return theme.cyan
        case .checking, .idle: return theme.textSecondary
        case .signInRequired: return theme.warning
        case .notInstalled, .failed: return theme.magenta
        }
    }

    private var fixCommand: String? {
        switch status.phase {
        case .notInstalled: return backend.installHint
        case .signInRequired: return backend.signInCommand
        default: return nil
        }
    }
}
