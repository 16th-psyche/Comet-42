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
                welcome.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                Group {
                    switch step {
                    case .welcome: EmptyView()
                    case .tools: tools
                    case .permission: permission
                    case .shortcut: shortcut
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.horizontal, 36)
                .padding(.top, 44)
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
            // The hero: a comet over a striped sun and a neon grid floor.
            ZStack(alignment: .topLeading) {
                RetroBackground(kind: .scene)
                CometMark(size: 64)
                    .offset(x: 120, y: 58)
            }
            .frame(height: 220)
            .clipped()
            Text("Welcome to Comet 42")
                .retroLabel(24, weight: .heavy)
                .foregroundStyle(theme.headline)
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
                ForEach(AIBackend.allCases) { backend in
                    ToolCard(backend: backend, status: controller.backends.status(backend))
                        .padding(12)
                        .background(theme.surface, in: RoundedRectangle(cornerRadius: 10))
                        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(theme.border, lineWidth: 1) }
                }
                HStack {
                    Spacer()
                    Button {
                        controller.backends.refresh()
                    } label: {
                        Label("Check Again", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(NeonButtonStyle())
                }
            }
        }
    }

    private var permission: some View {
        StepLayout(
            number: 2, title: "Allow Accessibility",
            detail: "macOS asks for this so Comet 42 can read the text you select and paste results back. Nothing is read until you press the shortcut."
        ) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    IconTile(symbol: "accessibility", tone: .cyan, size: 36)
                    Text("Accessibility").font(.headline)
                    Spacer()
                    if controller.accessibilityTrusted {
                        StatusBadge(text: "Allowed", color: theme.cyan)
                    } else {
                        StatusBadge(text: "Not allowed yet", color: theme.warning)
                    }
                }
                if !controller.accessibilityTrusted {
                    Button("Open Accessibility Settings") {
                        Permissions.ensureAccessibility()
                        Permissions.openAccessibilitySettings()
                    }
                    .buttonStyle(SunsetButtonStyle())
                    Text("Turn on **Comet 42** in the list. This page updates by itself.")
                        .font(.callout).foregroundStyle(theme.textSecondary)
                }
                Rectangle().fill(theme.border).frame(height: 1).padding(.vertical, 4)
                Label {
                    Text("The **Capture** button asks for Screen Recording the first time you use it. That one is optional.")
                        .font(.callout).foregroundStyle(theme.textSecondary)
                } icon: {
                    Image(systemName: "camera.viewfinder").foregroundStyle(theme.cyan)
                }
            }
        }
        .onAppear { controller.refreshAccessibilityTrust() }
    }

    private var shortcut: some View {
        @Bindable var settings = settings
        return StepLayout(
            number: 3, title: "Pick your shortcut",
            detail: "Press it in any app to open Comet 42. Choose one that no other app uses. Raycast, ChatGPT and Spotlight alternatives often take ⌥Space."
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
                    Label("Another app already uses that shortcut. Pick a different one.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(theme.warning)
                }
                Rectangle().fill(theme.border).frame(height: 1)
                Toggle(isOn: $launchesAtLogin) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Open Comet 42 when you log in")
                        Text("So the shortcut always works.").font(.caption).foregroundStyle(theme.textSecondary)
                    }
                }
                .onChange(of: launchesAtLogin) {
                    loginError = LaunchAtLogin.set(launchesAtLogin)
                    if loginError != nil { launchesAtLogin = LaunchAtLogin.isEnabled }
                }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(theme.warning)
                }
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.rawValue) { item in
                    if item == step {
                        Capsule().fill(theme.sunset).frame(width: 20, height: 7)
                            .neonGlow(theme.magenta, radius: 4)
                    } else {
                        Circle().strokeBorder(theme.textSecondary.opacity(0.7), lineWidth: 1)
                            .frame(width: 7, height: 7)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Page \(step.rawValue + 1) of \(Step.allCases.count)")
            Spacer()
            if step != .welcome {
                Button("Back") { move(-1) }
                    .buttonStyle(NeonButtonStyle())
            }
            if step == .shortcut {
                Button("Done") { onFinish(false) }
                    .buttonStyle(NeonButtonStyle())
                Button("Try It Now") { onFinish(true) }
                    .buttonStyle(SunsetButtonStyle())
                    .keyboardShortcut(.defaultAction)
            } else {
                Button(nextTitle) { move(1) }
                    .buttonStyle(SunsetButtonStyle())
                    .keyboardShortcut(.defaultAction)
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
            Image(systemName: symbol).foregroundStyle(theme.cyan).frame(width: 22)
                .neonGlow(theme.cyan, radius: 3)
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
                    .foregroundStyle(theme.magenta)
                Text(title)
                    .retroLabel(21, weight: .heavy)
                    .foregroundStyle(theme.headline)
                    .accessibilityAddTraits(.isHeader)
                SunsetRule(height: 1.5).frame(width: 64)
                Text(detail)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content
        }
    }
}
