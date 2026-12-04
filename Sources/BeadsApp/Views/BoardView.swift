//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import SwiftUI

/// A column per status, a card per issue; dragging a card to another column changes its
/// status. The sidebar's filters apply, and the status filters choose which columns show.
struct BoardView: View {
    @Bindable var store: IssueStore
    /// Called when a card is clicked, after it has been selected.
    var open: () -> Void

    /// Comma-separated statuses whose columns are folded to a strip. Nil until the person
    /// first folds or unfolds one, so the default can follow the workspace's statuses.
    @AppStorage("beadsBoardCollapsed") private var collapsedRaw: String?
    @State private var confirmingDelete: Issue?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                IssueSearchField(store: store).frame(maxWidth: 340)
                SortControls(store: store)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            Divider()

            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    let grouped = Dictionary(grouping: store.boardVisible, by: \.status)
                    let folded = collapsed
                    ForEach(columns, id: \.self) { status in
                        let issues = grouped[status] ?? []
                        BoardColumn(
                            store: store,
                            status: status,
                            issues: issues,
                            showsCards: store.showsStatus(status),
                            isCollapsed: folded.contains(status),
                            toggleCollapsed: { toggleCollapsed(status) },
                            select: { id in
                                store.selectedID = id
                                open()
                            },
                            requestDelete: { confirmingDelete = $0 }
                        )
                    }
                }
                .padding(12)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .confirmingDeletion(of: $confirmingDelete, in: store)
    }

    private var columns: [String] {
        let names = store.statusFilter.isEmpty
            ? store.allStatuses
            : store.allStatuses.filter(store.statusFilter.contains)
        return store.statusCatalog.boardOrder(names)
    }

    /* Parked statuses start folded: they rarely move and would push the working columns
       off screen. */
    private var collapsed: Set<String> {
        if let collapsedRaw {
            return Set(collapsedRaw.split(separator: ",").map(String.init))
        }
        return Set(store.allStatuses.filter { store.statusCatalog.category(of: $0) == .frozen })
    }

    private func toggleCollapsed(_ status: String) {
        var set = collapsed
        if set.contains(status) { set.remove(status) } else { set.insert(status) }
        collapsedRaw = set.sorted().joined(separator: ",")
    }
}

private struct BoardColumn: View {
    @Bindable var store: IssueStore
    let status: String
    let issues: [Issue]
    /// False for the closed column while "Hide closed" is on: it stays a drop target and
    /// says how many it holds, but does not draw them.
    let showsCards: Bool
    let isCollapsed: Bool
    let toggleCollapsed: () -> Void
    let select: (String) -> Void
    let requestDelete: (Issue) -> Void

    @State private var isTargeted = false

    var body: some View {
        Group {
            if isCollapsed { strip } else { column }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.quaternary.opacity(isTargeted ? 0.7 : 0.35),
                    in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.accentColor, lineWidth: 2)
                .opacity(isTargeted ? 1 : 0)
        }
        .dropDestination(for: String.self) { ids, _ in
            drop(ids)
        } isTargeted: { isTargeted = $0 }
        .help(helpText)
    }

    private var column: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Circle().fill(Theme.statusColor(status)).frame(width: 8, height: 8)
                Text(Theme.statusLabel(status))
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Text("\(issues.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Button(action: toggleCollapsed) {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Fold this column")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            ScrollView(.vertical) {
                LazyVStack(spacing: 8) {
                    if showsCards {
                        ForEach(issues) { issue in card(issue) }
                    }
                    footer
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }
        }
        .frame(width: 280)
    }

    @ViewBuilder
    private var footer: some View {
        if !showsCards, !issues.isEmpty {
            VStack(spacing: 6) {
                Text("\(issues.count) closed \(issues.count == 1 ? "issue" : "issues") hidden")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Show closed issues") { store.hideClosed = false }
                    .controlSize(.small)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        } else if issues.isEmpty {
            Text("Drop issues here")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
        }
    }

    private func card(_ issue: Issue) -> some View {
        let blockers = openBlockers(of: issue)
        return BoardCard(issue: issue,
                         isSelected: store.selectedID == issue.id,
                         openBlockers: blockers)
            .draggable(issue.id) {
                BoardCard(issue: issue, isSelected: false, openBlockers: blockers)
                    .frame(width: 264)
            }
            .onTapGesture { select(issue.id) }
            .contextMenu {
                IssueActionsMenu(store: store, issue: issue, requestDelete: requestDelete)
            }
    }

    /// A folded column: a narrow strip that still takes drops, and unfolds on click.
    private var strip: some View {
        VStack(spacing: 10) {
            Circle().fill(Theme.statusColor(status)).frame(width: 8, height: 8)
            Text("\(issues.count)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            Text(Theme.statusLabel(status))
                .font(.system(size: 12, weight: .semibold))
                .fixedSize()
                .rotationEffect(.degrees(90))
                .frame(width: 20, height: 160)
        }
        .padding(.vertical, 12)
        .frame(width: 40)
        .frame(maxHeight: .infinity, alignment: .top)
        .contentShape(.rect)
        .onTapGesture(perform: toggleCollapsed)
    }

    private var helpText: String {
        let explanation = store.statusCatalog.category(of: status)?.explanation
        let base = explanation.map { "\(Theme.statusLabel(status)): \($0)" } ?? Theme.statusLabel(status)
        return isCollapsed ? base + ". Click to unfold." : base
    }

    private func openBlockers(of issue: Issue) -> Int {
        (store.blockersOf[issue.id] ?? []).count { !(store.byID[$0]?.isClosed ?? true) }
    }

    /// Anything dropped that is not an issue id, or is already in this column, is ignored.
    private func drop(_ ids: [String]) -> Bool {
        let moving = ids.filter { id in store.byID[id].map { $0.status != status } ?? false }
        guard !moving.isEmpty else { return false }
        Task {
            for id in moving { await store.move(id, to: status) }
        }
        return true
    }
}

private struct BoardCard: View {
    let issue: Issue
    let isSelected: Bool
    let openBlockers: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(issue.title)
                .font(.system(size: 12.5))
                .lineLimit(3)
                .strikethrough(issue.isClosed, color: .secondary)
                .foregroundStyle(issue.isClosed ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                Image(systemName: Theme.typeIcon(issue.issueType))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.statusColor(issue.status))
                    .help(issue.issueType.capitalized)
                Text(issue.id.suffix(while: { $0 != "-" }))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                if openBlockers > 0 {
                    Label("\(openBlockers)", systemImage: "lock.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.red)
                        .help("Blocked by \(openBlockers) open \(openBlockers == 1 ? "issue" : "issues")")
                }
                Spacer(minLength: 4)
                Pill(text: issue.priorityValue.short,
                     color: Theme.priorityColor(issue.priority), filled: issue.priority <= 1)
                if let assignee = issue.assignee, !assignee.isEmpty {
                    AssigneeBadge(name: assignee)
                }
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                              lineWidth: isSelected ? 2 : 1)
        }
        .shadow(color: .black.opacity(0.06), radius: 1, y: 1)
        .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct AssigneeBadge: View {
    let name: String

    var body: some View {
        Text(initials)
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(Theme.hashedColor(for: name), in: Circle())
            .help(name)
    }

    private var initials: String {
        let words = name.split(whereSeparator: { " ._-@".contains($0) })
        return words.prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }
}
