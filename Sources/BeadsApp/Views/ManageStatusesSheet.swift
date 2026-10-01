//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import SwiftUI

struct ManageStatusesSheet: View {
    let store: IssueStore

    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""
    @State private var newCategory: StatusCategory = .wip
    @State private var removing: BeadStatus?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Statuses").font(.title3.weight(.semibold))
                Text("Custom statuses are stored by bd in `status.custom` for this workspace, "
                     + "so every beads tool sees them, not just this app.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            addRow

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !store.statusCatalog.custom.isEmpty {
                        section("Custom", statuses: store.statusCatalog.custom, removable: true)
                    }
                    section("Built in", statuses: store.statusCatalog.builtIn, removable: false)
                }
            }
            .frame(height: 300)

            HStack {
                if store.isBusy { ProgressView().controlSize(.small) }
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 560)
        .confirmationDialog(
            "Remove \(removing?.name ?? "")?",
            isPresented: Binding(get: { removing != nil },
                                 set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { status in
            Button("Remove status", role: .destructive) {
                Task { await store.removeCustomStatus(status.name) }
            }
        } message: { status in
            let count = store.issueCount(usingStatus: status.name)
            Text(count == 0
                 ? "No issues use this status."
                 : "\(count) issue\(count == 1 ? "" : "s") still use this status. "
                   + "They keep it as a value, and it stays visible in the sidebar, but bd will "
                   + "no longer offer it for new changes.")
        }
    }

    private var addRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                TextField("new_status_name", text: $newName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
                    .onSubmit { if canAdd { add() } }

                Picker("", selection: $newCategory) {
                    ForEach(StatusCategory.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden()
                .frame(width: 120)

                Button("Add") { add() }
                    .disabled(!canAdd)
            }
            Text(failure ?? newCategory.explanation)
                .font(.caption)
                .foregroundStyle(failure == nil ? .secondary : Color.red)
        }
    }

    private func section(_ title: String, statuses: [BeadStatus], removable: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(statuses) { status in
                HStack(spacing: 8) {
                    Circle().fill(Theme.statusColor(status.name)).frame(width: 9, height: 9)
                    Text(Theme.statusLabel(status.name))
                    Pill(text: status.category.label, color: .secondary)
                    Spacer(minLength: 6)
                    Text("\(store.issueCount(usingStatus: status.name))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.tertiary)
                    if removable {
                        Picker("", selection: Binding(
                            get: { status.category },
                            set: { value in
                                Task { await store.setCustomStatusCategory(status.name, to: value) }
                            })) {
                            ForEach(StatusCategory.allCases) { Text($0.label).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 104)

                        Button { removing = status } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help("Remove this status")
                    }
                }
                .font(.callout)
            }
        }
    }

    private var trimmedName: String { newName.trimmingCharacters(in: .whitespaces) }

    /* An untouched field is not an error, so the hint stays until something is typed. */
    private var failure: String? {
        trimmedName.isEmpty ? nil : store.statusCatalog.validationFailure(forNewName: trimmedName)
    }

    private var canAdd: Bool { !trimmedName.isEmpty && failure == nil && !store.isBusy }

    private func add() {
        let name = trimmedName
        let category = newCategory
        newName = ""
        Task { await store.addCustomStatus(name, category: category) }
    }
}
