//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import AppKit
import SwiftUI

@main
struct BeadsTicketsApp: App {
    @State private var model = AppModel()

    init() {
        if let path = SmokeTest.requestedWorkspace { SmokeTest.run(workspacePath: path) }
    }

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .frame(minWidth: 1100, minHeight: 680)
        }
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Reload") { model.reload() }
                    .keyboardShortcut("r", modifiers: .command)
                Button("Choose Workspace…") { model.pickWorkspace() }
                    .keyboardShortcut("o", modifiers: .command)
                Button("Find") { model.store?.searchFocusRequest += 1 }
                    .keyboardShortcut("f", modifiers: .command)
            }
        }
    }
}

@MainActor
@Observable
final class AppModel {
    private(set) var store: IssueStore?
    var startupError: String?

    private static let workspaceKey = "beadsWorkspacePath"

    init() {
        guard SmokeTest.requestedWorkspace == nil else { return }
        bootstrap()
    }

    private func bootstrap() {
        guard let executable = BeadsCLI.locate() else {
            startupError = """
                Could not find the `bd` executable. Looked in \
                \(BeadsCLI.searchPaths.joined(separator: ", ")) and on the login shell PATH.
                """
            return
        }
        guard let workspace = Self.resolveWorkspace() else {
            startupError = "No beads workspace selected. Choose a folder that contains a .beads directory."
            return
        }
        let cli = BeadsCLI(executable: executable, workspace: workspace)
        let store = IssueStore(cli: cli, workspace: workspace)
        self.store = store
        Task { await store.load() }
    }

    /// Remembers the last workspace, and otherwise walks up from the current directory
    /// looking for the .beads folder the way bd itself does.
    private static func resolveWorkspace() -> URL? {
        let fm = FileManager.default
        if let saved = UserDefaults.standard.string(forKey: workspaceKey),
           fm.fileExists(atPath: saved + "/.beads") {
            return URL(fileURLWithPath: saved)
        }
        var dir = URL(fileURLWithPath: fm.currentDirectoryPath)
        while dir.path != "/" {
            if fm.fileExists(atPath: dir.appendingPathComponent(".beads").path) { return dir }
            dir.deleteLastPathComponent()
        }
        return nil
    }

    func reload() { Task { await store?.load() } }

    func pickWorkspace() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose a folder containing a .beads directory"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard FileManager.default.fileExists(atPath: url.appendingPathComponent(".beads").path) else {
            startupError = "\(url.lastPathComponent) does not contain a .beads directory."
            return
        }
        UserDefaults.standard.set(url.path, forKey: Self.workspaceKey)
        startupError = nil
        if let store {
            Task { await store.changeWorkspace(to: url) }
        } else {
            bootstrap()
        }
    }
}

struct RootView: View {
    let model: AppModel

    var body: some View {
        if let store = model.store {
            ContentView(store: store, model: model)
        } else {
            ContentUnavailableView {
                Label("Beads is not set up", systemImage: "exclamationmark.triangle")
            } description: {
                Text(model.startupError ?? "Unknown problem.")
            } actions: {
                Button("Choose Workspace…") { model.pickWorkspace() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}
