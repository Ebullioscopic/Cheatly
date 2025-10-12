//
//  CheatlyApp.swift
//  Cheatly
//
//  Modified by Hariharan Mudaliar on 12/10/25.
//

import SwiftUI
import AppKit

@main
struct CheatlyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Cheatly", systemImage: "character.cursor.ibeam") {
            Button("Open Autotyper") {
                AppDelegate.shared?.showAutotyperPanel()
            }

            Button("Close Autotyper") {
                AppDelegate.shared?.closeAutotyperPanel()
            }

            Divider()

            Button("Close Cheatly", role: .destructive) {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: [.command])
        }

        Settings {
            EmptyView()
        }
    }
}
