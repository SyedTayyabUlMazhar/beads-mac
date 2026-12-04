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

    var body: some View {
        VStack(spacing: 0) {
            IssueSearchField(store: store)
                .padding(.horizontal, 10)
                .padding(.top, 8)
            HStack(spacing: 8) {
                SortControls(store: store)
                Spacer()
                Text("\(store.visible.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            Divider()
            List(selection: $store.selectedID) {
                ForEach(store.visible) { issue in
                    IssueRow(issue: issue, isReady: store.isReady(issue))
                        .tag(issue.id)
                        .contextMenu {
                            IssueActionsMenu(store: store, issue: issue) { confirmingDelete = $0 }
                        }
                }
            }
            .listStyle(.inset)
        }
        .confirmingDeletion(of: $confirmingDelete, in: store)
    }
}

/// Search over the store's issues, focused by ⌘F wherever it is on screen.
struct IssueSearchField: View {
    @Bindable var store: IssueStore
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.caption)
            TextField("Search id, title, description, notes", text: $store.search)
                .textFieldStyle(.plain)
                .focused($focused)
            if !store.search.isEmpty {
                Button { store.search = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
        .onChange(of: store.searchFocusRequest) { _, _ in focused = true }
    }
}

struct SortControls: View {
    @Bindable var store: IssueStore

    var body: some View {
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
