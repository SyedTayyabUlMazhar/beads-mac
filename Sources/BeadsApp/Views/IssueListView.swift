//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import SwiftUI

struct IssueListView: View {
    @Bindable var store: IssueStore
    @State private var confirmingDelete: Issue?
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchField
            sortBar
            Divider()
            List(selection: $store.selectedID) {
                ForEach(store.visible) { issue in
                    IssueRow(issue: issue, isReady: store.isReady(issue))
                        .tag(issue.id)
                        .contextMenu { contextMenu(for: issue) }
                }
            }
            .listStyle(.inset)
        }
        .onChange(of: store.searchFocusRequest) { _, _ in searchFocused = true }
        .confirmationDialog(
            "Delete \(confirmingDelete?.id ?? "")?",
            isPresented: Binding(get: { confirmingDelete != nil },
                                 set: { if !$0 { confirmingDelete = nil } }),
            presenting: confirmingDelete
        ) { issue in
            Button("Delete permanently", role: .destructive) {
                Task { await store.delete(issue.id) }
            }
        } message: { issue in
            Text("\(issue.title)\n\nThis removes the issue and its links from the database. It cannot be undone.")
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.caption)
            TextField("Search id, title, description, notes", text: $store.search)
                .textFieldStyle(.plain)
                .focused($searchFocused)
            if !store.search.isEmpty {
                Button { store.search = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
        .padding(.horizontal, 10)
        .padding(.top, 8)
    }

    private var sortBar: some View {
        HStack(spacing: 8) {
            Picker("Sort", selection: $store.sort) {
                ForEach(SortField.allCases) { Text($0.label).tag($0) }
            }
            .labelsHidden()
            .frame(width: 110)

            Button {
                store.ascending.toggle()
            } label: {
                Image(systemName: store.ascending ? "arrow.up" : "arrow.down")
            }
            .help(store.ascending ? "Ascending" : "Descending")

            Spacer()
            Text("\(store.visible.count)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func contextMenu(for issue: Issue) -> some View {
        Menu("Status") {
            ForEach(store.allStatuses, id: \.self) { status in
                Button(Theme.statusLabel(status)) {
                    Task { await store.setStatus(issue.id, status) }
                }
            }
        }
        Menu("Priority") {
            ForEach(Priority.allCases) { priority in
                Button("\(priority.short) · \(priority.label)") {
                    Task { await store.setPriority(issue.id, priority.rawValue) }
                }
            }
        }
        Divider()
        if issue.isClosed {
            Button("Reopen") { Task { await store.reopen(issue.id, reason: "") } }
        } else {
            Button("Close") { Task { await store.close(issue.id, reason: "") } }
        }
        Button("Copy ID") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(issue.id, forType: .string)
        }
        Divider()
        Button("Delete…", role: .destructive) { confirmingDelete = issue }
    }
}

struct IssueRow: View {
    let issue: Issue
    let isReady: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: Theme.typeIcon(issue.issueType))
                .foregroundStyle(Theme.statusColor(issue.status))
                .font(.system(size: 12))
                .frame(width: 16)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(issue.title)
                    .lineLimit(2)
                    .font(.system(size: 12.5))
                    .strikethrough(issue.isClosed, color: .secondary)
                    .foregroundStyle(issue.isClosed ? .secondary : .primary)

                HStack(spacing: 5) {
                    Pill(text: issue.priorityValue.short,
                         color: Theme.priorityColor(issue.priority), filled: issue.priority <= 1)
                    Pill(text: Theme.statusLabel(issue.status),
                         color: Theme.statusColor(issue.status))
                    if isReady { Pill(text: "Ready", color: .green) }
                    Text(issue.id.suffix(while: { $0 != "-" }))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.tertiary)
                    Spacer(minLength: 0)
                    if let updated = issue.updatedAt {
                        Text(updated.relativeShort)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }
}

extension String {
    /// The trailing short id beads shows, e.g. `myproject-fbnl` -> `fbnl`.
    func suffix(while predicate: (Character) -> Bool) -> String {
        let tail = reversed().prefix(while: predicate)
        return tail.isEmpty ? self : String(tail.reversed())
    }
}
