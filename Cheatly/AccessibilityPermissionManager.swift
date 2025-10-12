//
//  AccessibilityPermissionManager.swift
//  Cheatly
//
//  Created by GitHub Copilot on 07/10/25.
//

import Foundation
import ApplicationServices
import AppKit

final class AccessibilityPermissionManager: AccessibilityPermissionManaging {
    var isAccessibilityEnabled: Bool {
        AXIsProcessTrusted()
    }

    func requestPermissionIfNeeded() {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [promptKey: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilityPreferences() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
