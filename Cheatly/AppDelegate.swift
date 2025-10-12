//
//  AppDelegate.swift
//  Cheatly
//
//  Modified by Hariharan Mudaliar on 12/10/25.
//

import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static private(set) weak var shared: AppDelegate?

    private var windowController: NSWindowController?
    private let initialSize = NSSize(width: 760, height: 560)

    override init() {
        super.init()
        AppDelegate.shared = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        showAutotyperPanel()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showAutotyperPanel()
        return true
    }

    func showAutotyperPanel() {
        if let window = windowController?.window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let contentView = ContentView()
        let hostingController = NSHostingController(rootView: contentView)

        let panel = FloatingPanel(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.titled, .closable, .resizable, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        configure(panel)
        panel.contentViewController = hostingController
        panel.setContentSize(initialSize)
        panel.center()
        panel.delegate = self

        let controller = NSWindowController(window: panel)
        controller.shouldCascadeWindows = false
        controller.showWindow(self)
        controller.window?.makeKeyAndOrderFront(self)
        NSApp.activate(ignoringOtherApps: true)
        windowController = controller
    }

    func closeAutotyperPanel() {
        windowController?.close()
        windowController = nil
    }

    private func configure(_ panel: FloatingPanel) {
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.hasShadow = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.minSize = NSSize(width: 520, height: 360)
        panel.worksWhenModal = true
    }
}

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
extension AppDelegate {
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              window === windowController?.window else { return }
        windowController = nil
    }
}
