import AppKit
import CoreGraphics
import SwiftUI

/// The Settings window: a System Settings–style sidebar of pages.
struct SettingsView: View {
    let controller: CometController
    let hotKeys: HotKeyCenter
    let applyHotKey: () -> Bool
    let updates: UpdateChecker
    @Environment(\.theme) private var theme

    var body: some View {
        @Bindable var controller = controller
        NavigationSplitView {
            List(SettingsPage.allCases, selection: pageBinding) { page in
                Label {
                    Text(page.title)
                } icon: {
                    IconTile(symbol: page.symbol, tone: page.tone, size: 22)
                }
                .tag(page)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .retroRowSelection(page == pageBinding.wrappedValue)
            }
            .scrollContentBackground(.hidden)
            .background { RetroBackground(kind: .sidebar).ignoresSafeArea() }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
        } detail: {
            detail(for: SettingsPage(rawValue: controller.settingsTab) ?? .general)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { RetroBackground(kind: .window).ignoresSafeArea() }
        }
        .toolbar(removing: .sidebarToggle)
        .toolbarBackground(.hidden, for: .windowToolbar)
        .foregroundStyle(theme.text)
        .frame(minWidth: 820, idealWidth: 900, minHeight: 560, idealHeight: 640)
    }

    private var pageBinding: Binding<SettingsPage?> {
        Binding(
            get: { SettingsPage(rawValue: controller.settingsTab) ?? .general },
            set: { controller.settingsTab = ($0 ?? .general).rawValue })
    }

    @ViewBuilder
    private func detail(for page: SettingsPage) -> some View {
        switch page {
        case .general:
            GeneralPage(
                controller: controller, hotKeys: hotKeys, applyHotKey: applyHotKey, updates: updates)
        case .panel: PanelPage(controller: controller)
        case .models: ModelsPage(controller: controller)
        case .tools: ToolsPage(backends: controller.backends)
        case .presets: PresetsPage(controller: controller, hotKeys: hotKeys)
        case .permissions: PermissionsPage(controller: controller)
        case .about: AboutPage(updates: updates)
        }
    }
}

enum SettingsPage: String, CaseIterable, Identifiable {
    case general
    case panel
    case models
    case tools
    case presets
    case permissions
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .panel: return "Panel"
        case .models: return "Models"
        case .tools: return "AI Tools"
        case .presets: return "Presets"
        case .permissions: return "Permissions"
        case .about: return "About"
        }
    }

    var subtitle: String {
        switch self {
        case .general: return "The shortcut that opens Comet 42, and how it behaves."
        case .panel: return "Text size, where the panel opens, and how to move it."
        case .models: return "Which model answers questions and runs presets."
        case .tools: return "The Claude and Codex command-line tools Comet 42 runs on."
        case .presets: return "One-click actions. The first nine get ⌘1–⌘9."
        case .permissions: return "What Comet 42 needs from macOS, and why."
        case .about: return "Version and credits."
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .panel: return "macwindow"
        case .models: return "cpu.fill"
        case .tools: return "terminal.fill"
        case .presets: return "wand.and.sparkles"
        case .permissions: return "hand.raised.fill"
        case .about: return "info.circle.fill"
        }
    }

    var tone: IconTile.Tone {
        switch self {
        case .general, .permissions, .about: return .mustard
        case .panel, .presets: return .rust
        case .models, .tools: return .teal
        }
    }
}

// MARK: - Shared pieces

private struct PageHeader: View {
    let page: SettingsPage
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 14) {
            IconTile(symbol: page.symbol, tone: page.tone, size: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(page.title)
                    .retroTitle(24)
                StripeRule(height: 5).frame(width: 56)
                Text(page.subtitle).font(.callout).foregroundStyle(theme.textSecondary)
            }
            Spacer()
        }
        .padding(.horizontal, SettingsLayout.inset)
        .padding(.top, 20)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A page: its header, then its sections on a scrolling sheet.
private struct SettingsForm<Content: View>: View {
    let page: SettingsPage
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(page: page)
            ScrollView {
                VStack(alignment: .leading, spacing: SettingsLayout.sectionSpacing) {
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, SettingsLayout.inset)
                .padding(.top, 16)
                .padding(.bottom, 28)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

// MARK: - General

private struct GeneralPage: View {
    let controller: CometController
    let hotKeys: HotKeyCenter
    let applyHotKey: () -> Bool
    let updates: UpdateChecker
    @State private var hotKeyFailed = false
    @State private var launchesAtLogin = LaunchAtLogin.isEnabled
    @State private var loginError: String?
    @State private var confirmsClear = false

    private var settings: AppSettings { controller.settings }

    @Environment(\.theme) private var theme
    var body: some View {
        @Bindable var settings = settings
        SettingsForm(page: .general) {
            SettingsSection("Shortcut") {
                VStack(alignment: .leading, spacing: 8) {
                    SettingsRow(
                        "Open Comet 42", caption: "Works in any app. Select text or copy a screenshot first."
                    ) {
                        HotKeyRecorder(chord: settings.hotKey, hotKeys: hotKeys) { chord in
                            settings.hotKey = chord
                            hotKeyFailed = !applyHotKey()
                        }
                    }
                    if hotKeyFailed {
                        ErrorLabel("Another app already uses that shortcut. Pick a different one.", size: 12)
                    } else if isBareShift(settings.hotKey) {
                        ErrorLabel(
                            "Shift + a key also blocks typing that character with Shift in every app.", size: 12)
                    }
                }
            }

            SettingsSection("Startup") {
                VStack(alignment: .leading, spacing: 6) {
                    DescribedToggle(
                        title: "Open at login",
                        detail: "Starts Comet 42 in the menu bar when you log in, so the shortcut always works.",
                        isOn: $launchesAtLogin)
                    if let loginError {
                        ErrorLabel(loginError, size: 12)
                    }
                }
                .onChange(of: launchesAtLogin) {
                    loginError = LaunchAtLogin.set(launchesAtLogin)
                    if loginError != nil { launchesAtLogin = LaunchAtLogin.isEnabled }
                }
                DescribedToggle(
                    title: "Check for updates",
                    detail: "Asks GitHub once a day. Nothing installs until you click Install.",
                    isOn: $settings.checksForUpdates)
                .onChange(of: settings.checksForUpdates) {
                    settings.checksForUpdates ? updates.start() : updates.stop()
                }
            }

            SettingsSection("Behaviour") {
                DescribedToggle(
                    title: "Hide the panel when you click elsewhere",
                    detail: "Turn off to keep it open, like the pin button in the panel.",
                    isOn: $settings.hidesOnFocusLoss)
                DescribedToggle(
                    title: "Attach fresh screenshots automatically",
                    detail: "A picture copied in the last 2 minutes is attached when you open the panel. "
                        + "Older ones are offered as a chip.",
                    isOn: $settings.autoAttachClipboardImage)
            }

            SettingsSection("History") {
                DescribedToggle(
                    title: "Keep chat history",
                    detail: "Saves your last \(ChatHistoryStore.limit) chats on this Mac (text only, never images). Open them with History (⌘Y) in the panel.",
                    isOn: $settings.keepsHistory)
                SettingsRow("Saved chats", caption: savedChatsCaption) {
                    Button("Clear History…") { confirmsClear = true }
                        .buttonStyle(InkButtonStyle())
                        .disabled(controller.history.chats.isEmpty)
                }
            }

            SettingsSection("In the panel") {
                ShortcutTip(keys: ["↩"], text: "Ask")
                ShortcutTip(keys: ["⌘", "1–9"], text: "Run a preset")
                ShortcutTip(keys: ["⌘", "V"], text: "Paste text, a screenshot or a file")
                ShortcutTip(keys: ["⌘", "↩"], text: "Replace the selection with the answer")
                ShortcutTip(keys: ["⌘", "⇧", "C"], text: "Copy the last answer")
                ShortcutTip(keys: ["⌘", "N"], text: "New chat")
                ShortcutTip(keys: ["esc"], text: "Close")
            }
        }
        .confirmationDialog("Delete all saved chats?", isPresented: $confirmsClear) {
            Button("Clear History", role: .destructive) { controller.history.clear() }
        } message: {
            Text("This can’t be undone.")
        }
    }

    private var savedChatsCaption: String {
        let count = controller.history.chats.count
        return count == 0 ? "None yet" : "\(count) saved chat\(count == 1 ? "" : "s") on this Mac"
    }

    private func isBareShift(_ chord: HotKeyChord) -> Bool {
        chord.modifiers == UInt32(512)  // shiftKey alone
    }
}

// MARK: - Panel

private struct PanelPage: View {
    let controller: CometController
    private var settings: AppSettings { controller.settings }

    @Environment(\.theme) private var theme
    var body: some View {
        @Bindable var settings = settings
        let percent = Int((settings.textScale * 100).rounded())
        SettingsForm(page: .panel) {
            SettingsSection("Text size") {
                HStack(spacing: 10) {
                    Image(systemName: "textformat.size.smaller")
                        .foregroundStyle(theme.textSecondary)
                        .accessibilityHidden(true)
                    Slider(value: $settings.textScale, in: AppSettings.textScaleRange, step: 0.05)
                        .accessibilityLabel("Text size")
                        .accessibilityValue("\(percent) percent")
                    Image(systemName: "textformat.size.larger")
                        .foregroundStyle(theme.textSecondary)
                        .accessibilityHidden(true)
                    Text("\(percent)%")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                    Button("Reset") { settings.textScale = 1 }
                        .buttonStyle(InkButtonStyle())
                        .disabled(settings.textScale == 1)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Preview").retroLabel(9.5).foregroundStyle(theme.textSecondary)
                    Text("Fix spelling, then paste it back.")
                        .font(.system(size: (15 * settings.textScale).rounded()))
                        .accessibilityLabel("Preview of the panel text size")
                }
            }

            SettingsSection("Position") {
                DescribedToggle(
                    title: "Reopen where you left it",
                    detail: "Off opens the panel near the top of the screen with the pointer.",
                    isOn: $settings.remembersPanelPosition)
                SettingsRow(
                    "Size and position",
                    caption: "\(Int(settings.panelWidth)) pt wide, grows up to \(Int(settings.panelMaxHeight)) pt tall"
                ) {
                    Button("Reset Size and Position") { controller.resetPanelGeometry() }
                        .buttonStyle(InkButtonStyle())
                }
            }

            SettingsSection("Moving and resizing") {
                ShortcutTip(keys: ["drag title bar"], text: "Move the panel")
                ShortcutTip(keys: ["drag an edge"], text: "Resize it")
                ShortcutTip(keys: ["⌘", "+"], text: "Larger text")
                ShortcutTip(keys: ["⌘", "−"], text: "Smaller text")
                ShortcutTip(keys: ["⌘", "0"], text: "Actual text size")
                ShortcutTip(keys: ["⌘", "⌥", "0"], text: "Reset size and position")
            }
        }
    }
}

// MARK: - Models

private struct ModelsPage: View {
    let controller: CometController
    @State private var codexModelsText = ""
    private var settings: AppSettings { controller.settings }

    private static let efforts: [(value: String, title: String)] = [
        ("", "Default"), ("low", "Low"), ("medium", "Medium"), ("high", "High"), ("xhigh", "Max")
    ]

    @Environment(\.theme) private var theme
    var body: some View {
        @Bindable var settings = settings
        SettingsForm(page: .models) {
            SettingsSection("Default models") {
                ModelPicker(
                    title: "Questions", detail: "Free-form questions and follow-ups", menuID: "model-questions",
                    choice: $settings.chatModel, backends: controller.backends)
                ModelPicker(
                    title: "Presets", detail: "A preset can override this in its own settings",
                    menuID: "model-presets", choice: $settings.actionModel, backends: controller.backends)
                SettingsNote(
                    "A faster model (such as Haiku) keeps presets snappy; a larger one answers harder questions.")
            }

            SettingsSection("Reasoning effort") {
                VStack(alignment: .leading, spacing: 8) {
                    ChipSegments(name: "Reasoning effort", options: Self.efforts, selection: $settings.effort)
                    SettingsNote("Higher effort thinks longer before answering. Default leaves it to the CLI.")
                }
            }

            SettingsSection("Codex") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Extra models").foregroundStyle(theme.text)
                    TextField("Extra models", text: $codexModelsText, prompt: Text("gpt-5.5, o4-mini"))
                        .paperField()
                        .labelsHidden()
                        .accessibilityLabel("Extra Codex models")
                        .onSubmit(save)
                        .onChange(of: codexModelsText) { save() }
                    SettingsNote(
                        "Comet 42 lists your Codex account’s models automatically. Add names here, separated by commas, only if one is missing.")
                }
            }
        }
        .onAppear { codexModelsText = settings.codexModels.joined(separator: ", ") }
    }

    private func save() {
        let models = codexModelsText.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        settings.codexModels = models
        controller.backends.codexModels = models
    }
}

/// A row that picks a model from each tool's catalog, in a paper drop-down.
private struct ModelPicker: View {
    let title: String
    let detail: String?
    let menuID: String
    @Binding var choice: ModelChoice?
    /// The name of "no choice of its own", when the row allows one (a preset's model).
    var defaultTitle: String?
    let backends: AIBackends

    @Environment(\.theme) private var theme

    /// A required choice, such as the default models.
    init(
        title: String, detail: String?, menuID: String, choice: Binding<ModelChoice>, backends: AIBackends
    ) {
        self.title = title
        self.detail = detail
        self.menuID = menuID
        self._choice = Binding(
            get: { choice.wrappedValue },
            set: { if let value = $0 { choice.wrappedValue = value } })
        self.defaultTitle = nil
        self.backends = backends
    }

    /// An optional choice, where nil means `defaultTitle`.
    init(
        title: String, detail: String?, menuID: String, choice: Binding<ModelChoice?>, defaultTitle: String,
        backends: AIBackends
    ) {
        self.title = title
        self.detail = detail
        self.menuID = menuID
        self._choice = choice
        self.defaultTitle = defaultTitle
        self.backends = backends
    }

    var body: some View {
        let current = choice.map(name(of:)) ?? defaultTitle ?? ""
        SettingsRow(title, caption: detail) {
            PaperMenu(id: menuID, accessibilityName: title, items: items) {
                MenuTrigger(title: current, minWidth: 190)
            }
            .help("Choose a model")
            .accessibilityLabel("\(title): \(current)")
        }
    }

    private func items() -> [PaperMenuItem] {
        var list: [PaperMenuItem] = []
        if let defaultTitle {
            list.append(.action(defaultTitle, checked: choice == nil, id: "default") { choice = nil })
        }
        for backend in AIBackend.allCases {
            list.append(.header(backend.title))
            let options = options(for: backend)
            if options.isEmpty {
                list.append(.action("No models listed yet", enabled: false, id: "empty-" + backend.rawValue) {})
            }
            for option in options {
                list.append(
                    .action(
                        name(of: option), checked: option == choice,
                        id: backend.rawValue + "-" + option.model
                    ) { choice = option })
            }
        }
        return list
    }

    /// The current choice stays listed even before the CLI has reported its catalog, or when it
    /// no longer offers that model.
    private func options(for backend: AIBackend) -> [ModelChoice] {
        var result = backends.models(for: backend).map { ModelChoice(backend: backend, model: $0.id) }
        if let choice, choice.backend == backend, !result.contains(choice) { result.insert(choice, at: 0) }
        return result
    }

    private func name(of option: ModelChoice) -> String {
        backends.models(for: option.backend).first { $0.id == option.model }?.name
            ?? (option.model.isEmpty ? option.backend.title + " Default" : option.model)
    }
}

// MARK: - AI tools

private struct ToolsPage: View {
    let backends: AIBackends

    @Environment(\.theme) private var theme
    var body: some View {
        SettingsForm(page: .tools) {
            SettingsSection("Command-line tools") {
                ForEach(AIBackend.allCases) { backend in
                    ToolCard(backend: backend, status: backends.status(backend))
                }
                SettingsRow(
                    "Sign-in", caption: "No API keys are stored in Comet 42. Each tool uses its own sign-in."
                ) {
                    Button {
                        backends.refresh()
                    } label: {
                        Label("Check Again", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(InkButtonStyle())
                }
            }
        }
    }
}

// MARK: - Presets

private struct PresetsPage: View {
    let controller: CometController
    let hotKeys: HotKeyCenter
    @State private var selection: UUID?
    @State private var confirmsRestore = false

    private var store: PresetStore { controller.presets }

    @Environment(\.theme) private var theme
    var body: some View {
        VStack(spacing: 0) {
            PageHeader(page: .presets)
            HStack(alignment: .top, spacing: 18) {
                presetList
                    .frame(minWidth: 200, idealWidth: 230, maxWidth: 260)
                editor
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.leading, SettingsLayout.inset)
            .padding(.top, 16)
        }
        .onAppear {
            takeRequestedPreset()
            if selection == nil { selection = store.presets.first?.id }
        }
        .onChange(of: controller.presetToEdit) { takeRequestedPreset() }
        .confirmationDialog(
            "Replace all presets with the built-in set?", isPresented: $confirmsRestore
        ) {
            Button("Restore Defaults", role: .destructive) {
                store.restoreDefaults()
                selection = store.presets.first?.id
            }
        } message: {
            Text("Your edits, added presets and order will be lost.")
        }
    }

    private var presetList: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach(Array(store.presets.enumerated()), id: \.element.id) { index, preset in
                    HStack(spacing: 8) {
                        IconTile(symbol: preset.symbol, tone: tone(for: preset), size: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(preset.name).lineLimit(1).foregroundStyle(theme.text)
                            if preset.transformsText {
                                Text("Rewrites").retroLabel(9).foregroundStyle(theme.teal)
                            }
                        }
                        Spacer(minLength: 4)
                        if index < 9 {
                            Text("⌘\(index + 1)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                    .padding(.vertical, 2)
                    .retroRowSelection(preset.id == selection)
                    .tag(preset.id)
                    .contextMenu { rowMenu(preset) }
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(index < 9 ? "Shortcut Command \(index + 1)" : "")
                    .accessibilityAction(named: "Move up") { store.move(id: preset.id, by: -1) }
                    .accessibilityAction(named: "Move down") { store.move(id: preset.id, by: 1) }
                }
                .onMove { store.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            SettingsRule()
            HStack(spacing: 2) {
                BarButton(symbol: "plus", label: "Add preset") { add() }
                BarButton(symbol: "minus", label: "Delete preset") { delete() }
                    .disabled(selection == nil)
                BarButton(symbol: "plus.square.on.square", label: "Duplicate preset") { duplicate() }
                    .disabled(selection == nil)
                SettingsRule(vertical: true).frame(height: 16).padding(.horizontal, 4)
                BarButton(symbol: "arrow.up", label: "Move preset up (⌥⌘↑)") {
                    if let selection { store.move(id: selection, by: -1) }
                }
                .disabled(selection == nil || selection.flatMap(store.index(of:)) == 0)
                .keyboardShortcut(.upArrow, modifiers: [.command, .option])
                BarButton(symbol: "arrow.down", label: "Move preset down (⌥⌘↓)") {
                    if let selection { store.move(id: selection, by: 1) }
                }
                .disabled(
                    selection == nil
                        || selection.flatMap(store.index(of:)) == store.presets.count - 1)
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
                Spacer(minLength: 0)
                PaperMenu(id: "presets-more", accessibilityName: "More preset actions", items: moreItems) {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .help("More")
                .accessibilityLabel("More preset actions")
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
        .settingsCardChrome()
        .padding(.bottom, 20)
    }

    private func moreItems() -> [PaperMenuItem] {
        [
            .action("Show Presets File", symbol: "doc.text.magnifyingglass") {
                NSWorkspace.shared.activateFileViewerSelecting([store.fileWritingIfMissing()])
            },
            .divider("presets-more-divider"),
            .action("Restore Defaults…", symbol: "arrow.counterclockwise") { confirmsRestore = true }
        ]
    }

    @ViewBuilder
    private var editor: some View {
        if let selection, let preset = store.preset(id: selection) {
            PresetEditor(
                preset: preset, index: store.index(of: selection) ?? 0,
                tone: tone(for: preset), backends: controller.backends, hotKeys: hotKeys,
                takenShortcuts: takenShortcuts(except: selection)
            ) { store.upsert($0) }
            .id(selection)
        } else {
            VStack(spacing: 10) {
                Image(systemName: "wand.and.sparkles")
                    .font(.system(size: 34)).foregroundStyle(theme.textSecondary)
                    .accessibilityHidden(true)
                if store.presets.isEmpty {
                    Text("No presets. Add one with +.").font(.headline).foregroundStyle(theme.text)
                } else {
                    Text("Select a preset to edit it").font(.headline).foregroundStyle(theme.text)
                    Text("Reorder by dragging, with ↑ ↓ below, or ⌥⌘↑ / ⌥⌘↓.")
                        .font(.callout).foregroundStyle(theme.textSecondary)
                }
            }
            .padding(.trailing, SettingsLayout.inset)
        }
    }

    @ViewBuilder
    private func rowMenu(_ preset: Preset) -> some View {
        Button("Move Up") { store.move(id: preset.id, by: -1) }
        Button("Move Down") { store.move(id: preset.id, by: 1) }
        Divider()
        Button("Move to Top") { store.moveToStart(id: preset.id) }
        Button("Move to Bottom") { store.moveToEnd(id: preset.id) }
        Divider()
        Button("Duplicate") {
            selection = preset.id
            duplicate()
        }
        Button("Delete", role: .destructive) {
            selection = preset.id
            delete()
        }
    }

    /// Every shortcut already in use, so a preset cannot take one that would never fire.
    private func takenShortcuts(except id: UUID) -> [HotKeyChord: String] {
        var taken = [controller.settings.hotKey: "Open Comet 42"]
        for preset in store.presets where preset.id != id {
            if let chord = preset.hotKey { taken[chord] = preset.name }
        }
        return taken
    }

    private func tone(for preset: Preset) -> IconTile.Tone {
        preset.transformsText ? .rust : .teal
    }

    private func add() {
        let preset = Preset(name: "New Preset", symbol: "sparkles", instructions: "")
        store.upsert(preset)
        selection = preset.id
    }

    private func duplicate() {
        guard let selection, let original = store.preset(id: selection) else { return }
        var copy = original
        copy.id = UUID()
        copy.name = original.name + " Copy"
        store.upsert(copy)
        if let from = store.index(of: copy.id), let to = store.index(of: original.id) {
            store.move(fromOffsets: IndexSet(integer: from), toOffset: to + 1)
        }
        self.selection = copy.id
    }

    private func delete() {
        guard let selection, let index = store.index(of: selection) else { return }
        store.delete(id: selection)
        let next = min(index, store.presets.count - 1)
        self.selection = next >= 0 ? store.presets[next].id : nil
    }

    private func takeRequestedPreset() {
        guard let id = controller.presetToEdit else { return }
        selection = id
        controller.presetToEdit = nil
    }
}

private struct BarButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
        }
        .buttonStyle(IconButtonStyle(size: 12))
        .help(label)
        .accessibilityLabel(label)
    }
}

private struct PresetEditor: View {
    @State var preset: Preset
    let index: Int
    let tone: IconTile.Tone
    let backends: AIBackends
    let hotKeys: HotKeyCenter
    let takenShortcuts: [HotKeyChord: String]
    let onSave: (Preset) -> Void
    @State private var showsSymbols = false
    @State private var shortcutClash: String?

    @Environment(\.theme) private var theme
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsLayout.sectionSpacing) {
                SettingsSection("Name and icon") {
                    HStack(spacing: 14) {
                        Button {
                            showsSymbols = true
                        } label: {
                            IconTile(symbol: preset.symbol, tone: tone, size: 44)
                        }
                        .buttonStyle(.plain)
                        .help("Choose an icon")
                        .accessibilityLabel("Icon: \(SymbolPicker.readableName(preset.symbol)). Choose an icon")
                        .paperPopover(isPresented: $showsSymbols, arrowEdge: .bottom) {
                            SymbolPicker(selection: $preset.symbol) { showsSymbols = false }
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("Name", text: $preset.name, prompt: Text("Preset name"))
                                .font(.title3.weight(.semibold))
                                .paperField()
                                .labelsHidden()
                                .accessibilityLabel("Preset name")
                            Text(index < 9 ? "Panel key ⌘\(index + 1)" : "No panel key (only the first nine get one)")
                                .font(.caption).foregroundStyle(theme.textSecondary)
                        }
                    }
                }

                SettingsSection("Instructions") {
                    Text("\(preset.instructions.count) characters")
                        .font(.caption).foregroundStyle(theme.textSecondary).monospacedDigit()
                } content: {
                    VStack(alignment: .leading, spacing: 6) {
                        InstructionsEditor(text: $preset.instructions)
                        SettingsNote("Tell the model what to do with the selected text, pasted text or screenshot.")
                    }
                }

                SettingsSection("Global shortcut") {
                    VStack(alignment: .leading, spacing: 8) {
                        SettingsRow(
                            "Run from any app",
                            caption: "Select text anywhere and press it. No panel opens if the result replaces the selection directly."
                        ) {
                            HStack(spacing: 4) {
                                HotKeyRecorder(chord: preset.hotKey, hotKeys: hotKeys) { chord in
                                    if let owner = takenShortcuts[chord] {
                                        shortcutClash = "\(chord.displayString) is already used by \(owner)."
                                    } else {
                                        shortcutClash = nil
                                        preset.hotKey = chord
                                    }
                                }
                                if preset.hotKey != nil {
                                    Button {
                                        preset.hotKey = nil
                                        shortcutClash = nil
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                    }
                                    .buttonStyle(IconButtonStyle(size: 13))
                                    .help("Remove shortcut")
                                    .accessibilityLabel("Remove shortcut")
                                }
                            }
                        }
                        if let shortcutClash {
                            ErrorLabel(shortcutClash, size: 12)
                        }
                    }
                }

                SettingsSection("Behaviour") {
                    DescribedToggle(
                        title: "Rewrite the text",
                        detail: "Returns only the new text, so it can replace your selection. "
                            + "Turn off for explanations and summaries.",
                        isOn: $preset.transformsText)
                    SettingsRow("When it finishes") {
                        PaperMenu(id: "preset-delivery", accessibilityName: "When it finishes", items: deliveryItems) {
                            MenuTrigger(title: preset.delivery.title, minWidth: 190)
                        }
                        .accessibilityLabel("When it finishes: \(preset.delivery.title)")
                    }
                    .disabled(!preset.transformsText)
                    .opacity(preset.transformsText ? 1 : 0.55)
                    DescribedToggle(
                        title: "Highlight what changed",
                        detail: "Marks the words the result added or removed.",
                        isOn: $preset.showsDiff)
                    .disabled(!preset.transformsText)
                    .opacity(preset.transformsText ? 1 : 0.55)
                    ModelPicker(
                        title: "Model", detail: "Overrides the default preset model in Models",
                        menuID: "preset-model", choice: $preset.model, defaultTitle: "Default preset model",
                        backends: backends)
                }
            }
            .padding(.trailing, SettingsLayout.inset)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onChange(of: preset) { onSave(preset) }
    }

    private func deliveryItems() -> [PaperMenuItem] {
        Preset.Delivery.allCases.map { delivery in
            .action(delivery.title, checked: preset.delivery == delivery, id: delivery.rawValue) {
                preset.delivery = delivery
            }
        }
    }
}

/// The preset's instructions: a multi-line well, with a placeholder while it's empty.
private struct InstructionsEditor: View {
    @Binding var text: String
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
        TextEditor(text: $text)
            .font(.system(size: 12.5))
            .foregroundStyle(theme.text)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 4)
            .padding(.vertical, 6)
            // Long instructions scroll inside the well, so Behaviour stays in reach below.
            .frame(minHeight: 170, idealHeight: 240, maxHeight: 360)
            .background(theme.well, in: shape)
            .overlay { shape.strokeBorder(theme.chipBorder, lineWidth: 1) }
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text("Describe what to do with the text.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel("Instructions")
    }
}

/// A grid of fitting SF Symbols, plus a field for any other symbol name.
private struct SymbolPicker: View {
    @Binding var selection: String
    @Environment(\.theme) private var theme
    let onDone: () -> Void
    @State private var custom = ""

    private static let symbols = [
        "wand.and.sparkles", "sparkles", "textformat.abc", "textformat", "pencil", "pencil.line",
        "highlighter", "text.quote", "text.alignleft", "text.line.3.summary", "list.bullet",
        "list.number", "tablecells", "envelope", "paperplane", "bubble.left", "bubble.left.and.text.bubble.right",
        "quote.bubble", "lightbulb", "graduationcap", "book", "magnifyingglass", "translate",
        "globe", "briefcase", "face.smiling", "heart", "hand.thumbsup", "star", "bolt",
        "arrow.down.right.and.arrow.up.left", "arrow.up.left.and.arrow.down.right", "scissors",
        "checkmark.seal", "exclamationmark.bubble", "questionmark.circle", "doc.text",
        "doc.text.magnifyingglass", "text.viewfinder", "photo", "chart.bar", "number",
        "chevron.left.forwardslash.chevron.right", "terminal", "calendar", "clock", "person",
        "person.2", "megaphone", "tag"
    ]

    /// "wand.and.sparkles" → "Wand and sparkles", for VoiceOver and tooltips.
    static func readableName(_ symbol: String) -> String {
        let words = symbol.replacingOccurrences(of: ".", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 6), count: 8), spacing: 6) {
                ForEach(Self.symbols, id: \.self) { symbol in
                    let selected = selection == symbol
                    let shape = RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    Button {
                        selection = symbol
                        onDone()
                    } label: {
                        Image(systemName: symbol)
                            .font(.system(size: 15))
                            .foregroundStyle(selected ? theme.accent : theme.text)
                            .frame(width: 32, height: 32)
                            .background(shape.fill(selected ? theme.surfaceHover : theme.surface))
                            .overlay {
                                shape.strokeBorder(
                                    selected ? theme.accent : theme.border, lineWidth: selected ? 1.5 : 1)
                            }
                            .contentShape(shape)
                    }
                    .buttonStyle(.plain)
                    .help(Self.readableName(symbol))
                    .accessibilityLabel(Self.readableName(symbol))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            HStack(spacing: 8) {
                TextField("Other SF Symbol name", text: $custom, prompt: Text("Other SF Symbol name"))
                    .paperField()
                    .labelsHidden()
                    .accessibilityLabel("Other SF Symbol name")
                    .onSubmit(applyCustom)
                Button("Use", action: applyCustom)
                    .buttonStyle(InkButtonStyle())
                    .disabled(NSImage(systemSymbolName: custom, accessibilityDescription: nil) == nil)
            }
        }
        .padding(14)
        .frame(width: 330)
    }

    private func applyCustom() {
        guard NSImage(systemSymbolName: custom, accessibilityDescription: nil) != nil else { return }
        selection = custom
        onDone()
    }
}

// MARK: - Permissions

private struct PermissionsPage: View {
    let controller: CometController
    @State private var screenRecordingAllowed = CGPreflightScreenCaptureAccess()

    @Environment(\.theme) private var theme
    var body: some View {
        SettingsForm(page: .permissions) {
            SettingsSection("Required") {
                PermissionRow(
                    symbol: "accessibility", title: "Accessibility",
                    detail: "Lets Comet 42 read the text you select in other apps and paste results back. "
                        + "Nothing is read until you press the shortcut.",
                    status: controller.accessibilityTrusted ? .allowed : .notAllowed(required: true)
                ) {
                    if !controller.accessibilityTrusted {
                        Button("Open Accessibility Settings") {
                            Permissions.ensureAccessibility()
                            Permissions.openAccessibilitySettings()
                        }
                        .buttonStyle(StampButtonStyle())
                        .padding(.top, 4)
                    }
                }
            }
            SettingsSection("Optional") {
                PermissionRow(
                    symbol: "camera.viewfinder", title: "Screen Recording",
                    detail: "Lets the Capture button take the part of the screen you pick. macOS asks for it "
                        + "the first time you use Capture. Without it, paste screenshots instead.",
                    status: screenRecordingAllowed ? .allowed : .notAllowed(required: false)
                ) {}
            }
            SettingsSection("No permission needed") {
                PermissionRow(
                    symbol: "doc.on.clipboard", title: "Clipboard",
                    detail: "Comet 42 watches only when the clipboard changes, so it can offer a fresh "
                        + "screenshot. When it borrows the clipboard to copy or paste, it puts your "
                        + "content back afterwards.",
                    status: nil
                ) {}
            }
        }
        .onAppear {
            controller.refreshAccessibilityTrust()
            screenRecordingAllowed = CGPreflightScreenCaptureAccess()
        }
    }
}

private struct PermissionRow<Actions: View>: View {
    enum Status: Equatable {
        case allowed
        case notAllowed(required: Bool)
    }

    let symbol: String
    let title: String
    let detail: String
    let status: Status?
    @ViewBuilder let actions: Actions
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(symbol: symbol, tone: .teal, size: 34)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title).font(.headline).foregroundStyle(theme.text)
                    Spacer()
                    switch status {
                    case .allowed:
                        StatusBadge(text: "Allowed", color: theme.teal)
                    case .notAllowed(let required):
                        StatusBadge(text: "Not allowed", color: required ? theme.warning : theme.textSecondary)
                    case nil:
                        EmptyView()
                    }
                }
                Text(detail)
                    .font(.callout).foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                actions
            }
        }
    }
}

// MARK: - About

private struct AboutPage: View {
    let updates: UpdateChecker

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    @Environment(\.theme) private var theme
    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 14) {
                    Spacer(minLength: 0)
                    hero
                    Text("Comet 42")
                        .retroTitle(44)
                        .padding(.top, 8)
                    Text("Version \(version)").retroLabel(11).foregroundStyle(theme.teal)
                    Text("Ask about selected text, pasted content or screenshots, using your Claude or Codex CLI.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(theme.textSecondary)
                        .frame(maxWidth: 380)
                    updateStatus
                        .padding(.top, 4)
                    Spacer(minLength: 24)
                    Text("Open source under the GNU AGPL-3.0")
                        .retroLabel(9.5).foregroundStyle(theme.textSecondary)
                }
                .padding(.horizontal, SettingsLayout.inset)
                .padding(.top, 28)
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    /// A striped sun setting behind the horizon, the stripe laid flush under it, and the icon
    /// standing in front, low over the horizon.
    private var hero: some View {
        let sun: CGFloat = 220
        let risen: CGFloat = 120
        return ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                StripedSun()
                    .frame(width: sun, height: sun)
                    .frame(width: sun, height: risen, alignment: .top)
                    .clipped()
                StripeRule(height: 8).frame(width: 320)
            }
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 96, height: 96)
                .printShadow(offset: 3)
                .padding(.bottom, 2)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var updateStatus: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                switch updates.state {
                case .checking:
                    LoadingLabel("Checking for updates…")
                case .upToDate:
                    Label("Comet 42 is up to date", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(theme.teal)
                case .available(let release):
                    Label("Version \(release.version) is available", systemImage: "arrow.down.circle.fill")
                        .foregroundStyle(theme.accent)
                case .downloading(let version, _):
                    Text("Downloading version \(version)…").foregroundStyle(theme.textSecondary)
                case .installing(let version):
                    LoadingLabel("Installing version \(version). Comet 42 will reopen…")
                case .failed(let message, _):
                    ErrorLabel(message)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: 420)
                case .idle:
                    EmptyView()
                }
            }
            if case .downloading(_, let progress) = updates.state {
                ProgressView(value: progress)
                    .frame(width: 260)
                    .accessibilityLabel("Download progress")
            }
            HStack(spacing: 10) {
                switch updates.state {
                case .available(let release):
                    Button("Install and Relaunch") { updates.install() }
                        .buttonStyle(StampButtonStyle())
                        .help("Downloads the update, checks its signature, replaces this copy and reopens it")
                    Button("What’s New") { NSWorkspace.shared.open(release.page) }
                        .buttonStyle(InkButtonStyle())
                case .downloading:
                    Button("Cancel") { updates.cancelInstall() }
                        .buttonStyle(InkButtonStyle())
                case .failed(_, let page?):
                    Button("Download from GitHub") { NSWorkspace.shared.open(page) }
                        .buttonStyle(StampButtonStyle())
                    Button("Try Again") { Task { await updates.check() } }
                        .buttonStyle(InkButtonStyle())
                case .installing, .checking:
                    EmptyView()
                default:
                    Button("Check Now") { Task { await updates.check() } }
                        .buttonStyle(InkButtonStyle())
                        .disabled(updates.currentVersion == nil)
                }
            }
        }
        .font(.callout)
    }
}
