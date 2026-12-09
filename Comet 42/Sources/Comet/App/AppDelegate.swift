import AppKit
import SwiftUI

@main
enum CometApp {
    static func main() {
        if CommandLine.arguments.contains("--print-default-presets") {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            print(String(decoding: try! encoder.encode(Preset.builtIns), as: UTF8.self))
            return
        }
        if CommandLine.arguments.contains("--demo") {
            DemoMode.run()
            return
        }
        if CommandLine.arguments.contains("--selftest") {
            SelfTest.run()
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
        _ = delegate
    }
}

/// The composition root: the one owner of every long-lived object.
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate,
    NSMenuItemValidation
{
    private let settings = AppSettings()
    private let hotKeys = HotKeyCenter()
    private let watcher = ClipboardWatcher()
    private let hud = HUDController()
    private var controller: CometController!
    private var panel: CometPanelController!
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private let updates = UpdateChecker()
    private var updateItem: NSMenuItem?
    /// The rule under the update line, shown and hidden with it.
    private var updateSeparator: NSMenuItem?

    private static let mainHotKeyID: UInt32 = 1
    /// Preset shortcuts take ids from here up, one per preset that has a shortcut.
    private static let presetHotKeyBase: UInt32 = 100
    private var presetHotKeyIDs: [UInt32] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let support = Self.supportDirectory()
        let backends = AIBackends(supportDirectory: support)
        backends.codexModels = settings.codexModels
        controller = CometController(
            settings: settings, presets: PresetStore(supportDirectory: support),
            backends: backends,
            history: ChatHistoryStore(supportDirectory: support), watcher: watcher, hud: hud)
        panel = CometPanelController(controller: controller)
        controller.panel = panel
        hud.textScale = { [settings] in settings.textScale }
        controller.openSettings = { [weak self] in self?.showSettings() }
        controller.updates = updates

        installMainMenu()
        installStatusItem()
        watcher.start()
        backends.refresh()
        // Asked once here (onboarding asks instead on a first run): a prompt from the hotkey would
        // steal focus and hide the panel.
        if settings.hasCompletedOnboarding, !Permissions.isAccessibilityTrusted {
            Permissions.ensureAccessibility()
        }
        let registered = applyHotKey()
        controller.presets.onChange = { [weak self] in self?.registerPresetHotKeys() }
        if settings.checksForUpdates { updates.start() }
        registerPresetHotKeys()
        if !settings.hasCompletedOnboarding {
            showOnboarding()
        } else if !registered {
            hud.show(
                "\(settings.hotKey.displayString) is taken by another app — pick one in Settings",
                tone: .danger)
        }
    }

    @discardableResult
    private func applyHotKey() -> Bool {
        hotKeys.register(id: Self.mainHotKeyID, chord: settings.hotKey) { [weak self] in
            self?.controller.toggle()
        }
    }

    /// Re-registered whenever presets change, so a removed or edited shortcut never lingers.
    private func registerPresetHotKeys() {
        presetHotKeyIDs.forEach(hotKeys.unregister(id:))
        presetHotKeyIDs = []
        for (index, preset) in controller.presets.presets.enumerated() {
            guard let chord = preset.hotKey, chord != settings.hotKey else { continue }
            let id = Self.presetHotKeyBase + UInt32(index)
            let presetID = preset.id
            hotKeys.register(id: id, chord: chord) { [weak self] in
                self?.controller.runPresetFromHotKey(presetID)
            }
            presetHotKeyIDs.append(id)
        }
    }

    private static func supportDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appending(path: "Comet", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    // MARK: - Menus

    /// An accessory app has no visible menu bar, but text fields still need ⌘C, ⌘V and ⌘A.
    private func installMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Settings…", action: #selector(showSettingsAction), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Comet 42", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        let paste = edit.addItem(withTitle: "Paste", action: #selector(smartPaste(_:)), keyEquivalent: "v")
        paste.target = self
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        // ⌘W and ⌘M need a menu to live in: an accessory app has none of its own.
        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Window")
        let close = window.addItem(withTitle: "Close Window", action: #selector(closeKeyWindow(_:)), keyEquivalent: "w")
        close.target = self
        let minimize = window.addItem(withTitle: "Minimize", action: #selector(minimizeKeyWindow(_:)), keyEquivalent: "m")
        minimize.target = self
        windowItem.submenu = window
        main.addItem(windowItem)
        NSApp.windowsMenu = window
        NSApp.mainMenu = main
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = CometGlyph.menuBarImage()
        let menu = NSMenu()
        menu.delegate = self
        let update = menu.addItem(withTitle: "", action: #selector(updateAction), keyEquivalent: "")
        update.target = self
        update.isHidden = true
        updateItem = update
        let updateRule = NSMenuItem.separator()
        updateRule.isHidden = true
        menu.addItem(updateRule)
        updateSeparator = updateRule
        let open = menu.addItem(withTitle: "Open Comet 42", action: #selector(openPanel), keyEquivalent: "")
        open.target = self
        menu.addItem(.separator())
        let settings = menu.addItem(withTitle: "Settings…", action: #selector(showSettingsAction), keyEquivalent: ",")
        settings.target = self
        let guide = menu.addItem(withTitle: "Setup Guide…", action: #selector(showOnboardingAction), keyEquivalent: "")
        guide.target = self
        let check = menu.addItem(withTitle: "Check AI Tools Again", action: #selector(recheck), keyEquivalent: "")
        check.target = self
        let checkUpdates = menu.addItem(
            withTitle: "Check for Updates…", action: #selector(checkForUpdatesAction), keyEquivalent: "")
        checkUpdates.target = self
        menu.addItem(.separator())
        let about = menu.addItem(withTitle: "About Comet 42", action: #selector(showAboutAction), keyEquivalent: "")
        about.target = self
        menu.addItem(withTitle: "Quit Comet 42", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    /// In the panel, ⌘V stages pictures, files and long text as chips; elsewhere it is plain paste.
    @objc private func smartPaste(_ sender: Any?) {
        guard NSApp.keyWindow is CometPanel else {
            NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: sender)
            return
        }
        guard let inline = controller.pasteFromClipboard() else { return }
        let editor = NSApp.keyWindow?.firstResponder as? NSTextView
        if let editor, editor.isEditable {
            editor.insertText(inline, replacementRange: editor.selectedRange())
        } else {
            controller.session.draft += inline
        }
    }

    /// The update line is rebuilt each time the menu opens, from the checker's latest answer.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let updateItem else { return }
        updateItem.isHidden = false
        defer { updateSeparator?.isHidden = updateItem.isHidden }
        switch updates.state {
        case .available(let release):
            updateItem.title = "Install Version \(release.version) and Relaunch"
            updateItem.image = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: nil)
        case .downloading(let version, let progress):
            updateItem.title = "Downloading Version \(version)… \(Int(progress * 100))%"
            updateItem.image = NSImage(systemSymbolName: "arrow.down.circle.dotted", accessibilityDescription: nil)
        case .installing(let version):
            updateItem.title = "Installing Version \(version)…"
            updateItem.image = NSImage(systemSymbolName: "arrow.down.circle.dotted", accessibilityDescription: nil)
        case .failed(_, .some):
            updateItem.title = "Update Failed: Download from GitHub…"
            updateItem.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
        default:
            updateItem.isHidden = true
        }
    }

    @objc private func updateAction() {
        switch updates.state {
        case .available: updates.install()
        case .failed(_, let page?): NSWorkspace.shared.open(page)
        default: break
        }
    }

    /// The panel hides rather than closes; Settings and the welcome window close for real.
    @objc private func closeKeyWindow(_ sender: Any?) {
        guard let window = NSApp.keyWindow else { return }
        if window is CometPanel {
            panel.hide()
        } else {
            window.performClose(sender)
        }
    }

    @objc private func minimizeKeyWindow(_ sender: Any?) {
        NSApp.keyWindow?.performMiniaturize(sender)
    }

    /// Only the Window menu depends on a window; the menu-bar items target this delegate too.
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(closeKeyWindow(_:)):
            return NSApp.keyWindow != nil
        case #selector(updateAction):
            switch updates.state {
            case .available, .failed(_, .some): return true
            default: return false
            }
        case #selector(checkForUpdatesAction):
            return !updates.isBusy
        case #selector(minimizeKeyWindow(_:)):
            guard let window = NSApp.keyWindow else { return false }
            return !(window is CometPanel) && window.styleMask.contains(.miniaturizable)
        default:
            return true
        }
    }

    @objc private func openPanel() {
        Task { await controller.summon() }
    }

    @objc private func recheck() {
        controller.backends.refresh()
    }

    @objc private func showSettingsAction() {
        showSettings()
    }

    /// Asks GitHub now, like About's Check Now, and shows the answer on the About page.
    @objc private func checkForUpdatesAction() {
        Task { await updates.check() }
        showSettings(page: .about)
    }

    @objc private func showAboutAction() {
        showSettings(page: .about)
    }

    private func showSettings(page: SettingsPage? = nil) {
        panel.hide()
        if let page { controller.settingsTab = page.rawValue }
        if settingsWindow == nil {
            let view = SettingsView(
                controller: controller, hotKeys: hotKeys,
                applyHotKey: { [weak self] in self?.applyHotKey() ?? false }, updates: updates)
            let window = NSWindow(contentViewController: NSHostingController(rootView: view.themed()))
            window.title = "Comet 42 Settings"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            // A unified toolbar is what gives the sidebar its full-height, System Settings look.
            window.toolbar = NSToolbar(identifier: "CometSettings")
            window.toolbarStyle = .unified
            window.titlebarAppearsTransparent = true
            window.backgroundColor = Theme.windowBackground
            // Each page names itself in its header, so the window title would only repeat it.
            window.titleVisibility = .hidden
            window.setContentSize(NSSize(width: 900, height: 640))
            window.isReleasedWhenClosed = false
            window.delegate = self
            // Opens where the reader last left it, at the size they chose.
            if !window.setFrameUsingName("CometSettings") { window.center() }
            window.setFrameAutosaveName("CometSettings")
            settingsWindow = window
        }
        // An accessory app's activation request is often refused; a regular one's is honoured,
        // and Settings then also shows in the Dock and ⌘-Tab while it is open.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
        settingsWindow?.orderFrontRegardless()
    }

    @objc private func showOnboardingAction() {
        showOnboarding()
    }

    private func showOnboarding() {
        panel.hide()
        if onboardingWindow == nil {
            let view = OnboardingView(
                controller: controller, hotKeys: hotKeys,
                applyHotKey: { [weak self] in self?.applyHotKey() ?? false },
                onFinish: { [weak self] tryIt in self?.finishOnboarding(tryIt: tryIt) })
            let window = NSWindow(contentViewController: NSHostingController(rootView: view.themed()))
            window.title = "Welcome to Comet 42"
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.backgroundColor = Theme.windowBackground
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            onboardingWindow = window
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        onboardingWindow?.makeKeyAndOrderFront(nil)
        onboardingWindow?.orderFrontRegardless()
    }

    private func finishOnboarding(tryIt: Bool) {
        settings.hasCompletedOnboarding = true
        onboardingWindow?.close()
        guard tryIt else { return }
        Task { await controller.summon() }
    }

    func windowWillClose(_ notification: Notification) {
        let closing = notification.object as? NSWindow
        if closing === onboardingWindow {
            // Closing the window is also an answer: it should not come back on every launch.
            settings.hasCompletedOnboarding = true
            onboardingWindow = nil
        } else if closing !== settingsWindow {
            return
        }
        // Back to menu-bar only once neither Settings nor onboarding is on screen.
        let stillOpen = [settingsWindow, onboardingWindow].contains {
            $0 != nil && $0 !== closing && $0?.isVisible == true
        }
        if !stillOpen { NSApp.setActivationPolicy(.accessory) }
    }
}
