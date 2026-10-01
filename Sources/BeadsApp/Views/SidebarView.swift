//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import SwiftUI

struct SidebarView: View {
    @Bindable var store: IssueStore

    var body: some View {
        List {
            Section("Quick filters") {
                Toggle("Hide closed", isOn: $store.hideClosed)
                Toggle("Ready only", isOn: $store.readyOnly)
            }

            Section("Status") {
                ForEach(store.allStatuses, id: \.self) { status in
                    FilterRow(
                        title: Theme.statusLabel(status),
                        colour: Theme.statusColor(status),
                        count: store.statusCounts[status] ?? 0,
                        isOn: store.statusFilter.contains(status)
                    ) { toggle(&store.statusFilter, status) }
                }
            }

            Section("Type") {
                ForEach(store.allTypes, id: \.self) { type in
                    FilterRow(
                        title: type.capitalized,
                        symbol: Theme.typeIcon(type),
                        count: store.typeCounts[type] ?? 0,
                        isOn: store.typeFilter.contains(type)
                    ) { toggle(&store.typeFilter, type) }
                }
            }

            Section("Priority") {
                ForEach(Priority.allCases) { priority in
                    FilterRow(
                        title: "\(priority.short) · \(priority.label)",
                        colour: Theme.priorityColor(priority.rawValue),
                        count: store.priorityCounts[priority.rawValue] ?? 0,
                        isOn: store.priorityFilter.contains(priority.rawValue)
                    ) { toggle(&store.priorityFilter, priority.rawValue) }
                }
            }

            if !store.allAssignees.isEmpty {
                Section("Assignee") {
                    Picker("Assignee", selection: $store.assigneeFilter) {
                        Text("Anyone").tag(String?.none)
                        ForEach(store.allAssignees, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                    .labelsHidden()
                }
            }

            Section {
                Button("Clear all filters") { store.clearFilters() }
                    .disabled(!hasFilters)
            }
        }
        .listStyle(.sidebar)
    }

    private var hasFilters: Bool {
        !store.statusFilter.isEmpty || !store.typeFilter.isEmpty
            || !store.priorityFilter.isEmpty || store.assigneeFilter != nil
            || !store.search.isEmpty || store.readyOnly
    }

    private func toggle<T: Hashable>(_ set: inout Set<T>, _ value: T) {
        if set.contains(value) { set.remove(value) } else { set.insert(value) }
    }
}

private struct FilterRow: View {
    var title: String
    var colour: Color = .accentColor
    var symbol: String?
    var count: Int
    var isOn: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let symbol {
                    Image(systemName: symbol).foregroundStyle(colour).frame(width: 15)
                } else {
                    Circle().fill(colour).frame(width: 8, height: 8).frame(width: 15)
                }
                Text(title).lineLimit(1)
                Spacer(minLength: 4)
                Text("\(count)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? Color.accentColor : .secondary.opacity(0.4))
                    .font(.caption)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
