//
//  GlobalShortcutMonitor.swift
//  Cheatly
//
//  Created by GitHub Copilot on 07/10/25.
//

import AppKit

final class GlobalShortcutMonitor {
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private let keyCode: UInt16
    private let modifiers: NSEvent.ModifierFlags
    private let handler: () -> Void

    init(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, handler: @escaping () -> Void) {
        self.keyCode = keyCode
        self.modifiers = modifiers.intersection(.deviceIndependentFlagsMask)
        self.handler = handler
        register()
    }

    deinit {
        unregister()
    }

    private func register() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handle(event: event)
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handle(event: event)
            return event
        }
    }

    private func unregister() {
        if let monitor = globalMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
        }
        globalMonitor = nil
        localMonitor = nil
    }

    private func handle(event: NSEvent) {
        guard !event.isARepeat else { return }
        let eventModifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard event.keyCode == keyCode, eventModifiers == modifiers else { return }
        handler()
    }
}
