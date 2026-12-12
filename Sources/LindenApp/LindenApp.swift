// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import LindenCore

@main
struct LindenApp: App {
    var body: some Scene {
        // The main window is the primary interface (docs/OBJECTIVES.md #3).
        WindowGroup("Linden", id: "main") {
            MainView()
                .frame(minWidth: 820, minHeight: 520)
        }
        .defaultSize(width: 1040, height: 680)

        Settings {
            Text("Settings will live here.")
                .padding(40)
        }

        // A convenience, not the app.
        MenuBarExtra("Linden", systemImage: "tree") {
            MenuBarContent()
        }
    }
}

enum SidebarItem: String, CaseIterable, Identifiable {
    case folders = "Folders"
    case suggestions = "Suggestions"
    case activity = "Activity"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .folders: "folder"
        case .suggestions: "sparkles"
        case .activity: "clock.arrow.circlepath"
        }
    }

    var placeholder: String {
        switch self {
        case .folders: "Watched folders and their rules will appear here."
        case .suggestions: "AI suggestions waiting for your approval will appear here."
        case .activity: "Everything Linden did, with Undo, will appear here."
        }
    }
}

struct MainView: View {
    @State private var selection: SidebarItem? = .folders

    var body: some View {
        NavigationSplitView {
            List(SidebarItem.allCases, selection: $selection) { item in
                Label(item.rawValue, systemImage: item.symbol).tag(item)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210)
        } detail: {
            let item = selection ?? .folders
            ContentUnavailableView(item.rawValue, systemImage: item.symbol, description: Text(item.placeholder))
        }
    }
}

struct MenuBarContent: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Open Linden") {
            openWindow(id: "main")
            NSApp.activate()
        }
        Divider()
        Button("Quit Linden") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
