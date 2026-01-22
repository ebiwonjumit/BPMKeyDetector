//
//  BPMKeyDetectorApp.swift
//  BPM Key Detector
//
//  Main app entry point
//

import SwiftUI

@main
struct BPMKeyDetectorApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 600, minHeight: 500)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            // Remove default "New Window" command
            CommandGroup(replacing: .newItem) {}
        }
    }
}
