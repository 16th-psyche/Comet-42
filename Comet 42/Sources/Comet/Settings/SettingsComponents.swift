import AppKit
import SwiftUI

// Building blocks shared by Settings and onboarding.

/// Spacing every Settings page shares, so headers, sections and cards line up.
enum SettingsLayout {
    /// The page's left and right margin, for the header and every section.
    static let inset: CGFloat = 24
    /// Space between sections.
    static let sectionSpacing: CGFloat = 22
    /// Padding inside a card's rows.
    static let rowPadding = EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14)
}

/// A printed card on the page: a slightly different sheet with a fine ink outline. Each child
/// view is one row; the card pads every row and rules a line between them.
struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.theme) private var theme

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id { SettingsRule() }
                    row
                        .padding(SettingsLayout.rowPadding)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: shape)
        .overlay { shape.strokeBorder(theme.border, lineWidth: 1) }
    }
}

extension View {
    /// A card's sheet and outline without its row layout, for a card that lays out its own
    /// content (the preset list).
    func settingsCardChrome() -> some View { modifier(SettingsCardChrome()) }
}

private struct SettingsCardChrome: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        content
            .background(theme.surface, in: shape)
            .clipShape(shape)
            .overlay { shape.strokeBorder(theme.border, lineWidth: 1) }
    }
}

/// The hairline between rows and around panes: the theme's border ink, never a system divider.
struct SettingsRule: View {
    var vertical = false
    @Environment(\.theme) private var theme

    var body: some View {
        if vertical {
            Rectangle().fill(theme.border).frame(width: 1)
                .accessibilityHidden(true)
        } else {
            Rectangle().fill(theme.border).frame(height: 1)
                .accessibilityHidden(true)
        }
    }
}

/// A section of a Settings page: a typewriter header over a card of rows.
struct SettingsSection<Content: View, Accessory: View>: View {
    let title: String
    @ViewBuilder let accessory: Accessory
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) where Accessory == EmptyView {
        self.title = title
        self.accessory = EmptyView()
        self.content = content()
    }

    /// `accessory` sits at the trailing end of the header, such as a character count.
    init(_ title: String, @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content) {
        self.title = title
        self.accessory = accessory()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                RetroSectionHeader(title)
                Spacer(minLength: 8)
                accessory
            }
            .padding(.horizontal, 2)
            SettingsCard { content }
        }
    }
}

/// One row of a card: a title in the system font, an optional caption under it, and a control
/// held to the trailing edge.
struct SettingsRow<Trailing: View>: View {
    let title: String
    var caption: String?
    @ViewBuilder let trailing: Trailing
    @Environment(\.theme) private var theme

    init(_ title: String, caption: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.caption = caption
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            RowLabel(title: title, caption: caption)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
    }
}

/// A row's title and caption.
struct RowLabel: View {
    let title: String
    var caption: String?
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(theme.text)
            if let caption {
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A caption on a row of its own, for a note that belongs to the whole card.
struct SettingsNote: View {
    let text: String
    init(_ text: String) { self.text = text }
    @Environment(\.theme) private var theme

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A printed label tile: a square of coloured ink with the glyph knocked out in paper, and a
/// small hard shadow, like a sticker on a crate.
struct IconTile: View {
    enum Tone { case mustard, rust, teal }

    let symbol: String
    var tone: Tone = .mustard
    var size: CGFloat = 22
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
        shape
            .fill(ink)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(theme.paperTop)
            }
            .overlay {
                if theme.highContrast { shape.strokeBorder(theme.text, lineWidth: 1) }
            }
            .printShadow(offset: size >= 30 ? 2 : 1.5)
            .accessibilityHidden(true)
    }

    private var ink: Color {
        switch tone {
        case .mustard: return theme.mustardFill
        case .rust: return theme.accent
        case .teal: return theme.teal
        }
    }
}

/// A switch with a second line explaining what it does, the switch held to the trailing edge.
struct DescribedToggle: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(title, caption: detail) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .accessibilityHint(detail ?? "")
        }
    }
}

/// The face of a themed drop-down: the current value in the system font and a chevron, on a
/// paper tag. Put it inside a `PaperMenu`.
struct MenuTrigger: View {
    let title: String
    var minWidth: CGFloat = 0
    @State private var hovering = false
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .foregroundStyle(theme.text)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(theme.textSecondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 10)
        .frame(minWidth: minWidth, minHeight: 24)
        .fixedSize(horizontal: minWidth == 0, vertical: false)
        .background(TagBackground(highlighted: hovering && isEnabled))
        .opacity(isEnabled ? 1 : 0.45)
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
        .onHover { hovering = $0 }
    }
}

/// A row of chip segments that picks one value, in place of the system segmented control.
struct ChipSegments<Value: Hashable>: View {
    let name: String
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let selected = option.value == selection
                let shape = RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                Button {
                    selection = option.value
                } label: {
                    Text(option.title)
                        .font(.callout)
                        .foregroundStyle(theme.text)
                        .padding(.horizontal, 12)
                        .frame(minWidth: 52, minHeight: 26)
                        .background(shape.fill(selected ? theme.surfaceHover : theme.paperTop))
                        .overlay {
                            shape.strokeBorder(
                                selected ? theme.accent : theme.chipBorder, lineWidth: selected ? 1.5 : 1)
                        }
                        .contentShape(shape)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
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
                    .foregroundStyle(theme.teal)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(theme.well))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.Radius.control)
                            .strokeBorder(theme.teal.opacity(theme.highContrast ? 1 : 0.45)))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct ShortcutTip: View {
    let keys: [String]
    let text: String
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 16) {
            Text(text).foregroundStyle(theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            KeyCaps(keys: keys)
        }
        .accessibilityElement(children: .combine)
    }
}

struct StatusBadge: View {
    let text: String
    let color: Color
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).retroLabel(10.5, weight: .bold).foregroundStyle(color)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(theme.highContrast ? Color.clear : color.opacity(0.12), in: Capsule())
        .overlay {
            Capsule().strokeBorder(theme.highContrast ? color : color.opacity(0.5), lineWidth: 1)
        }
        .fixedSize()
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
                    Image(systemName: "record.circle").foregroundStyle(theme.accent)
                    Text("Press a shortcut…")
                } else {
                    Text(chord?.displayString ?? placeholder)
                        .font(.system(.body, design: .monospaced).weight(.semibold))
                }
            }
            .frame(minWidth: 130)
        }
        .buttonStyle(InkButtonStyle(size: 12))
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

/// One AI tool's state: version, where it lives, and the command that fixes it when it isn't ready.
/// A row of a `SettingsCard`; it draws no card of its own.
struct ToolCard: View {
    let backend: AIBackend
    let status: BackendStatus
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                IconTile(
                    symbol: backend == .claude ? "sparkle" : "chevron.left.forwardslash.chevron.right",
                    tone: backend == .claude ? .mustard : .teal, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(backend.title + " CLI").font(.headline).foregroundStyle(theme.text)
                    Text(status.version ?? "—").font(.caption).foregroundStyle(theme.textSecondary)
                }
                Spacer()
                if status.phase == .checking {
                    InkSpinner()
                }
                StatusBadge(text: badgeText, color: color)
            }
            if case .failed(let message) = status.phase {
                ErrorLabel(message, size: 12)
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
                        .foregroundStyle(theme.isDark ? theme.teal : theme.text)
                        .textSelection(.enabled)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(theme.well, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
                        .overlay {
                            RoundedRectangle(cornerRadius: Theme.Radius.control).strokeBorder(theme.chipBorder)
                        }
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                    } label: {
                        Text("Copy").frame(minHeight: 16)
                    }
                    .buttonStyle(InkButtonStyle(size: 10, compact: true))
                    .help("Copy the command")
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
        case .ready: return theme.teal
        case .checking, .idle: return theme.textSecondary
        case .signInRequired, .notInstalled, .failed: return theme.warning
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
