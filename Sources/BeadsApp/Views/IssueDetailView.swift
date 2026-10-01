//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import SwiftUI

struct IssueDetailView: View {
    @Bindable var store: IssueStore
    let issue: Issue
    var addChild: (String) -> Void

    @State private var editing = false
    @State private var draftTitle = ""
    @State private var draftDetails = ""
    @State private var draftNotes = ""
    @State private var draftAcceptance = ""
    @State private var noteText = ""
    @State private var commentText = ""
    @State private var comments: [Comment] = []
    @State private var linking = false
    @State private var confirmingDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                controls
                Divider()
                if editing { editor } else { readOnlyBody }
                Divider()
                relationships
                Divider()
                activity
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(issue.id)
        .task(id: issue.id) {
            resetDrafts()
            comments = await store.comments(for: issue.id)
        }
        .sheet(isPresented: $linking) { LinkSheet(store: store, issue: issue) }
        .confirmationDialog("Delete \(issue.id)?", isPresented: $confirmingDelete) {
            Button("Delete permanently", role: .destructive) {
                Task { await store.delete(issue.id) }
            }
        } message: {
            Text("This removes the issue and its links from the database. It cannot be undone.")
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(issue.id)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(issue.id, forType: .string)
                } label: { Image(systemName: "doc.on.doc").font(.caption) }
                    .buttonStyle(.plain)
                    .help("Copy ID")
                if store.isReady(issue) { Pill(text: "Ready", color: .green) }
                Spacer()
                if editing {
                    Button("Cancel") { editing = false; resetDrafts() }
                    Button("Save") { save() }.buttonStyle(.borderedProminent)
                } else {
                    Button("Edit") { editing = true }
                    Menu {
                        Button("Add child issue…") { addChild(issue.id) }
                        Button("Link dependency…") { linking = true }
                        Divider()
                        Button("Delete…", role: .destructive) { confirmingDelete = true }
                    } label: { Image(systemName: "ellipsis.circle") }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                }
            }
            if !editing {
                Text(issue.title).font(.title2.weight(.semibold)).textSelection(.enabled)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Picker("Status", selection: statusBinding) {
                ForEach(store.allStatuses, id: \.self) { Text(Theme.statusLabel($0)).tag($0) }
            }
            .frame(width: 165)

            Picker("Priority", selection: priorityBinding) {
                ForEach(Priority.allCases) { Text("\($0.short) · \($0.label)").tag($0.rawValue) }
            }
            .frame(width: 165)

            Picker("Type", selection: typeBinding) {
                ForEach(store.allTypes, id: \.self) { Text($0.capitalized).tag($0) }
            }
            .frame(width: 150)

            Spacer()

            if issue.isClosed {
                Button("Reopen") { Task { await store.reopen(issue.id, reason: "") } }
            } else {
                Button("Close") { Task { await store.close(issue.id, reason: "") } }
            }
        }
    }

    private var readOnlyBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            metadataGrid
            TextBlock(title: "Description", text: issue.details)
            TextBlock(title: "Acceptance criteria", text: issue.acceptanceCriteria)
            TextBlock(title: "Design", text: issue.design)
            TextBlock(title: "Notes", text: issue.notes)
            TextBlock(title: "Close reason", text: issue.closeReason)
        }
    }

    private var metadataGrid: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 4) {
            GridRow {
                Text("Assignee").gridLabel()
                AssigneeField(current: issue.assignee ?? "") { name in
                    Task { await store.setAssignee(issue.id, name) }
                }
            }
            if let created = issue.createdAt {
                GridRow {
                    Text("Created").gridLabel()
                    Text(created.formatted(date: .abbreviated, time: .shortened)
                         + (issue.createdBy.map { " by \($0)" } ?? ""))
                }
            }
            if let updated = issue.updatedAt {
                GridRow { Text("Updated").gridLabel(); Text(updated.formatted(date: .abbreviated, time: .shortened)) }
            }
            if let closed = issue.closedAt {
                GridRow { Text("Closed").gridLabel(); Text(closed.formatted(date: .abbreviated, time: .shortened)) }
            }
            if !issue.labels.isEmpty {
                GridRow {
                    Text("Labels").gridLabel()
                    HStack(spacing: 4) {
                        ForEach(issue.labels, id: \.self) { Pill(text: $0, color: .indigo) }
                    }
                }
            }
        }
        .font(.callout)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledField("Title") { TextField("Title", text: $draftTitle) }
            LabeledEditor("Description", text: $draftDetails, height: 170)
            LabeledEditor("Acceptance criteria", text: $draftAcceptance, height: 90)
            LabeledEditor("Notes", text: $draftNotes, height: 120)
        }
    }

    private var relationships: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Relationships").font(.headline)
                Spacer()
                Button("Link…") { linking = true }.controlSize(.small)
            }
            if let parent = issue.parent {
                RelationGroup(title: "Parent", ids: [parent], store: store)
            }
            RelationGroup(title: "Children", ids: store.childrenOf[issue.id] ?? [], store: store)
            RelationGroup(title: "Blocked by", ids: store.blockersOf[issue.id] ?? [], store: store,
                          removable: { blocker in
                              Task { await store.unlink(issue: issue.id, dependsOn: blocker) }
                          })
            RelationGroup(title: "Blocks", ids: store.blockingOf[issue.id] ?? [], store: store,
                          removable: { blocked in
                              Task { await store.unlink(issue: blocked, dependsOn: issue.id) }
                          })
        }
    }

    private var activity: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Activity").font(.headline)

            HStack {
                TextField("Append a note…", text: $noteText, axis: .vertical)
                    .lineLimit(1...4)
                Button("Add note") {
                    let text = noteText
                    noteText = ""
                    Task { await store.appendNote(issue.id, text) }
                }
                .disabled(noteText.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            HStack {
                TextField("Add a comment…", text: $commentText, axis: .vertical)
                    .lineLimit(1...4)
                Button("Comment") {
                    let text = commentText
                    commentText = ""
                    Task {
                        await store.addComment(issue.id, text)
                        comments = await store.comments(for: issue.id)
                    }
                }
                .disabled(commentText.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            ForEach(comments) { comment in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(comment.author ?? "unknown").font(.caption.weight(.semibold))
                        if let date = comment.createdAt {
                            Text(date.relativeShort).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    Text(comment.text).font(.callout).textSelection(.enabled)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
            }
        }
    }

    // MARK: - Bindings and actions

    private var statusBinding: Binding<String> {
        Binding(get: { issue.status },
                set: { value in Task { await store.setStatus(issue.id, value) } })
    }
    private var priorityBinding: Binding<Int> {
        Binding(get: { issue.priority },
                set: { value in Task { await store.setPriority(issue.id, value) } })
    }
    private var typeBinding: Binding<String> {
        Binding(get: { issue.issueType },
                set: { value in Task { await store.setType(issue.id, value) } })
    }

    private func resetDrafts() {
        draftTitle = issue.title
        draftDetails = issue.details ?? ""
        draftNotes = issue.notes ?? ""
        draftAcceptance = issue.acceptanceCriteria ?? ""
    }

    /// Each changed field is one bd call; unchanged fields are not sent at all.
    private func save() {
        editing = false
        let id = issue.id
        let title = draftTitle, details = draftDetails
        let notes = draftNotes, acceptance = draftAcceptance
        let old = issue
        Task {
            if title != old.title { await store.setTitle(id, title) }
            if details != (old.details ?? "") { await store.setDescription(id, details) }
            if notes != (old.notes ?? "") { await store.setNotes(id, notes) }
            if acceptance != (old.acceptanceCriteria ?? "") { await store.setAcceptance(id, acceptance) }
        }
    }
}

// MARK: - Pieces

private struct TextBlock: View {
    let title: String
    let text: String?

    var body: some View {
        if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text)
                    .font(.callout)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct RelationGroup: View {
    let title: String
    let ids: [String]
    let store: IssueStore
    var removable: ((String) -> Void)?

    var body: some View {
        if !ids.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(title) · \(ids.count)").font(.subheadline.weight(.medium))
                ForEach(ids, id: \.self) { id in
                    HStack(spacing: 6) {
                        Button { store.selectedID = id } label: {
                            HStack(spacing: 6) {
                                if let other = store.byID[id] {
                                    Circle().fill(Theme.statusColor(other.status))
                                        .frame(width: 7, height: 7)
                                    Text(other.title).lineLimit(1)
                                } else {
                                    Text(id)
                                }
                            }
                        }
                        .buttonStyle(.link)
                        Spacer(minLength: 4)
                        if let removable {
                            Button { removable(id) } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                                .help("Remove this dependency")
                        }
                    }
                    .font(.callout)
                }
            }
        }
    }
}

private struct AssigneeField: View {
    let current: String
    let commit: (String) -> Void
    @State private var text = ""

    var body: some View {
        TextField("Unassigned", text: $text)
            .textFieldStyle(.roundedBorder)
            .frame(width: 260)
            .onSubmit { commit(text) }
            .onAppear { text = current }
            .onChange(of: current) { _, new in text = new }
    }
}

struct LabeledField<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.medium))
            content.textFieldStyle(.roundedBorder)
        }
    }
}

struct LabeledEditor: View {
    let title: String
    @Binding var text: String
    var height: CGFloat

    init(_ title: String, text: Binding<String>, height: CGFloat) {
        self.title = title
        self._text = text
        self.height = height
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.medium))
            TextEditor(text: $text)
                .font(.callout)
                .frame(height: height)
                .padding(4)
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.quaternary))
        }
    }
}

extension Text {
    func gridLabel() -> some View {
        foregroundStyle(.secondary).frame(width: 78, alignment: .leading)
    }
}
