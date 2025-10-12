//
//  AutoTyperViewModel.swift
//  Cheatly
//
//  Created by GitHub Copilot on 07/10/25.
//

import Foundation
import Combine
import AppKit

protocol AccessibilityPermissionManaging {
    var isAccessibilityEnabled: Bool { get }
    func requestPermissionIfNeeded()
}

final class AutoTyperViewModel: ObservableObject {
    @Published var textToType: String = ""
    @Published var settings: TypingSettings {
        didSet { engine.update(settings: settings) }
    }

    @Published private(set) var state: AutoTyperEngine.State = .idle
    @Published private(set) var charactersTyped: Int = 0
    @Published private(set) var totalCommands: Int = 0
    @Published var shouldShowAccessibilityAlert: Bool = false
    @Published private(set) var accessibilityGranted: Bool = false

    private let engine: AutoTyperEngine
    private let permissionManager: AccessibilityPermissionManaging
    private var cancellables: Set<AnyCancellable> = []
    private var shortcutMonitor: GlobalShortcutMonitor?

    init(engine: AutoTyperEngine = AutoTyperEngine(),
         permissionManager: AccessibilityPermissionManaging) {
        self.engine = engine
        self.permissionManager = permissionManager
        self.settings = TypingSettings()
        bindEngine()
        self.accessibilityGranted = permissionManager.isAccessibilityEnabled
        registerGlobalShortcut()
    }

    convenience init(permissionManager: AccessibilityPermissionManaging = AccessibilityPermissionManager()) {
        self.init(engine: AutoTyperEngine(), permissionManager: permissionManager)
    }

    func togglePlayback() {
        switch state {
        case .idle, .completed:
            startTyping()
        case .running:
            pause()
        case .paused:
            resume()
        case .preparing:
            // Ignore until engine is ready
            break
        case .error:
            restart()
        }
    }

    func startTyping() {
        let sanitizedText = sanitizeInput(textToType)
        guard !sanitizedText.isEmpty else { return }

        guard permissionManager.isAccessibilityEnabled else {
            shouldShowAccessibilityAlert = true
            accessibilityGranted = false
            permissionManager.requestPermissionIfNeeded()
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        accessibilityGranted = true
        engine.prepare(with: sanitizedText)
        engine.start()
    }

    func pause() {
        engine.pause()
    }

    func resume() {
        engine.resume()
    }

    func restart() {
        engine.restart()
    }

    func stop() {
        engine.stop()
    }

    func pasteFromClipboard() {
        if let clipboard = NSPasteboard.general.string(forType: .string) {
            textToType = clipboard
        }
    }

    func clearText() {
        textToType = ""
    }

    func applySample(_ sample: String) {
        textToType = sample
    }

    func refreshPermissionStatus() {
        accessibilityGranted = permissionManager.isAccessibilityEnabled
    }

    var primaryButtonLabel: String {
        switch state {
        case .idle, .completed:
            return "Play"
        case .running:
            return "Pause"
        case .paused:
            return "Resume"
        case .preparing:
            return "Preparing"
        case .error:
            return "Retry"
        }
    }

    var primaryButtonIcon: String {
        switch state {
        case .idle, .completed:
            return "play.fill"
        case .running:
            return "pause.fill"
        case .paused:
            return "play.fill"
        case .preparing:
            return "ellipsis.circle"
        case .error:
            return "play.fill"
        }
    }

    var progressMessage: String {
        guard totalCommands > 0 else { return "" }
        let percent = Double(charactersTyped) / Double(totalCommands)
        return "\(Int(percent * 100))%"
    }

    var canStart: Bool {
        !sanitizeInput(textToType).isEmpty
    }

    var globalShortcutDescription: String {
        "⌘⌥⏎"
    }

    // MARK: - Private helpers

    private func bindEngine() {
        engine.$state
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newState in
                self?.state = newState
            }
            .store(in: &cancellables)

        engine.$charactersTyped
            .receive(on: DispatchQueue.main)
            .sink { [weak self] value in
                self?.charactersTyped = value
            }
            .store(in: &cancellables)

        engine.$totalCommands
            .receive(on: DispatchQueue.main)
            .sink { [weak self] value in
                self?.totalCommands = value
            }
            .store(in: &cancellables)
    }

    private func registerGlobalShortcut() {
        shortcutMonitor = GlobalShortcutMonitor(keyCode: 36, modifiers: [.command, .option]) { [weak self] in
            DispatchQueue.main.async {
                self?.togglePlayback()
            }
        }
    }

    private func sanitizeInput(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
    }
}
