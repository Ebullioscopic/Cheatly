//
//  CheatlyApp.swift
//  Cheatly
//
//  Created by Hariharan Mudaliar on 07/10/25.
//

import SwiftUI

@main
struct CheatlyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
