//
//  ContentView.swift
//  Cheatly
//
//  Created by Hariharan Mudaliar on 07/10/25.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = AutoTyperViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            textEditorSection
            controlToolbar
            settingsSection
            permissionBanner
        }
        .padding(24)
        .frame(minWidth: 720, minHeight: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .alert("Accessibility Permission Required",
               isPresented: $viewModel.shouldShowAccessibilityAlert) {
            Button("Open Settings", role: .none) {
                AccessibilityPermissionManager.openAccessibilityPreferences()
            }
            Button("Dismiss", role: .cancel) {
                viewModel.refreshPermissionStatus()
            }
        } message: {
            Text("Cheatly needs Accessibility permission to type on your behalf. Open System Settings → Privacy & Security → Accessibility and enable Cheatly.")
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(statusTitle)
                    .font(.title2.weight(.semibold))
                Text(statusSubtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if viewModel.totalCommands > 0 {
                VStack(alignment: .trailing, spacing: 6) {
                    ProgressView(value: Double(viewModel.charactersTyped), total: Double(viewModel.totalCommands))
                        .frame(width: 200)
                    Text("\(viewModel.charactersTyped)/\(viewModel.totalCommands) steps")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var textEditorSection: some View {
        GroupBox("Script") {
            TextEditor(text: $viewModel.textToType)
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 220)
        }
    }

    private var controlToolbar: some View {
        HStack(spacing: 12) {
            Button(action: viewModel.togglePlayback) {
                Label(viewModel.primaryButtonLabel, systemImage: viewModel.primaryButtonIcon)
                    .frame(minWidth: 90)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.space, modifiers: [])
            .disabled(primaryButtonDisabled)

            Button(action: viewModel.restart) {
                Label("Restart", systemImage: "gobackward")
            }
            .disabled(viewModel.totalCommands == 0)

            Button(action: viewModel.stop) {
                Label("Stop", systemImage: "stop.fill")
            }
            .disabled(viewModel.state == .idle)

            Divider()

            Button(action: viewModel.pasteFromClipboard) {
                Label("Paste", systemImage: "doc.on.clipboard")
            }

            Menu {
                Button("Python loop") {
                    viewModel.applySample(SampleSnippets.pythonLoop)
                }
                Button("Swift greeting") {
                    viewModel.applySample(SampleSnippets.swiftExample)
                }
                Button("Instructions blurb") {
                    viewModel.applySample(SampleSnippets.plainText)
                }
            } label: {
                Label("Samples", systemImage: "text.badge.plus")
            }

            Button(role: .destructive, action: viewModel.clearText) {
                Label("Clear", systemImage: "trash")
            }

            Spacer()

            Text(viewModel.progressMessage)
                .font(.headline)
                .monospacedDigit()
                .foregroundStyle(.secondary)

            VStack(alignment: .trailing, spacing: 2) {
                Text("Global Play/Pause")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(viewModel.globalShortcutDescription)
                    .font(.caption.monospaced())
                    .foregroundStyle(.primary)
            }
        }
    }

    private var settingsSection: some View {
        GroupBox("Typing Preferences") {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Speed")
                        Spacer()
                        let speedLabel = "\(Int(viewModel.settings.charactersPerSecond)) chars/s"
                        Text(viewModel.settings.vmwareCompatibilityMode ? "\(speedLabel) · VMware slow mode" : speedLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: settingsBinding(\.charactersPerSecond), in: 1...30, step: 1)
                }

                Toggle(isOn: settingsBinding(\.codeFriendlyMode)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Code-friendly pair handling")
                        Text("Skip redundant closing braces, brackets, and quotes when editors auto-complete them.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: settingsBinding(\.skipPythonAutoIndent)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Python auto-indentation guard")
                        Text("Avoid duplicating indentation when editors insert spaces after a colon.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: settingsBinding(\.vmwareCompatibilityMode)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("VMware compatibility mode")
                        Text("Adds start-up and per-key pauses so remote Windows sessions keep up with the keystrokes.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack {
                    Stepper(value: settingsBinding(\.pythonIndentWidth), in: 1...8) {
                        Text("Auto-indent width: \(viewModel.settings.pythonIndentWidth) spaces")
                    }
                    .disabled(!viewModel.settings.skipPythonAutoIndent)
                }
            }
            .padding(.top, 6)
        }
    }

    private var permissionBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: viewModel.accessibilityGranted ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(viewModel.accessibilityGranted ? .green : .orange)
            VStack(alignment: .leading, spacing: 4) {
                Text(viewModel.accessibilityGranted ? "Accessibility access granted" : "Accessibility access required")
                    .font(.callout.weight(.medium))
                Text("Cheatly needs permission to control your keyboard. You can grant it any time from System Settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Check again") {
                viewModel.refreshPermissionStatus()
            }
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var statusTitle: String {
        switch viewModel.state {
        case .idle:
            return "Ready to type"
        case .preparing:
            return "Preparing script"
        case .running:
            return "Typing in progress"
        case .paused:
            return "Paused"
        case .completed:
            return "Typing finished"
        case .error:
            return "Typing failed"
        }
    }

    private var statusSubtitle: String {
        switch viewModel.state {
        case .idle:
            return "Paste your text and press Play when the target field is focused."
        case .preparing:
            return "Building keystroke sequence…"
        case .running:
            return "Keep the cursor in the destination field."
        case .paused:
            return "Resume to continue from the same spot."
        case .completed:
            return "All keystrokes sent successfully."
        case .error(let message):
            return message
        }
    }

    private var primaryButtonDisabled: Bool {
        switch viewModel.state {
        case .idle, .completed:
            return !viewModel.canStart
        case .preparing:
            return true
        default:
            return false
        }
    }

    private func settingsBinding<Value>(_ keyPath: WritableKeyPath<TypingSettings, Value>) -> Binding<Value> {
        Binding(
            get: { viewModel.settings[keyPath: keyPath] },
            set: { viewModel.settings[keyPath: keyPath] = $0 }
        )
    }
}

#Preview {
    ContentView()
}
