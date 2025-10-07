//
//  AppDelegate.swift
//  Cheatly
//
//  Created by GitHub Copilot on 07/10/25.
//

import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windowController: NSWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let contentView = ContentView()
        let hostingController = NSHostingController(rootView: contentView)

        let initialSize = NSSize(width: 760, height: 560)
        let panel = FloatingPanel(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        configure(panel)
        panel.contentViewController = hostingController
        panel.setContentSize(initialSize)
        panel.center()

        let controller = NSWindowController(window: panel)
        controller.shouldCascadeWindows = false
        controller.window?.orderFrontRegardless()
        controller.window?.makeKey()
        self.windowController = controller
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        windowController?.window?.makeKeyAndOrderFront(nil)
        return true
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
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.isMovableByWindowBackground = true
        panel.hasShadow = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.worksWhenModal = true
    }
}

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
