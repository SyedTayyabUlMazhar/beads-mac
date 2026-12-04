//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import SwiftUI

enum DetailTab: String, CaseIterable, Identifiable {
    case details = "Details"
    case graph = "Graph"
    case board = "Board"
    var id: String { rawValue }
}

struct ContentView: View {
    @Bindable var store: IssueStore
    let model: AppModel

    @AppStorage("beadsDetailTab") private var tab: DetailTab = .details
    @AppStorage("beadsBoardInspector") private var showingInspector = false
    @State private var showingCreate = false
    @State private var showingStatuses = false
    @State private var createParent: String?

    var body: some View {
        Group {
            /* The board needs the width the issue list would take, so it drops that
               column and shows the selected issue in an inspector instead. */
            if tab == .board {
                NavigationSplitView {
                    sidebar
                } detail: {
                    BoardView(store: store, open: { showingInspector = true })
                        .toolbar { toolbarContent }
                        .inspector(isPresented: $showingInspector) {
                            selectedIssue(emptyHint: "Click a card on the board.")
                                .inspectorColumnWidth(min: 400, ideal: 480, max: 720)
                        }
                }
            } else {
                NavigationSplitView {
                    sidebar
                } content: {
                    IssueListView(store: store)
                        .navigationSplitViewColumnWidth(min: 320, ideal: 400, max: 620)
                } detail: {
                    Group {
                        if tab == .graph {
                            GraphView(store: store)
                        } else {
                            selectedIssue(emptyHint: "Pick an issue from the list.")
                        }
                    }
                    .toolbar { toolbarContent }
                }
            }
        }
        .navigationTitle(store.workspace.lastPathComponent)
        .navigationSubtitle("\(store.visible.count) of \(store.issues.count) issues")
        .sheet(isPresented: $showingCreate) {
            CreateIssueSheet(store: store, parent: createParent)
        }
        .sheet(isPresented: $showingStatuses) {
            ManageStatusesSheet(store: store)
        }
        .overlay(alignment: .top) { errorBanner }
    }

    private var sidebar: some View {
        SidebarView(store: store)
            .navigationSplitViewColumnWidth(min: 190, ideal: 215, max: 290)
    }

    @ViewBuilder
    private func selectedIssue(emptyHint: String) -> some View {
        if let issue = store.selected {
            IssueDetailView(store: store, issue: issue,
                            addChild: { createParent = $0; showingCreate = true })
        } else {
            ContentUnavailableView("No issue selected",
                                   systemImage: "square.dashed",
                                   description: Text(emptyHint))
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("View", selection: $tab) {
                ForEach(DetailTab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 240)
        }
        if tab == .board {
            ToolbarItem(placement: .primaryAction) {
                Button { showingInspector.toggle() } label: {
                    Label("Inspector", systemImage: "sidebar.trailing")
                }
                .help(showingInspector ? "Hide the issue inspector" : "Show the issue inspector")
                .keyboardShortcut("i", modifiers: [.command, .option])
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if store.isLoading || store.isBusy {
                ProgressView().controlSize(.small)
            }
            Button {
                createParent = nil
                showingCreate = true
            } label: { Label("New Issue", systemImage: "plus") }
                .keyboardShortcut("n", modifiers: .command)

            Button { model.reload() } label: { Label("Reload", systemImage: "arrow.clockwise") }
                .disabled(store.isLoading)

            Menu {
                Button("Choose Workspace…") { model.pickWorkspace() }
                Button("Manage Statuses…") { showingStatuses = true }
                Divider()
                Text(store.workspace.path)
            } label: { Label("Workspace", systemImage: "folder") }
        }
    }

    @ViewBuilder
    private var errorBanner: some View {
        if let message = store.errorMessage {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text(message).lineLimit(3).textSelection(.enabled)
                Spacer(minLength: 8)
                Button { store.errorMessage = nil } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
            }
            .font(.callout)
            .padding(10)
            .background(.red.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
            .foregroundStyle(.white)
            .padding(12)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}
