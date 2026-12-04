//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import SwiftUI

/// The context menu shared by list rows and board cards.
struct IssueActionsMenu: View {
    let store: IssueStore
    let issue: Issue
    /// Deleting asks first, and the confirmation belongs to the view showing the menu.
    let requestDelete: (Issue) -> Void

    var body: some View {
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
        Button("Delete…", role: .destructive) { requestDelete(issue) }
    }
}

extension View {
    /// Asks before deleting `issue`, and deletes it if confirmed.
    func confirmingDeletion(of issue: Binding<Issue?>, in store: IssueStore) -> some View {
        confirmationDialog(
            "Delete \(issue.wrappedValue?.id ?? "")?",
            isPresented: Binding(get: { issue.wrappedValue != nil },
                                 set: { if !$0 { issue.wrappedValue = nil } }),
            presenting: issue.wrappedValue
        ) { issue in
            Button("Delete permanently", role: .destructive) {
                Task { await store.delete(issue.id) }
            }
        } message: { issue in
            Text("\(issue.title)\n\nThis removes the issue and its links from the database. It cannot be undone.")
        }
    }
}
