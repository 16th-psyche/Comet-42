import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct CometView: View {
    @Bindable var controller: CometController
    /// Reports the measured heights: everything but the chat, and the chat's own content (nil if none).
    let onMetrics: (CGFloat, CGFloat?) -> Void

    @FocusState private var composerFocused: Bool
    @State private var topHeight: CGFloat = 0
    @State private var bottomHeight: CGFloat = 0
    @State private var transcriptHeight: CGFloat = 0
    @State private var searchIndex = 0
    @State private var showsHistory = false
    @Environment(\.theme) private var theme

    private var session: CometSession { controller.session }
    private var settings: AppSettings { controller.settings }

    private struct Metrics: Equatable {
        let chrome: CGFloat
        let transcript: CGFloat?
    }

    private var metrics: Metrics {
        Metrics(
            chrome: (topHeight + bottomHeight).rounded(.up),
            transcript: session.turns.isEmpty ? nil : transcriptHeight.rounded(.up))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 0) {
                header
                StripeRule(height: 5)
                if !controller.accessibilityTrusted { accessibilityBanner }
            }
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topHeight = $0 }

            if !session.turns.isEmpty {
                transcript
                Rectangle().fill(theme.border).frame(height: 1)
            }

            VStack(alignment: .leading, spacing: 0) {
                if hasContext { contextBar }
                if let query = controller.presetQuery { presetSearch(query) }
                composer
                presetRow
                if let notice = controller.notice { noticeRow(notice) }
                footer
            }
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomHeight = $0 }
        }
        .frame(
            minWidth: CometPanelController.minWidth, maxWidth: .infinity, maxHeight: .infinity,
            alignment: .top
        )

        .environment(\.uiScale, CGFloat(settings.textScale))
        .foregroundStyle(theme.text)
        .background { RetroBackground(kind: .panel) }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            // A thin printed edge; solid and heavier under Increase Contrast.
            if theme.highContrast {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(theme.accent, lineWidth: 1.5)
            } else {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(theme.edge, lineWidth: 1)
            }
        }
        .overlay(alignment: .bottomTrailing) { ResizeGrip() }
        .background { shortcuts }
        .onDrop(of: [.fileURL, .image, .plainText], isTargeted: nil, perform: handleDrop)
        .onAppear { composerFocused = true }
        .onChange(of: session.turns.count) { composerFocused = true }
        .onChange(of: metrics, initial: true) { onMetrics(metrics.chrome, metrics.transcript) }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            CometMark(size: 16)
            Text("Comet 42")
                .retroTitle(17)
                .lineLimit(1)
                .fixedSize()
                .accessibilityAddTraits(.isHeader)
            if let app = session.sourceApp, let name = app.localizedName {
                HStack(spacing: 5) {
                    Text("▸").foregroundStyle(theme.accent)
                    if let icon = app.icon {
                        Image(nsImage: icon).resizable().frame(width: 14, height: 14)
                            .accessibilityHidden(true)
                    }
                    // Short of room, "from" goes before the app's name truncates.
                    ViewThatFits(in: .horizontal) {
                        Text("from \(name)")
                        Text(name)
                    }
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                }
                .retroLabel(10.5, weight: .medium)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Working with \(name)")
            }
            Spacer(minLength: 8)
            panelMenu
            HeaderIconButton(
                symbol: settings.hidesOnFocusLoss ? "pin" : "pin.fill",
                label: "Keep panel open",
                help: settings.hidesOnFocusLoss
                    ? "Keep the panel open when you click elsewhere"
                    : "Hide the panel when you click elsewhere",
                isOn: !settings.hidesOnFocusLoss
            ) {
                settings.hidesOnFocusLoss.toggle()
            }
            .accessibilityValue(settings.hidesOnFocusLoss ? "Off" : "On")
            HeaderIconButton(symbol: "xmark", label: "Close Comet 42", help: "Close (Esc)") {
                controller.panel?.hide()
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 7)
        .frame(minHeight: 34)
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
        .simultaneousGesture(TapGesture(count: 2).onEnded { controller.resetPanelGeometry() })
        .pointerStyle(.grabIdle)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Comet 42 title bar")
        .accessibilityHint("Drag to move the panel. Double-click to reset its size and position.")
    }

    private var panelMenu: some View {
        PaperMenu(id: "text") {
            [
                .header("Text size \(Int((settings.textScale * 100).rounded()))%"),
                .action("Larger Text", symbol: "plus", hint: "⌘+") { settings.stepTextScale(by: 0.1) },
                .action("Smaller Text", symbol: "minus", hint: "⌘−") { settings.stepTextScale(by: -0.1) },
                .action("Actual Size", symbol: "textformat.size", hint: "⌘0") { settings.textScale = 1 },
                .divider(),
                .action("Reset Size and Position", symbol: "arrow.counterclockwise") {
                    controller.resetPanelGeometry()
                },
                .action("Remember Position", checked: settings.remembersPanelPosition) {
                    settings.remembersPanelPosition.toggle()
                }
            ]
        } label: {
            IconMenuLabel(symbol: "textformat.size", size: 12)
        }
        .fixedSize()
        .help("Text size and panel options (⌘+ ⌘− ⌘0)")
        .accessibilityLabel("Text size and panel options")
    }

    /// Invisible buttons, so the shortcuts work without a menu being open.
    private var shortcuts: some View {
        Group {
            Button("Larger Text") { settings.stepTextScale(by: 0.1) }
                .keyboardShortcut("=", modifiers: .command)
            Button("Larger Text") { settings.stepTextScale(by: 0.1) }
                .keyboardShortcut("+", modifiers: .command)
            Button("Smaller Text") { settings.stepTextScale(by: -0.1) }
                .keyboardShortcut("-", modifiers: .command)
            Button("Actual Size") { settings.textScale = 1 }
                .keyboardShortcut("0", modifiers: .command)
            Button("Reset Panel") { controller.resetPanelGeometry() }
                .keyboardShortcut("0", modifiers: [.command, .option])
            Button("Close") { controller.panel?.hide() }
                .keyboardShortcut("w", modifiers: .command)
            Button("Capture") { controller.captureArea() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    private var accessibilityBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.raised.fill")
                .scaledFont(12, weight: .semibold)
                .foregroundStyle(theme.warning)
                .accessibilityHidden(true)
            Text("Allow Accessibility so Comet 42 can read and replace your selection.")
                .scaledFont(12)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Open Settings") { Permissions.openAccessibilitySettings() }
                .buttonStyle(InkButtonStyle(size: 10, compact: true))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(theme.warning.opacity(theme.highContrast ? 0.22 : 0.12))
        // Contain, not combine: the Open Settings button stays its own VoiceOver stop.
        .accessibilityElement(children: .contain)
    }

    // MARK: - Context

    private var contextBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if controller.isCapturing {
                    LoadingLabel("Reading selection…")
                }
                ForEach(session.texts) { text in
                    ContextChip(text: text) { controller.removeText(text.id) }
                }
                ForEach(session.images) { image in
                    ImageChip(image: image) { controller.removeImage(image.id) }
                }
                if let offered = session.offeredImage {
                    Button(action: controller.attachOfferedImage) {
                        HStack(spacing: 6) {
                            ChipThumbnail(image: offered.thumbnail)
                                .opacity(0.7)
                                .accessibilityHidden(true)
                            Label("Attach clipboard image", systemImage: "plus")
                                .retroLabel(10.5)
                                .foregroundStyle(theme.teal)
                        }
                    }
                    .buttonStyle(TagChipStyle(dashed: true))
                    .help("Attach the image on the clipboard")
                    .accessibilityLabel("Attach the image on the clipboard")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .modifier(EdgeFade())
    }

    private var hasContext: Bool {
        controller.isCapturing || !session.texts.isEmpty || !session.images.isEmpty
            || session.offeredImage != nil
    }

    private func pasteIntoComposer() {
        if let inline = controller.pasteFromClipboard() { session.draft += inline }
        composerFocused = true
    }

    // MARK: - Transcript

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(session.turns) { turn in
                        TurnView(
                            turn: turn, isLast: turn.id == session.turns.last?.id,
                            canReplace: controller.canReplace,
                            controller: controller
                        )
                        .id(turn.id)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    transcriptHeight = $0
                }
            }
            .frame(maxHeight: .infinity)
            .accessibilityLabel("Conversation")
            .onChange(of: session.turns.last?.display) {
                if let last = session.turns.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
            .onChange(of: session.turns.count) {
                if let last = session.turns.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
    }

    // MARK: - Composer

    private var placeholder: String {
        if !session.turns.isEmpty { return "Ask a follow-up…" }
        if !session.texts.isEmpty { return "Ask about this, or pick an action below…" }
        if !session.images.isEmpty { return "Ask about the image, or pick an action below…" }
        return "Ask anything, or paste content with ⌘V…"
    }

    private var composer: some View {
        HStack(alignment: .top, spacing: 10) {
            CometMark(size: 19)
                .padding(.top, 2)
            TextField(
                text: Bindable(session).draft,
                prompt: Text(placeholder).foregroundStyle(theme.textSecondary),
                axis: .vertical
            ) {
                Text("Question")
            }
                .textFieldStyle(.plain)
                .scaledFont(17)
                .tint(theme.teal)
                .lineLimit(1...8)
                .focused($composerFocused)
                .onSubmit(submit)
                .onKeyPress(.upArrow) { moveSearch(-1) }
                .onKeyPress(.downArrow) { moveSearch(1) }
                .onKeyPress(.escape) {
                    guard controller.presetQuery != nil else { return .ignored }
                    session.draft = ""
                    return .handled
                }
                .onChange(of: session.draft) { searchIndex = 0 }
                .disabled(session.isRunning)
                .accessibilityLabel("Question")
                .accessibilityHint("Press Return to ask. Command-V pastes text, images or files.")
            if session.isRunning {
                Button(action: controller.stop) {
                    Image(systemName: "stop.circle.fill")
                        .foregroundStyle(theme.accent)
                }
                .buttonStyle(IconButtonStyle(size: 20, weight: .regular, hitSize: 28))
                .help("Stop (⌘.)")
                .keyboardShortcut(".", modifiers: .command)
                .accessibilityLabel("Stop response")
            } else {
                HStack(spacing: 2) {
                    ComposerIconButton(
                        symbol: "doc.on.clipboard", label: "Paste from clipboard",
                        help: "Add what’s on the clipboard: text, a screenshot or a file (⌘V)",
                        action: pasteIntoComposer
                    )
                    .accessibilityHint("Adds the clipboard’s text, image or file as context")
                    ComposerIconButton(
                        symbol: "camera.viewfinder", label: "Capture part of the screen",
                        help: "Drag over part of the screen to attach it (⌘⇧S)",
                        action: controller.captureArea)
                }
                .padding(.top, -1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func submit() {
        guard let query = controller.presetQuery else {
            controller.send()
            return
        }
        let matches = controller.presetMatches(query)
        guard matches.indices.contains(searchIndex) else { return }
        controller.runFromSearch(matches[searchIndex])
    }

    private func moveSearch(_ offset: Int) -> KeyPress.Result {
        guard let query = controller.presetQuery else { return .ignored }
        let count = controller.presetMatches(query).count
        guard count > 0 else { return .handled }
        searchIndex = (searchIndex + offset + count) % count
        return .handled
    }

    /// `/` plus a few letters filters the presets; ↑ ↓ choose, ↩ runs, Esc clears.
    private func presetSearch(_ query: String) -> some View {
        let matches = Array(controller.presetMatches(query).prefix(7))
        return VStack(alignment: .leading, spacing: 2) {
            if matches.isEmpty {
                // The label is chrome; what the reader typed stays in their own type.
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("No preset matches").retroLabel(10.5)
                    Text("“\(query)”").scaledFont(12.5)
                }
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .accessibilityElement(children: .combine)
            }
            ForEach(Array(matches.enumerated()), id: \.element.id) { index, preset in
                Button {
                    controller.runFromSearch(preset)
                } label: {
                    let selected = index == searchIndex
                    HStack(spacing: 8) {
                        Image(systemName: preset.symbol)
                            .scaledFont(12, weight: .semibold)
                            .foregroundStyle(theme.teal)
                            .frame(width: 18 * CGFloat(settings.textScale))
                        Text(preset.name).scaledFont(13)
                        Spacer()
                        if let number = controller.presets.index(of: preset.id), number < 9 {
                            Text("⌘\(number + 1)").retroLabel(10.5, weight: .medium)
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background { if selected { MenuRowHighlight() } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside { searchIndex = index }
                }
                .accessibilityAddTraits(index == searchIndex ? .isSelected : [])
            }
        }
        .padding(6)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .strokeBorder(theme.chipBorder, lineWidth: 1)
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Matching presets")
    }

    private var presetRow: some View {
        HStack(spacing: 0) {
            presetsMenu
                .padding(.leading, 16)
            presetChips
        }
        .padding(.bottom, 10)
    }

    /// Every preset in one place, however many there are; the chips beside it only scroll.
    private var presetsMenu: some View {
        PaperMenu(id: "presets") {
            Array(controller.presets.presets.enumerated()).map { index, preset in
                PaperMenuItem.action(
                    preset.name, symbol: preset.symbol, hint: index < 9 ? "⌘\(index + 1)" : nil,
                    id: preset.id.uuidString
                ) { controller.run(preset) }
            } + [
                .divider(),
                .action("Search Presets…", symbol: "magnifyingglass", hint: "/") {
                    session.draft = "/"
                    composerFocused = true
                },
                .action("Edit Presets…", symbol: "slider.horizontal.3") {
                    controller.editPreset(controller.presets.presets.first?.id ?? UUID())
                }
            ]
        } label: {
            HStack(spacing: 4) {
                Label("Presets", systemImage: "square.grid.2x2")
                MenuChevron()
            }
                .retroLabel(10.5)
                .foregroundStyle(theme.accent)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .fixedSize()
        .disabled(session.isRunning)
        .help("All presets (type / to search)")
        .accessibilityLabel("All presets")
    }

    private var presetChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(controller.presets.presets.enumerated()), id: \.element.id) {
                    index, preset in
                    PresetChip(preset: preset, index: index) {
                        controller.run(preset)
                    }
                    .disabled(session.isRunning)
                    .contextMenu { presetMenu(preset, index: index) }
                    .accessibilityAction(named: "Move left") {
                        controller.presets.move(id: preset.id, by: -1)
                    }
                    .accessibilityAction(named: "Move right") {
                        controller.presets.move(id: preset.id, by: 1)
                    }
                }
            }
            .padding(.horizontal, 4)
            .padding(.trailing, 12)
        }
        .modifier(EdgeFade())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Actions")
    }

    @ViewBuilder
    private func presetMenu(_ preset: Preset, index: Int) -> some View {
        let store = controller.presets
        let last = store.presets.count - 1
        Button("Move Left") { store.move(id: preset.id, by: -1) }.disabled(index == 0)
        Button("Move Right") { store.move(id: preset.id, by: 1) }.disabled(index == last)
        Divider()
        Button("Move to Start") { store.moveToStart(id: preset.id) }.disabled(index == 0)
        Button("Move to End") { store.moveToEnd(id: preset.id) }.disabled(index == last)
        Divider()
        Button("Edit “\(preset.name)”…") { controller.editPreset(preset.id) }
    }

    // MARK: - Footer

    /// A message such as "The clipboard is empty.", on a full-width row of its own above the
    /// footer, so it never squeezes the footer's buttons.
    private func noticeRow(_ notice: String) -> some View {
        ErrorLabel(notice, size: 12)
            .accessibilityLabel("Notice: \(notice)")
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
    }

    /// The model's name is worth more than the buttons' key hints: in a narrow panel (or at a
    /// large text size) the hints go first, then the name truncates. Shortcuts stay in the tooltips.
    private var footer: some View {
        ViewThatFits(in: .horizontal) {
            footerRow(keys: true, squeezesModel: false)
            footerRow(keys: false, squeezesModel: false)
            footerRow(keys: false, squeezesModel: true)
        }
        .padding(.leading, 12)
        .padding(.trailing, 28)
        .padding(.vertical, 7)
        .background {
            // A deeper band of paper along the foot of the sheet, with a halftone wash.
            ZStack {
                theme.floor
                if theme.printEffects { HalftoneField(color: theme.text.opacity(theme.isDark ? 0.08 : 0.07)).opacity(0.8) }
            }
        }
        .overlay(alignment: .top) { Rectangle().fill(theme.border).frame(height: 1) }
    }

    private func footerRow(keys: Bool, squeezesModel: Bool) -> some View {
        HStack(spacing: 12) {
            ModelMenu(controller: controller, truncates: squeezesModel)
            Spacer(minLength: 8)
            HStack(spacing: 12) {
                if let updates = controller.updates { UpdateFooterButton(updates: updates) }
                if settings.keepsHistory {
                    FooterButton(title: "History", keys: "⌘Y", showsKeys: keys) { showsHistory.toggle() }
                        .keyboardShortcut("y", modifiers: .command)
                        .accessibilityLabel("Chat history")
                        .paperPopover(isPresented: $showsHistory, arrowEdge: .bottom) {
                            HistoryList(
                                history: controller.history,
                                onOpen: { chat in
                                    showsHistory = false
                                    controller.openSaved(chat)
                                },
                                onClose: { showsHistory = false })
                        }
                }
                FooterButton(title: "New", keys: "⌘N", showsKeys: keys, action: controller.startNewChat)
                    .keyboardShortcut("n", modifiers: .command)
                    .accessibilityLabel("New chat")
                FooterButton(title: "Copy", keys: "⌘⇧C", showsKeys: keys, action: controller.copyLastAnswer)
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(session.lastAnswer == nil)
                    .accessibilityLabel("Copy last answer")
                FooterButton(title: "Settings", keys: "⌘,", showsKeys: keys, action: controller.openSettings)
                    .keyboardShortcut(",", modifiers: .command)
            }
            // Sized before the model's name, which takes what is left.
            .layoutPriority(1)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in controller.stageFile(url) }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) {
                    data, _ in
                    guard let data else { return }
                    Task { @MainActor in controller.attachImageData(data, name: "Image") }
                }
            } else if provider.canLoadObject(ofClass: String.self) {
                _ = provider.loadObject(ofClass: String.self) { string, _ in
                    guard let string else { return }
                    Task { @MainActor in controller.stageDroppedText(string) }
                }
            }
        }
        return true
    }
}

// MARK: - Pieces

private struct TurnView: View {
    let turn: ChatTurn
    let isLast: Bool
    let canReplace: Bool
    @Environment(\.theme) private var theme
    let controller: CometController
    @State private var showsDiff = true
    @State private var copied = false
    @State private var isEditing = false
    @State private var draft = ""
    @FocusState private var editorFocused: Bool

    var body: some View {
        switch turn.role {
        case .user: user
        case .assistant: assistant
        }
    }

    private var user: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let symbol = turn.presetSymbol {
                    Image(systemName: symbol)
                        .scaledFont(11.5, weight: .semibold)
                        .foregroundStyle(theme.accent)
                }
                if turn.presetName != nil {
                    Text(turn.display)
                        .retroLabel(11.5, weight: .bold)
                        .foregroundStyle(theme.accent)
                } else {
                    Text(turn.display)
                        .scaledFont(13, weight: .semibold)
                        .textSelection(.enabled)
                }
            }
            if let context = turn.contextPreview {
                Text(context.trimmingCharacters(in: .whitespacesAndNewlines))
                    .scaledFont(12)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(2)
                    .padding(.leading, 10)
                    .overlay(alignment: .leading) { QuoteBar() }
            }
            if !turn.images.isEmpty {
                HStack {
                    ForEach(Array(turn.images.enumerated()), id: \.offset) { _, image in
                        if let thumb = NSImage(data: image.data) {
                            Image(nsImage: thumb)
                                .resizable().scaledToFit()
                                .frame(maxHeight: 56)
                                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(userLabel)
    }

    private var userLabel: String {
        var label = (turn.presetName != nil ? "You ran \(turn.display)" : "You asked: \(turn.display)")
        if turn.contextPreview != nil { label += ", with text attached" }
        if !turn.images.isEmpty { label += ", with \(turn.images.count) image(s)" }
        return label
    }

    @ViewBuilder
    private var assistant: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let error = turn.error {
                VStack(alignment: .leading, spacing: 8) {
                    ErrorLabel(error, size: 13)
                        .accessibilityLabel("Error: \(error)")
                    if isLast {
                        Button(action: controller.retry) {
                            Label("Retry", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(InkButtonStyle(size: 10.5))
                        .help("Ask again")
                    }
                }
                // Contain, not combine: Retry stays a button VoiceOver can reach on its own.
                .accessibilityElement(children: .contain)
            } else if turn.display.isEmpty && turn.isStreaming {
                LoadingLabel(turn.isThinking ? "Thinking…" : "Working…")
            } else if isEditing {
                TextEditor(text: $draft)
                    .focused($editorFocused)
                    .onKeyPress(.escape) {
                        isEditing = false
                        return .handled
                    }
                    // Typing goes straight into the answer, not the question box behind it. Deferred:
                    // a field asked for focus before it is in the window keeps the old one focused.
                    .task {
                        try? await Task.sleep(for: .milliseconds(80))
                        editorFocused = true
                    }
                    .scaledFont(14)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 90, maxHeight: 260)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                            .strokeBorder(theme.teal.opacity(0.6), lineWidth: 1)
                    }
                    .tint(theme.teal)
                    .accessibilityLabel("Edit answer")
                HStack(spacing: 8) {
                    Button("Done") {
                        controller.editAnswer(id: turn.id, text: draft)
                        isEditing = false
                    }
                    .buttonStyle(StampButtonStyle(size: 10.5))
                    .keyboardShortcut(.return, modifiers: .command)
                    Button("Cancel") { isEditing = false }
                        .buttonStyle(InkButtonStyle(size: 10.5))
                        // Esc cancels the edit rather than hiding the whole panel.
                        .keyboardShortcut(.cancelAction)
                        .help("Discard your changes (Esc)")
                }
            } else if turn.showsDiff, showsDiff, !turn.isStreaming, let original = turn.original {
                DiffView(original: original, modified: turn.display)
                    .scaledFont(14)
                    .accessibilityLabel("Answer with changes marked")
                    .accessibilityValue(turn.display)
            } else {
                MarkdownView(text: turn.display, midStream: turn.isStreaming)
                    .scaledFont(14)
            }
            if !turn.isStreaming, turn.error == nil, !turn.display.isEmpty, !isEditing {
                actions
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(turn.presetName.map { "\($0) result" } ?? "Answer")
    }

    /// How much of the action row fits: every label, only the main labels, or icons alone.
    private enum ActionLayout {
        case full, compact, icons
    }

    private var actions: some View {
        // Narrow panels or large text drop labels rather than clip the row: first the secondary
        // labels, then every label, with "Show changes" moving to a line of its own.
        ViewThatFits(in: .horizontal) {
            actionRow(.full)
            actionRow(.compact)
            VStack(alignment: .leading, spacing: 8) {
                actionRow(.icons)
                if turn.showsDiff { changesToggle(short: false) }
            }
        }
        .padding(.top, 2)
    }

    private func actionRow(_ layout: ActionLayout) -> some View {
        let replaces = isLast && canReplace
        let compact = layout != .full
        let secondary = InkButtonStyle(size: 10.5, compact: compact)
        return HStack(spacing: 8) {
            if replaces {
                Group {
                    Button {
                        controller.replace(with: turn)
                    } label: {
                        Label("Replace", systemImage: "arrow.uturn.left.circle")
                    }
                    .buttonStyle(StampButtonStyle(size: 10.5, compact: layout == .icons))
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("Paste over the original selection (⌘↩)")
                    .accessibilityLabel("Replace")
                    .accessibilityHint("Pastes this answer over the text you selected")
                    Button {
                        controller.insertAfter(turn)
                    } label: {
                        Label("Insert After", systemImage: "text.append")
                    }
                    .buttonStyle(secondary)
                    .keyboardShortcut(.return, modifiers: [.command, .shift])
                    .help("Keep your text and add the answer after it (⌘⇧↩)")
                    .accessibilityLabel("Insert After")
                    .accessibilityHint("Pastes this answer after the text you selected")
                }
                .iconOnly(layout == .icons)
            }
            Group {
                Button(action: copy) {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .contentTransition(.symbolEffect(.replace))
                }
                .retroButton(primary: isLast && !canReplace, secondary: secondary)
                .help("Copy the answer")
                .accessibilityLabel(copied ? "Copied" : "Copy")
                if isLast {
                    Button {
                        draft = turn.display
                        isEditing = true
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    .buttonStyle(secondary)
                    .help("Change the answer before you replace or copy it")
                    .accessibilityLabel("Edit")
                    Button {
                        controller.retry()
                    } label: {
                        Label("Retry", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(secondary)
                    .help("Ask again for a new answer")
                    .accessibilityLabel("Retry")
                }
            }
            .iconOnly(compact)
            Spacer(minLength: 0)
            if turn.showsDiff, layout != .icons {
                changesToggle(short: compact)
            }
        }
    }

    /// "Show changes" as a paper tag with a check box, so it takes the reader's text size and
    /// the theme's inks, which the native check box does neither of.
    private func changesToggle(short: Bool) -> some View {
        Button {
            showsDiff.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: showsDiff ? "checkmark.square.fill" : "square")
                    .scaledFont(10.5, weight: .semibold)
                    .foregroundStyle(showsDiff ? theme.accent : theme.textSecondary)
                Text(short ? "Changes" : "Show changes")
                    .retroLabel(10)
                    .foregroundStyle(theme.text)
            }
        }
        .buttonStyle(TagChipStyle())
        .fixedSize()
        .help("Mark what the rewrite added and removed")
        .accessibilityLabel("Show changes")
        .accessibilityValue(showsDiff ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }

    private func copy() {
        controller.copy(turn, announce: false)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}

/// The inner height every chip in the context bar shares, so text, image and offered-image chips
/// line up whatever is in them.
private let chipContentHeight: CGFloat = 28

/// The shared tag insets, with the trailing side trimmed where a remove button brings its own.
private let removableChipPadding = EdgeInsets(
    top: TagChipStyle.padding.top, leading: TagChipStyle.padding.leading,
    bottom: TagChipStyle.padding.bottom, trailing: 3)

/// A small picture inside a chip, sized with the reader's text.
private struct ChipThumbnail: View {
    let image: NSImage
    @Environment(\.uiScale) private var scale

    var body: some View {
        Image(nsImage: image)
            .resizable().scaledToFill()
            .frame(width: chipContentHeight * scale, height: chipContentHeight * scale)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
    }
}

private struct ContextChip: View {
    let text: StagedText
    @Environment(\.theme) private var theme
    @Environment(\.uiScale) private var scale
    let onRemove: () -> Void

    private var preview: String {
        text.text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ")
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: text.symbol)
                .scaledFont(12, weight: .medium)
                .foregroundStyle(theme.teal)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(preview).scaledFont(12).lineLimit(1)
                Text("\(text.title) · \(text.text.count) chars")
                    .retroLabel(9, weight: .medium)
                    .foregroundStyle(theme.textSecondary)
            }
            .frame(maxWidth: 320, alignment: .leading)
            RemoveButton(label: "Remove \(text.title.lowercased())", action: onRemove)
        }
        .frame(minHeight: chipContentHeight * scale)
        .padding(removableChipPadding)
        .background(TagBackground())
        .help(String(text.text.prefix(600)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(text.title), \(text.text.count) characters: \(preview.prefix(200))")
        .accessibilityAction(named: "Remove", onRemove)
    }
}

private struct ImageChip: View {
    let image: StagedImage
    @Environment(\.theme) private var theme
    @Environment(\.uiScale) private var scale
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            ChipThumbnail(image: image.thumbnail)
            Text(image.name).retroLabel(10.5).lineLimit(1)
            RemoveButton(label: "Remove image \(image.name)", action: onRemove)
        }
        .frame(minHeight: chipContentHeight * scale)
        .padding(removableChipPadding)
        .background(TagBackground())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Image: \(image.name)")
        .accessibilityAction(named: "Remove", onRemove)
    }
}

private struct RemoveButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
        }
        .buttonStyle(IconButtonStyle(size: 12, weight: .medium, hitSize: 24))
        .help(label)
        .accessibilityLabel(label)
    }
}

private struct HeaderIconButton: View {
    let symbol: String
    let label: String
    let help: String
    var isOn = false
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            if isOn {
                // Lit in rust while it's on, like a pin pushed in.
                Image(systemName: symbol).foregroundStyle(theme.accent)
            } else {
                Image(systemName: symbol)
            }
        }
        .buttonStyle(IconButtonStyle(size: 12, weight: .medium, hitSize: 24))
        .help(help)
        .accessibilityLabel(label)
    }
}

/// A `PaperMenu` trigger drawn like `IconButtonStyle`: `PaperMenu` sets its own plain button
/// style, so the hover wash is drawn here instead.
private struct IconMenuLabel: View {
    let symbol: String
    var size: CGFloat = 13
    @Environment(\.theme) private var theme
    @Environment(\.uiScale) private var scale
    @State private var hovering = false

    var body: some View {
        Image(systemName: symbol)
            .scaledFont(size, weight: .medium)
            .foregroundStyle(hovering ? theme.text : theme.textSecondary)
            .frame(minWidth: 24 * scale, minHeight: 24 * scale)
            .background {
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .fill(hovering ? theme.surfaceHover : .clear)
            }
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.08), value: hovering)
    }
}

/// The one chevron every drop-down in the panel uses.
private struct MenuChevron: View {
    var body: some View {
        Image(systemName: "chevron.down")
            .scaledFont(8, weight: .bold)
            .accessibilityHidden(true)
    }
}

/// The highlighted row of a list in the panel, drawn as `PaperMenu` draws its own: a rust wash
/// with a 3pt rust bar at the leading edge.
private struct MenuRowHighlight: View {
    @Environment(\.theme) private var theme

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
            .fill(theme.surfaceHover)
            .overlay(alignment: .leading) {
                Rectangle().fill(theme.accent).frame(width: 3)
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
    }
}

private struct PresetChip: View {
    let preset: Preset
    let index: Int
    @Environment(\.theme) private var theme
    let action: () -> Void

    var body: some View {
        let button = Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: preset.symbol)
                    .scaledFont(10.5, weight: .medium)
                    .foregroundStyle(theme.teal)
                Text(preset.name).retroLabel(10.5)
            }
        }
        .buttonStyle(TagChipStyle())
        if index < 9 {
            button
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                .help("\(preset.name) (⌘\(index + 1))")
                .accessibilityHint("Command \(index + 1)")
        } else {
            button.help(preset.name)
        }
    }
}

private struct FooterButton: View {
    let title: String
    let keys: String
    /// The key hint beside the title; the footer drops it when space runs short.
    var showsKeys = true
    let action: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        let lit = hovering && isEnabled
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title).foregroundStyle(theme.text.opacity(lit ? 1 : 0.85))
                if showsKeys {
                    Text(keys).foregroundStyle(theme.textSecondary).accessibilityHidden(true)
                }
            }
            .lineLimit(1)
            .retroLabel(10)
            .padding(.horizontal, 4)
            .frame(minHeight: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.45)
        .onHover { hovering = $0 }
        .help("\(title) (\(keys))")
    }
}

/// Appears in the footer only while an update is on offer or under way.
private struct UpdateFooterButton: View {
    let updates: UpdateChecker
    @Environment(\.theme) private var theme

    var body: some View {
        switch updates.state {
        case .available(let release):
            Button(action: updates.install) {
                Label("Update to \(release.version)", systemImage: "arrow.down.circle.fill")
            }
            .buttonStyle(StampButtonStyle(size: 9.5, compact: true))
            .help("Install version \(release.version) and reopen Comet 42")
        case .downloading(let version, let progress):
            HStack(spacing: 6) {
                ProgressView(value: progress).frame(width: 48)
                Text("Updating to \(version)").retroLabel(10).foregroundStyle(theme.textSecondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Downloading version \(version), \(Int(progress * 100)) percent")
        case .installing:
            LoadingLabel("Installing…")
        default:
            EmptyView()
        }
    }
}

/// Paste and Capture, beside the question so they cost no row of their own.
private struct ComposerIconButton: View {
    let symbol: String
    let label: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
        }
        .buttonStyle(IconButtonStyle(size: 14, weight: .regular, hitSize: 26))
        .help(help)
        .accessibilityLabel(label)
    }
}

/// Fades a horizontal scroller at whichever edge has more to show, so clipped chips, code lines
/// and table columns read as "scroll for more" rather than as cut off.
struct EdgeFade: ViewModifier {
    private struct Edges: Equatable {
        var leading = false
        var trailing = false
    }

    @State private var edges = Edges()
    private let width: CGFloat = 28

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Edges.self) { geometry in
                let start = geometry.contentOffset.x + geometry.contentInsets.leading
                let visible = geometry.containerSize.width
                return Edges(
                    leading: start > 1,
                    trailing: start + visible < geometry.contentSize.width - 1)
            } action: { _, new in
                withAnimation(.easeOut(duration: 0.15)) { edges = new }
            }
            .mask {
                // A mask reads only alpha; black here is opacity, not a printed colour.
                HStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: edges.leading ? width : 0)
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: edges.trailing ? width : 0)
                }
            }
    }
}

private extension View {
    @ViewBuilder func iconOnly(_ isIconOnly: Bool) -> some View {
        if isIconOnly { labelStyle(.iconOnly) } else { self }
    }

    /// The rust stamp for the one action a result most likely wants, the ink outline otherwise.
    @ViewBuilder func retroButton(primary: Bool, secondary: InkButtonStyle) -> some View {
        if primary { buttonStyle(StampButtonStyle(size: 10.5)) } else { buttonStyle(secondary) }
    }
}

/// The corner cue that the panel resizes; the native window edge does the actual resizing.
private struct ResizeGrip: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, size in
            for offset in [3.0, 7.0, 11.0] {
                var path = Path()
                path.move(to: CGPoint(x: size.width - offset, y: size.height - 1))
                path.addLine(to: CGPoint(x: size.width - 1, y: size.height - offset))
                context.stroke(path, with: .color(theme.accent.opacity(0.7)), lineWidth: 1.2)
            }
        }
        .frame(width: 13, height: 13)
        .padding(7)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct ModelMenu: View {
    let controller: CometController
    /// Lets a long model name truncate; otherwise it takes its full width.
    var truncates = false
    @Environment(\.theme) private var theme

    var body: some View {
        PaperMenu(id: "model") {
            AIBackend.allCases.flatMap { backend -> [PaperMenuItem] in
                let status = controller.backends.status(backend)
                let models = controller.backends.models(for: backend).map { model in
                    let choice = ModelChoice(backend: backend, model: model.id)
                    return PaperMenuItem.action(
                        model.name, checked: controller.session.model == choice, enabled: status.isReady,
                        id: backend.rawValue + "-" + model.id
                    ) { controller.session.model = choice }
                }
                return [.header(backend.title + " — " + status.summary)] + models
            }
        } label: {
            HStack(spacing: 4) {
                Label(title, systemImage: "cpu")
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: !truncates, vertical: false)
                MenuChevron()
            }
                .retroLabel(10)
                .foregroundStyle(theme.teal)
                .padding(.vertical, 5)
                .frame(minHeight: 24)
                .contentShape(Rectangle())
        }
        .help("Model for questions: \(title)")
        .accessibilityLabel("Model: \(title)")
    }

    private var title: String {
        let choice = controller.session.model
        return controller.backends.models(for: choice.backend).first { $0.id == choice.model }?.name
            ?? (choice.model.isEmpty ? choice.backend.title : choice.model)
    }
}

/// Recent chats, newest first; selecting one reopens it in the panel. ↑ ↓ move the highlight,
/// Return opens it, Esc closes; each row's "…" menu (or a secondary click) deletes it.
private struct HistoryList: View {
    let history: ChatHistoryStore
    let onOpen: (SavedChat) -> Void
    let onClose: () -> Void
    @State private var highlighted: UUID?
    @FocusState private var focused: Bool
    @Environment(\.theme) private var theme
    @Environment(\.uiScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RetroSectionHeader("Recent Chats")
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 6)
            if history.chats.isEmpty {
                Text("Chats you finish appear here.")
                    .retroLabel(10.5)
                    .foregroundStyle(theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, 36)
                    .frame(maxWidth: .infinity)
            } else {
                list
            }
        }
        // As tall as the chats need, up to a cap; the list scrolls past it.
        .frame(width: 340 * scale)
        .frame(maxHeight: 360 * min(scale, 1.3))
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(theme.text)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.downArrow) { move(1); return .handled }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onKeyPress(.home) { highlighted = history.chats.first?.id; return .handled }
        .onKeyPress(.end) { highlighted = history.chats.last?.id; return .handled }
        .onKeyPress(.return) {
            if let chat = history.chats.first(where: { $0.id == highlighted }) { onOpen(chat) }
            return .handled
        }
        .onKeyPress(.escape) { onClose(); return .handled }
        .onAppear {
            highlighted = history.chats.first?.id
            // The pop-over's window becomes key a moment after it appears; focus only sticks then.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { focused = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Recent chats")
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(history.chats) { chat in
                        row(chat).id(chat.id)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 6)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: highlighted) { _, id in
                guard let id else { return }
                proxy.scrollTo(id)
            }
        }
    }

    private func row(_ chat: SavedChat) -> some View {
        HStack(spacing: 4) {
            Button {
                onOpen(chat)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(chat.title).scaledFont(13).lineLimit(1)
                    Text(chat.date, format: .relative(presentation: .named))
                        .retroLabel(9, weight: .medium)
                        .foregroundStyle(theme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 10)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(chat.title)
            .accessibilityHint("Opens this chat")
            PaperMenu(id: "history-" + chat.id.uuidString, accessibilityName: "Actions for \(chat.title)") {
                [
                    .action("Open", symbol: "arrow.up.forward.square") { onOpen(chat) },
                    .action("Delete", symbol: "trash") { delete(chat) }
                ]
            } label: {
                IconMenuLabel(symbol: "ellipsis", size: 12)
            }
            .fixedSize()
            .help("More (Open, Delete)")
            .padding(.trailing, 4)
        }
        .background { if highlighted == chat.id { MenuRowHighlight() } }
        .onHover { inside in
            if inside {
                highlighted = chat.id
            } else if highlighted == chat.id {
                highlighted = nil
            }
        }
        .contextMenu {
            Button("Open") { onOpen(chat) }
            Button("Delete", role: .destructive) { delete(chat) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(highlighted == chat.id ? .isSelected : [])
        .accessibilityAction(named: "Delete") { delete(chat) }
    }

    private func move(_ step: Int) {
        let ids = history.chats.map(\.id)
        guard !ids.isEmpty else { return }
        guard let current = highlighted, let position = ids.firstIndex(of: current) else {
            highlighted = step > 0 ? ids.first : ids.last
            return
        }
        highlighted = ids[(position + step + ids.count) % ids.count]
    }

    /// Keeps the highlight in the list after a chat goes, so the arrows still start nearby.
    private func delete(_ chat: SavedChat) {
        let ids = history.chats.map(\.id)
        let position = ids.firstIndex(of: chat.id)
        history.delete(id: chat.id)
        guard highlighted == chat.id || highlighted == nil else { return }
        let remaining = history.chats
        if let position, !remaining.isEmpty {
            highlighted = remaining[min(position, remaining.count - 1)].id
        } else {
            highlighted = nil
        }
        focused = true
    }
}
