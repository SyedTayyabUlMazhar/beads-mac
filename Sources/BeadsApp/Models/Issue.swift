//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import Foundation

enum Priority: Int, CaseIterable, Identifiable, Hashable {
    case critical = 0, high = 1, medium = 2, low = 3, backlog = 4

    var id: Int { rawValue }
    var label: String {
        switch self {
        case .critical: "Critical"
        case .high: "High"
        case .medium: "Medium"
        case .low: "Low"
        case .backlog: "Backlog"
        }
    }
    var short: String { "P\(rawValue)" }
}

enum DependencyKind: String, Hashable {
    case blocks, related, tracks, supersedes
    case parentChild = "parent-child"
    case discoveredFrom = "discovered-from"

    var label: String {
        switch self {
        case .blocks: "Blocks"
        case .related: "Related"
        case .tracks: "Tracks"
        case .supersedes: "Supersedes"
        case .parentChild: "Parent/child"
        case .discoveredFrom: "Discovered from"
        }
    }
}

struct Dependency: Hashable, Decodable {
    let issueID: String
    let dependsOnID: String
    let rawType: String

    var kind: DependencyKind? { DependencyKind(rawValue: rawType) }

    private enum CodingKeys: String, CodingKey {
        case issueID = "issue_id"
        case dependsOnID = "depends_on_id"
        case rawType = "type"
    }
}

/// One beads issue. Every field beyond id/title/status/priority/type is optional because
/// a survey of the live database found each of them missing on at least some issues.
struct Issue: Identifiable, Hashable, Decodable {
    let id: String
    var title: String
    var details: String?
    var notes: String?
    var acceptanceCriteria: String?
    var design: String?
    var closeReason: String?
    var status: String
    var priority: Int
    var issueType: String
    var owner: String?
    var assignee: String?
    var createdBy: String?
    var createdAt: Date?
    var updatedAt: Date?
    var startedAt: Date?
    var closedAt: Date?
    var labels: [String]
    var parent: String?
    var dependencies: [Dependency]
    var commentCount: Int

    /// Lowercased concatenation of the searchable fields, built once at decode time so
    /// filtering never lowercases a string again.
    private(set) var haystack: String = ""

    var priorityValue: Priority { Priority(rawValue: priority) ?? .medium }
    var isClosed: Bool { status == "closed" }

    private enum CodingKeys: String, CodingKey {
        case id, title, status, priority, notes, design, owner, assignee, parent, labels
        case details = "description"
        case acceptanceCriteria = "acceptance_criteria"
        case closeReason = "close_reason"
        case issueType = "issue_type"
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case startedAt = "started_at"
        case closedAt = "closed_at"
        case dependencies
        case commentCount = "comment_count"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        details = try c.decodeIfPresent(String.self, forKey: .details)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        acceptanceCriteria = try c.decodeIfPresent(String.self, forKey: .acceptanceCriteria)
        design = try c.decodeIfPresent(String.self, forKey: .design)
        closeReason = try c.decodeIfPresent(String.self, forKey: .closeReason)
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? "open"
        issueType = try c.decodeIfPresent(String.self, forKey: .issueType) ?? "task"
        owner = try c.decodeIfPresent(String.self, forKey: .owner)
        assignee = try c.decodeIfPresent(String.self, forKey: .assignee)
        createdBy = try c.decodeIfPresent(String.self, forKey: .createdBy)
        labels = try c.decodeIfPresent([String].self, forKey: .labels) ?? []
        parent = try c.decodeIfPresent(String.self, forKey: .parent)
        dependencies = try c.decodeIfPresent([Dependency].self, forKey: .dependencies) ?? []
        commentCount = try c.decodeIfPresent(Int.self, forKey: .commentCount) ?? 0

        /* `bd list` emits priority as a number, `bd show` as a string. */
        if let n = try? c.decode(Int.self, forKey: .priority) {
            priority = n
        } else if let s = try? c.decode(String.self, forKey: .priority) {
            priority = Int(s.trimmingCharacters(in: CharacterSet(charactersIn: "Pp"))) ?? 2
        } else {
            priority = 2
        }

        createdAt = Self.date(try c.decodeIfPresent(String.self, forKey: .createdAt))
        updatedAt = Self.date(try c.decodeIfPresent(String.self, forKey: .updatedAt))
        startedAt = Self.date(try c.decodeIfPresent(String.self, forKey: .startedAt))
        closedAt = Self.date(try c.decodeIfPresent(String.self, forKey: .closedAt))

        haystack = [id, title, details ?? "", notes ?? "", assignee ?? "", labels.joined(separator: " ")]
            .joined(separator: "\u{1}")
            .lowercased()
    }

    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    private static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func date(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        return plain.date(from: s) ?? fractional.date(from: s)
    }

    static func == (a: Issue, b: Issue) -> Bool { a.id == b.id && a.updatedAt == b.updatedAt }
    func hash(into h: inout Hasher) { h.combine(id) }
}
