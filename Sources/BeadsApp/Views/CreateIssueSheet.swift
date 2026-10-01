//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import SwiftUI

struct CreateIssueSheet: View {
    let store: IssueStore
    let parent: String?

    @Environment(\.dismiss) private var dismiss
    @State private var draft = NewIssueDraft()
    @State private var submitting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(parent == nil ? "New issue" : "New child issue").font(.title3.weight(.semibold))

            if let parent, let issue = store.byID[parent] {
                HStack(spacing: 6) {
                    Image(systemName: Theme.typeIcon(issue.issueType)).foregroundStyle(.secondary)
                    Text("Parent: \(issue.title)").lineLimit(1).foregroundStyle(.secondary)
                }
                .font(.callout)
            }

            LabeledField("Title") { TextField("Short, specific summary", text: $draft.title) }

            HStack(spacing: 12) {
                Picker("Type", selection: $draft.type) {
                    ForEach(availableTypes, id: \.self) { Text($0.capitalized).tag($0) }
                }
                Picker("Priority", selection: $draft.priority) {
                    ForEach(Priority.allCases) { Text("\($0.short) · \($0.label)").tag($0.rawValue) }
                }
            }

            LabeledEditor("Description", text: $draft.details, height: 150)
            LabeledEditor("Acceptance criteria", text: $draft.acceptance, height: 70)

            HStack(spacing: 12) {
                LabeledField("Assignee") { TextField("Optional", text: $draft.assignee) }
                LabeledField("Labels") { TextField("comma,separated", text: $draft.labels) }
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create") { submit() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(submitting || draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 560)
        .onAppear { draft.parent = parent }
        .overlay {
            if submitting {
                ProgressView().padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private var availableTypes: [String] {
        let known = ["task", "bug", "feature", "chore", "epic", "decision", "spike", "story", "milestone"]
        return Array(Set(known).union(store.allTypes)).sorted()
    }

    private func submit() {
        submitting = true
        Task {
            _ = await store.create(draft)
            submitting = false
            dismiss()
        }
    }
}

struct LinkSheet: View {
    let store: IssueStore
    let issue: Issue

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var kind: DependencyKind = .blocks
    @State private var direction = Direction.thisDependsOnThat
    @State private var chosen: String?

    enum Direction: String, CaseIterable, Identifiable {
        case thisDependsOnThat = "This issue depends on…"
        case thatDependsOnThis = "…depends on this issue"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Link \(issue.id)").font(.title3.weight(.semibold))

            Picker("Direction", selection: $direction) {
                ForEach(Direction.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.radioGroup)

            Picker("Relationship", selection: $kind) {
                ForEach([DependencyKind.blocks, .parentChild, .related, .tracks, .discoveredFrom],
                        id: \.self) { Text($0.label).tag($0) }
            }
            .frame(width: 240)

            TextField("Search issues by id or title", text: $query)
                .textFieldStyle(.roundedBorder)

            List(matches, id: \.id, selection: $chosen) { candidate in
                HStack(spacing: 7) {
                    Circle().fill(Theme.statusColor(candidate.status)).frame(width: 7, height: 7)
                    Text(candidate.title).lineLimit(1)
                    Spacer()
                    Text(candidate.id.suffix(while: { $0 != "-" }))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
                .tag(candidate.id)
            }
            .frame(height: 260)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create link") { submit() }
                    .buttonStyle(.borderedProminent)
                    .disabled(chosen == nil)
            }
        }
        .padding(20)
        .frame(width: 540)
    }

    private var matches: [Issue] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        let pool = store.issues.lazy.filter { $0.id != issue.id }
        let hits = needle.isEmpty ? pool.filter { !$0.isClosed } : pool.filter { $0.haystack.contains(needle) }
        return Array(hits.prefix(200))
    }

    private func submit() {
        guard let chosen else { return }
        let (blocked, blocker) = direction == .thisDependsOnThat
            ? (issue.id, chosen)
            : (chosen, issue.id)
        Task {
            await store.link(blocked: blocked, blocker: blocker, kind: kind)
            dismiss()
        }
    }
}
