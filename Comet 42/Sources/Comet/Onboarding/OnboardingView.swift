import AppKit
import SwiftUI

/// First-run setup: what Comet 42 is, its AI tools, the Accessibility permission, the shortcut.
struct OnboardingView: View {
    let controller: CometController
    let hotKeys: HotKeyCenter
    let applyHotKey: () -> Bool
    let onFinish: (_ tryIt: Bool) -> Void

    private enum Step: Int, CaseIterable {
        case welcome
        case tools
        case permission
        case shortcut

        /// The steps after the welcome page, numbered 1–3 in their headers and the footer dots.
        static let numbered: [Step] = [.tools, .permission, .shortcut]
    }

    @State private var step = Step.welcome
    @State private var hotKeyFailed = false
    @State private var launchesAtLogin = LaunchAtLogin.isEnabled
    @State private var loginError: String?
    @Environment(\.theme) private var theme

    private var settings: AppSettings { controller.settings }
    private var anyToolReady: Bool { AIBackend.allCases.contains { controller.backends.status($0).isReady } }

    var body: some View {
        VStack(spacing: 0) {
            if step == .welcome {
                ScrollView {
                    welcome.frame(maxWidth: .infinity, alignment: .top)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                // A tall step scrolls rather than running under the footer.
                ScrollView {
                    Group {
                        switch step {
                        case .welcome: EmptyView()
                        case .tools: tools
                        case .permission: permission
                        case .shortcut: shortcut
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 36)
                    .padding(.top, 44)
                    .padding(.bottom, 20)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            Rectangle().fill(theme.border).frame(height: 1)
            footer
        }
        .frame(width: 600, height: 520)
        .foregroundStyle(theme.text)
        .background(RetroBackground(kind: .window))
        // The title bar is transparent; its safe area would otherwise push the footer off the bottom.
        .ignoresSafeArea()
    }

    // MARK: - Steps

    private var welcome: some View {
        VStack(spacing: 14) {
            // The hero: a comet over a striped sun setting into a halftone field.
            ZStack(alignment: .topLeading) {
                RetroBackground(kind: .scene)
                CometMark(size: 64)
                    .offset(x: 120, y: 58)
            }
            .frame(height: 220)
            .clipped()
            Text("Welcome to Comet 42")
                .retroTitle(36)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 4)
            Text("Ask AI about anything on your screen without leaving the app you're in.")
                .font(.title3)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
            VStack(alignment: .leading, spacing: 11) {
                Feature(symbol: "text.cursor", text: "Select text, paste content or capture part of the screen")
                Feature(symbol: "wand.and.sparkles", text: "Ask a question, or run a preset like Improve Writing")
                Feature(symbol: "arrow.uturn.left.circle", text: "Replace your selection with the result, in place")
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
    }

    private var tools: some View {
        StepLayout(
            number: 1, title: "Connect an AI tool",
            detail: "Comet 42 uses the Claude or Codex command-line tool you sign in to. It never asks for an API key. You need at least one showing Ready."
        ) {
            VStack(spacing: 10) {
                SettingsCard {
                    ForEach(AIBackend.allCases) { backend in
                        ToolCard(backend: backend, status: controller.backends.status(backend))
                    }
                }
                HStack {
                    Spacer()
                    // The main action here until a tool is ready; then Continue takes the stamp.
                    if anyToolReady {
                        checkAgain.buttonStyle(InkButtonStyle())
                    } else {
                        checkAgain.buttonStyle(StampButtonStyle())
                    }
                }
            }
        }
    }

    private var checkAgain: some View {
        Button {
            controller.backends.refresh()
        } label: {
            Label("Check Again", systemImage: "arrow.clockwise")
        }
    }

    private var permission: some View {
        StepLayout(
            number: 2, title: "Allow Accessibility",
            detail: "macOS asks for this so Comet 42 can read the text you select and paste results back. Nothing is read until you press the shortcut."
        ) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    IconTile(symbol: "accessibility", tone: .teal, size: 36)
                    Text("Accessibility").font(.headline)
                    Spacer()
                    if controller.accessibilityTrusted {
                        StatusBadge(text: "Allowed", color: theme.teal)
                    } else {
                        StatusBadge(text: "Not allowed", color: theme.warning)
                    }
                }
                if !controller.accessibilityTrusted {
                    Button("Open Accessibility Settings") {
                        Permissions.ensureAccessibility()
                        Permissions.openAccessibilitySettings()
                    }
                    .buttonStyle(StampButtonStyle())
                    Text("Turn on **Comet 42** in the list. This page updates by itself.")
                        .font(.callout).foregroundStyle(theme.textSecondary)
                }
                Rectangle().fill(theme.border).frame(height: 1).padding(.vertical, 4)
                Label {
                    Text("The **Capture** button asks for Screen Recording the first time you use it. That one is optional.")
                        .font(.callout).foregroundStyle(theme.textSecondary)
                } icon: {
                    Image(systemName: "camera.viewfinder").foregroundStyle(theme.teal)
                }
            }
        }
        .onAppear { controller.refreshAccessibilityTrust() }
    }

    private var shortcut: some View {
        @Bindable var settings = settings
        return StepLayout(
            number: 3, title: "Pick your shortcut",
            detail: "Press it in any app to open Comet 42. Other apps, such as Raycast, ChatGPT and Spotlight alternatives, often use ⌥Space too. If yours clashes, pick another shortcut."
        ) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Open Comet 42")
                    Spacer()
                    HotKeyRecorder(chord: settings.hotKey, hotKeys: hotKeys) { chord in
                        settings.hotKey = chord
                        hotKeyFailed = !applyHotKey()
                    }
                }
                if hotKeyFailed {
                    ErrorLabel("Another app already uses that shortcut. Pick a different one.", size: 12)
                }
                Rectangle().fill(theme.border).frame(height: 1)
                // The same switch and wording as Settings → General.
                DescribedToggle(
                    title: "Open at login",
                    detail: "Starts Comet 42 in the menu bar when you log in, so the shortcut always works.",
                    isOn: $launchesAtLogin)
                .onChange(of: launchesAtLogin) {
                    loginError = LaunchAtLogin.set(launchesAtLogin)
                    if loginError != nil { launchesAtLogin = LaunchAtLogin.isEnabled }
                }
                if let loginError {
                    ErrorLabel(loginError, size: 12)
                }
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            // One dot per numbered step; the welcome page comes before them.
            if step != .welcome {
                HStack(spacing: 6) {
                    ForEach(Step.numbered, id: \.rawValue) { item in
                        if item == step {
                            Capsule().fill(theme.accent).frame(width: 20, height: 7)
                        } else {
                            Circle().strokeBorder(theme.textSecondary, lineWidth: 1)
                                .frame(width: 7, height: 7)
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(step.rawValue) of \(Step.numbered.count)")
            }
            Spacer()
            if step != .welcome {
                Button("Back") { move(-1) }
                    .buttonStyle(InkButtonStyle())
            }
            if step == .shortcut {
                Button("Done") { onFinish(false) }
                    .buttonStyle(InkButtonStyle())
                Button("Try It Now") { onFinish(true) }
                    .buttonStyle(StampButtonStyle())
                    .keyboardShortcut(.defaultAction)
            } else if nextIsMainAction {
                Button(nextTitle) { move(1) }
                    .buttonStyle(StampButtonStyle())
                    .keyboardShortcut(.defaultAction)
            } else {
                // "Later" and "Continue Anyway" skip ahead; the stamp stays on the step's own action.
                Button(nextTitle) { move(1) }
                    .buttonStyle(InkButtonStyle())
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(theme.floor)
    }

    private var nextTitle: String {
        switch step {
        case .welcome: return "Get Started"
        case .tools: return anyToolReady ? "Continue" : "Continue Anyway"
        case .permission: return controller.accessibilityTrusted ? "Continue" : "Later"
        case .shortcut: return "Done"
        }
    }

    private var nextIsMainAction: Bool {
        switch step {
        case .tools: return anyToolReady
        case .permission: return controller.accessibilityTrusted
        case .welcome, .shortcut: return true
        }
    }

    private func move(_ offset: Int) {
        guard let next = Step(rawValue: step.rawValue + offset) else { return }
        withAnimation(.easeInOut(duration: 0.2)) { step = next }
    }
}

private struct Feature: View {
    let symbol: String
    let text: String
    @Environment(\.theme) private var theme

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: symbol).foregroundStyle(theme.teal).frame(width: 22)
        }
        .font(.body)
    }
}

private struct StepLayout<Content: View>: View {
    let number: Int
    let title: String
    let detail: String
    @ViewBuilder let content: Content
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Step \(number) of 3")
                    .retroLabel(10.5, weight: .bold)
                    .foregroundStyle(theme.accent)
                Text(title)
                    .retroTitle(30)
                    .accessibilityAddTraits(.isHeader)
                StripeRule(height: 5).frame(width: 64)
                Text(detail)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content
        }
    }
}
