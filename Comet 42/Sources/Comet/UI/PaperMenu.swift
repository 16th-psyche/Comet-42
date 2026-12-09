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

    /// Each divider needs its own id, so a menu can have more than one.
    static func divider(_ id: String = "divider-" + UUID().uuidString) -> PaperMenuItem {
        PaperMenuItem(id: id, kind: .divider)
    }
}

/// The demo's `--menu <id>`: opens one menu on launch, so its screenshot can be checked.
enum PaperMenuDemo {
    nonisolated(unsafe) static var open: String?
}

/// A button that opens a paper pop-over menu.
struct PaperMenu<Label: View>: View {
    /// Names the menu for the demo's `--menu`, and for VoiceOver.
    let id: String
    var accessibilityName: String?
    let items: () -> [PaperMenuItem]
    @ViewBuilder let label: Label
    @State private var isOpen = false

    init(
        id: String, accessibilityName: String? = nil, items: @escaping () -> [PaperMenuItem],
        @ViewBuilder label: () -> Label
    ) {
        self.id = id
        self.accessibilityName = accessibilityName
        self.items = items
        self.label = label()
    }

    var body: some View {
        Button {
            isOpen.toggle()
        } label: {
            label
        }
        .buttonStyle(.plain)
        .paperPopover(isPresented: $isOpen, arrowEdge: .bottom) {
            PaperMenuList(items: items(), name: accessibilityName ?? id) { isOpen = false }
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
    let name: String
    let close: () -> Void
    @State private var highlighted: Int?
    @FocusState private var focused: Bool
    @Environment(\.theme) private var theme

    private var choosable: [Int] {
        items.indices.filter { items[$0].kind == .action && items[$0].enabled }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        row(item, index: index).id(index)
                    }
                }
                .padding(6)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: highlighted) { _, index in
                guard let index else { return }
                proxy.scrollTo(index)
            }
        }
        .frame(minWidth: 240, maxHeight: 460)
        .fixedSize(horizontal: true, vertical: false)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.downArrow) { move(1); return .handled }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onKeyPress(.home) { highlighted = choosable.first; return .handled }
        .onKeyPress(.end) { highlighted = choosable.last; return .handled }
        .onKeyPress(.return) {
            if let highlighted { choose(highlighted) }
            return .handled
        }
        .onKeyPress(.escape) { close(); return .handled }
        .onAppear {
            // Start on the current choice, so Return keeps it and the arrows move from it.
            highlighted = choosable.first { items[$0].checked } ?? choosable.first
            // The pop-over's window becomes key a moment after it appears; focus only sticks then.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { focused = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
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
                .accessibilityHidden(true)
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
                        RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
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
            .onHover { inside in
                if inside, item.enabled {
                    highlighted = index
                } else if !inside, highlighted == index {
                    highlighted = nil
                }
            }
            .accessibilityLabel(item.title)
            .accessibilityValue(item.checked ? "Selected" : "")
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
