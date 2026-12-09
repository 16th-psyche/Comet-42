import AppKit
import SwiftUI

// Drop-down menus drawn in the theme. Native menus are drawn by AppKit in the system style
// whatever the app looks like, so the panel's menus are pop-overs of paper instead.

/// One row of a `PaperMenu`.
struct PaperMenuItem: Identifiable {
    enum Kind { case action, header, divider }

    let id: String
    var kind = Kind.action
    var title = ""
    var symbol: String?
    /// A shortcut shown at the trailing edge, such as "⌘1".
    var hint: String?
    var checked = false
    var enabled = true
    var action: () -> Void = {}

    static func action(
        _ title: String, symbol: String? = nil, hint: String? = nil, checked: Bool = false,
        enabled: Bool = true, id: String? = nil, perform: @escaping () -> Void
    ) -> PaperMenuItem {
        PaperMenuItem(
            id: id ?? "action-" + title, title: title, symbol: symbol, hint: hint, checked: checked,
            enabled: enabled, action: perform)
    }

    static func header(_ title: String) -> PaperMenuItem {
        PaperMenuItem(id: "header-" + title, kind: .header, title: title)
    }

    static func divider(_ id: String = "divider") -> PaperMenuItem {
        PaperMenuItem(id: id, kind: .divider)
    }
}

/// The demo's `--menu <id>`: opens one menu on launch, so its screenshot can be checked.
enum PaperMenuDemo {
    nonisolated(unsafe) static var open: String?
}

/// A button that opens a paper pop-over menu.
struct PaperMenu<Label: View>: View {
    /// Names the menu for the demo's `--menu`.
    let id: String
    let items: () -> [PaperMenuItem]
    @ViewBuilder let label: Label
    @State private var isOpen = false
    @Environment(\.theme) private var theme
    @Environment(\.uiScale) private var scale

    var body: some View {
        Button {
            isOpen.toggle()
        } label: {
            label
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            PaperMenuList(items: items()) { isOpen = false }
                .environment(\.theme, theme)
                .environment(\.uiScale, scale)
        }
        .onAppear {
            if PaperMenuDemo.open == id {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { isOpen = true }
            }
        }
    }
}

private struct PaperMenuList: View {
    let items: [PaperMenuItem]
    let close: () -> Void
    @State private var highlighted: Int?
    @FocusState private var focused: Bool
    @Environment(\.theme) private var theme

    private var choosable: [Int] {
        items.indices.filter { items[$0].kind == .action && items[$0].enabled }
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 1) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    row(item, index: index)
                }
            }
            .padding(6)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(minWidth: 240, maxHeight: 460)
        .fixedSize(horizontal: true, vertical: false)
        .background {
            ZStack {
                theme.background
                PaperGrain()
            }
            .padding(-20)
        }
        .foregroundStyle(theme.text)
        .background(PlainPopover(isDark: theme.isDark))
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.downArrow) { move(1); return .handled }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onKeyPress(.return) {
            if let highlighted { choose(highlighted) }
            return .handled
        }
        .onKeyPress(.escape) { close(); return .handled }
        .onAppear { focused = true }
    }

    @ViewBuilder
    private func row(_ item: PaperMenuItem, index: Int) -> some View {
        switch item.kind {
        case .header:
            Text(item.title)
                .retroLabel(9.5, weight: .bold)
                .foregroundStyle(theme.accent)
                .padding(.horizontal, 10)
                .padding(.top, index == 0 ? 4 : 10)
                .padding(.bottom, 3)
                .accessibilityAddTraits(.isHeader)
        case .divider:
            Rectangle().fill(theme.border).frame(height: 1).padding(.vertical, 5).padding(.horizontal, 6)
        case .action:
            let lit = highlighted == index && item.enabled
            Button {
                choose(index)
            } label: {
                HStack(spacing: 9) {
                    Group {
                        if item.checked {
                            Image(systemName: "checkmark").foregroundStyle(theme.accent)
                        } else if let symbol = item.symbol {
                            Image(systemName: symbol).foregroundStyle(theme.teal)
                        } else {
                            Color.clear
                        }
                    }
                    .scaledFont(12, weight: .semibold)
                    .frame(width: 18)
                    Text(item.title).scaledFont(13).lineLimit(1)
                    Spacer(minLength: 16)
                    if let hint = item.hint {
                        Text(hint).retroLabel(9.5).foregroundStyle(theme.textSecondary)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background {
                    if lit {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(theme.surfaceHover)
                            .overlay(alignment: .leading) {
                                Rectangle().fill(theme.accent).frame(width: 3)
                            }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!item.enabled)
            .opacity(item.enabled ? 1 : 0.45)
            .onHover { if $0 { highlighted = index } }
            .accessibilityLabel(item.title)
            .accessibilityAddTraits(item.checked ? .isSelected : [])
            .accessibilityHint(item.hint.map { "Shortcut \($0)" } ?? "")
        }
    }

    private func move(_ step: Int) {
        let rows = choosable
        guard !rows.isEmpty else { return }
        guard let current = highlighted, let position = rows.firstIndex(of: current) else {
            highlighted = step > 0 ? rows.first : rows.last
            return
        }
        highlighted = rows[(position + step + rows.count) % rows.count]
    }

    private func choose(_ index: Int) {
        guard items.indices.contains(index), items[index].enabled else { return }
        let action = items[index].action
        close()
        // Let the pop-over close first, so focus can go back to the panel.
        DispatchQueue.main.async { action() }
    }
}

/// Takes the frosted glass out of the pop-over that hosts this view. A pop-over is vibrant by
/// default, which washes every colour inside it towards grey; with a plain appearance and its
/// glass hidden, the paper and inks print as they do in the panel.
private struct PlainPopover: NSViewRepresentable {
    let isDark: Bool

    func makeNSView(context: Context) -> NSView { Fixer(isDark: isDark) }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class Fixer: NSView {
        let isDark: Bool

        init(isDark: Bool) {
            self.isDark = isDark
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
            guard let frame = window.contentView?.superview else { return }
            Self.hideGlass(in: frame)
        }

        private static func hideGlass(in view: NSView) {
            for child in view.subviews {
                if let glass = child as? NSVisualEffectView {
                    glass.state = .inactive
                    glass.isHidden = true
                } else {
                    hideGlass(in: child)
                }
            }
        }
    }
}
