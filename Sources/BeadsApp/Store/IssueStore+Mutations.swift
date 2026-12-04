//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import Foundation

struct Comment: Identifiable, Decodable {
    let id: String
    let text: String
    let author: String?
    let createdAt: Date?

    private enum CodingKeys: String, CodingKey {
        case id, text, author, comment
        case createdAt = "created_at"
        case createdBy = "created_by"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let n = try? c.decode(Int.self, forKey: .id) { id = String(n) }
        else { id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString }
        text = (try? c.decode(String.self, forKey: .text))
            ?? (try? c.decode(String.self, forKey: .comment)) ?? ""
        author = (try? c.decode(String.self, forKey: .author))
            ?? (try? c.decode(String.self, forKey: .createdBy))
        createdAt = Issue.date(try? c.decode(String.self, forKey: .createdAt))
    }
}

struct NewIssueDraft {
    var title = ""
    var details = ""
    var notes = ""
    var acceptance = ""
    var type = "task"
    var priority = 2
    var assignee = ""
    var parent: String?
    var labels = ""
}

extension IssueStore {

    /// Applies the change locally first so the UI responds immediately, then runs the
    /// command and reloads to reconcile. A failure reloads too, which discards the guess.
    private func mutate(
        _ ids: [String],
        optimistic: ((inout Issue) -> Void)? = nil,
        command: [String]
    ) async {
        if let optimistic {
            applyOptimistic(ids: ids, change: optimistic)
        }
        await perform(command)
    }

    private func perform(_ command: [String]) async {
        setBusy(true)
        defer { setBusy(false) }
        do {
            try await cliRun(command)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        await load()
    }

    // MARK: - Field changes

    func setStatus(_ id: String, _ status: String) async {
        await mutate([id], optimistic: { $0.status = status },
                     command: ["update", id, "--status", status])
    }

    func setPriority(_ id: String, _ priority: Int) async {
        await mutate([id], optimistic: { $0.priority = priority },
                     command: ["priority", id, String(priority)])
    }

    func setAssignee(_ id: String, _ assignee: String) async {
        await mutate([id], optimistic: { $0.assignee = assignee.isEmpty ? nil : assignee },
                     command: ["assign", id, assignee])
    }

    func setType(_ id: String, _ type: String) async {
        await mutate([id], optimistic: { $0.issueType = type },
                     command: ["update", id, "--type", type])
    }

    func setTitle(_ id: String, _ title: String) async {
        await mutate([id], optimistic: { $0.title = title },
                     command: ["update", id, "--title", title])
    }

    func setDescription(_ id: String, _ text: String) async {
        await mutate([id], optimistic: { $0.details = text },
                     command: ["update", id, "--description", text])
    }

    func setNotes(_ id: String, _ text: String) async {
        await mutate([id], optimistic: { $0.notes = text },
                     command: ["update", id, "--notes", text])
    }

    func setAcceptance(_ id: String, _ text: String) async {
        await mutate([id], optimistic: { $0.acceptanceCriteria = text },
                     command: ["update", id, "--acceptance", text])
    }

    func setParent(_ id: String, _ parent: String?) async {
        await mutate([id], optimistic: { $0.parent = parent },
                     command: ["update", id, "--parent", parent ?? ""])
    }

    func appendNote(_ id: String, _ text: String) async {
        await perform(["note", id, text])
    }

    func close(_ id: String, reason: String) async {
        var command = ["close", id]
        if !reason.isEmpty { command += ["--reason", reason] }
        await mutate([id], optimistic: { $0.status = "closed" }, command: command)
    }

    func reopen(_ id: String, reason: String) async {
        var command = ["reopen", id]
        if !reason.isEmpty { command += ["--reason", reason] }
        await mutate([id], optimistic: { $0.status = "open" }, command: command)
    }

    /// Moves an issue to a status, as dropping a card on a board column does. Closing and
    /// reopening to open go through bd's own commands, as they do everywhere else in the app.
    /// Any other move, including out of closed, is a plain status update, which also clears
    /// closed_at.
    func move(_ id: String, to status: String) async {
        guard let issue = byID[id], issue.status != status else { return }
        let command: [String]
        if status == "closed" {
            command = ["close", id]
        } else if issue.isClosed, status == "open" {
            command = ["reopen", id]
        } else {
            command = ["update", id, "--status", status]
        }
        await mutate([id], optimistic: { $0.status = status }, command: command)
    }

    // MARK: - Structure

    func create(_ draft: NewIssueDraft) async -> String? {
        setBusy(true)
        defer { setBusy(false) }
        var command = ["create", draft.title, "--type", draft.type,
                       "--priority", String(draft.priority), "--silent"]
        if !draft.details.isEmpty { command += ["--description", draft.details] }
        if !draft.notes.isEmpty { command += ["--notes", draft.notes] }
        if !draft.acceptance.isEmpty { command += ["--acceptance", draft.acceptance] }
        if !draft.assignee.isEmpty { command += ["--assignee", draft.assignee] }
        if let parent = draft.parent, !parent.isEmpty { command += ["--parent", parent] }
        let labels = draft.labels.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if !labels.isEmpty { command += ["--labels", labels.joined(separator: ",")] }

        var newID: String?
        do {
            let output = try await cliText(command)
            newID = output.trimmingCharacters(in: .whitespacesAndNewlines)
                .split(separator: "\n").last.map(String.init)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        await load()
        if let newID, byID[newID] != nil { selectedID = newID }
        return newID
    }

    /// `bd link a b` means b blocks a, so the blocker is the second argument.
    func link(blocked: String, blocker: String, kind: DependencyKind) async {
        await perform(["link", blocked, blocker, "--type", kind.rawValue])
    }

    func unlink(issue: String, dependsOn: String) async {
        await perform(["dep", "remove", issue, dependsOn])
    }

    func delete(_ id: String) async {
        if selectedID == id { selectedID = nil }
        await perform(["delete", id, "--force"])
    }

    // MARK: - Custom statuses

    /// `status.custom` holds the entire custom set in one comma-separated value, so adding
    /// or removing one is a read-modify-write of the catalogue bd reported.
    func addCustomStatus(_ name: String, category: StatusCategory) async {
        let updated = statusCatalog.custom + [BeadStatus(name: name, category: category)]
        await writeCustomStatuses(updated)
    }

    func removeCustomStatus(_ name: String) async {
        await writeCustomStatuses(statusCatalog.custom.filter { $0.name != name })
    }

    func setCustomStatusCategory(_ name: String, to category: StatusCategory) async {
        let updated = statusCatalog.custom.map {
            $0.name == name ? BeadStatus(name: $0.name, category: category) : $0
        }
        await writeCustomStatuses(updated)
    }

    /* Clearing the last status writes an empty value rather than unsetting the key:
       `bd config unset status.custom` reports success and makes `config get` say "not set",
       but `bd statuses` keeps returning the removed status. Setting "" clears both. */
    private func writeCustomStatuses(_ statuses: [BeadStatus]) async {
        await perform(["config", "set", "status.custom",
                       statusCatalog.customConfigValue(replacing: statuses)])
    }

    func issueCount(usingStatus name: String) -> Int {
        statusCounts[name] ?? 0
    }

    // MARK: - Comments

    func comments(for id: String) async -> [Comment] {
        do { return try await cliJSON([Comment].self, ["comments", id]) } catch { return [] }
    }

    func addComment(_ id: String, _ text: String) async {
        await perform(["comments", "add", id, text])
    }
}
