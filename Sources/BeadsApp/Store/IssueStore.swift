//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import Foundation
import Observation

enum SortField: String, CaseIterable, Identifiable {
    case priority, updated, created, status, type, id, title
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

struct Edge: Hashable {
    let from: String
    let to: String
    let kind: DependencyKind
}

@MainActor
@Observable
final class IssueStore {
    private(set) var issues: [Issue] = []
    private(set) var byID: [String: Issue] = [:]
    private(set) var childrenOf: [String: [String]] = [:]
    private(set) var blockersOf: [String: [String]] = [:]
    private(set) var blockingOf: [String: [String]] = [:]
    private(set) var edges: [Edge] = []

    private(set) var allStatuses: [String] = []
    private(set) var allTypes: [String] = []
    private(set) var allAssignees: [String] = []
    private(set) var statusCatalog = StatusCatalog()
    private(set) var statusCounts: [String: Int] = [:]
    private(set) var typeCounts: [String: Int] = [:]
    private(set) var priorityCounts: [Int: Int] = [:]

    private(set) var visible: [Issue] = []
    /// `visible` before the status filters and "Hide closed" are applied, in the same order.
    private(set) var boardVisible: [Issue] = []
    private(set) var isLoading = false
    private(set) var isBusy = false
    var errorMessage: String?
    var searchFocusRequest = 0
    var selectedID: String? {
        didSet { UserDefaults.standard.set(selectedID, forKey: Self.selectionKey) }
    }

    static let selectionKey = "beadsSelectedIssue"

    var search = "" { didSet { if search != oldValue { refilterInternal() } } }
    var statusFilter: Set<String> = [] { didSet { refilterInternal() } }
    var typeFilter: Set<String> = [] { didSet { refilterInternal() } }
    var priorityFilter: Set<Int> = [] { didSet { refilterInternal() } }
    var assigneeFilter: String? { didSet { refilterInternal() } }
    var hideClosed = true { didSet { refilterInternal() } }
    var readyOnly = false { didSet { refilterInternal() } }
    var sort: SortField = .priority { didSet { refilterInternal() } }
    var ascending = true { didSet { refilterInternal() } }

    private let cli: BeadsCLI
    private(set) var workspace: URL

    init(cli: BeadsCLI, workspace: URL) {
        self.cli = cli
        self.workspace = workspace
    }

    var selected: Issue? { selectedID.flatMap { byID[$0] } }

    func changeWorkspace(to url: URL) async {
        workspace = url
        selectedID = nil
        await cli.setWorkspace(url)
        await load()
    }

    // MARK: - Loading

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let data = try await cli.run(["list", "--all", "--json", "--limit", "0", "--no-pager"])
            let decoded: [Issue] = try await Self.decode(data)
            statusCatalog = (try? await cli.runJSON(StatusCatalog.self, ["statuses"])) ?? statusCatalog
            apply(decoded)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Decoding 700+ issues is pure CPU, so it runs off the main actor.
    private nonisolated static func decode(_ data: Data) async throws -> [Issue] {
        try await Task.detached(priority: .userInitiated) {
            try JSONDecoder().decode([Issue].self, from: data)
        }.value
    }

    private func apply(_ list: [Issue]) {
        issues = list
        byID = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { _, b in b })
        reindexInternal()
        refilterInternal()
        if selectedID == nil,
           let remembered = UserDefaults.standard.string(forKey: Self.selectionKey),
           byID[remembered] != nil {
            selectedID = remembered
        }
        if let selectedID, byID[selectedID] == nil { self.selectedID = nil }
    }

    func reindexInternal() {
        var children: [String: [String]] = [:]
        var blockers: [String: [String]] = [:]
        var blocking: [String: [String]] = [:]
        var allEdges: [Edge] = []
        var assignees = Set<String>()
        var statuses: [String: Int] = [:], types: [String: Int] = [:], priorities: [Int: Int] = [:]

        for issue in issues {
            statuses[issue.status, default: 0] += 1
            types[issue.issueType, default: 0] += 1
            priorities[issue.priority, default: 0] += 1
            if let a = issue.assignee, !a.isEmpty { assignees.insert(a) }
            if let parent = issue.parent { children[parent, default: []].append(issue.id) }

            for dep in issue.dependencies {
                guard let kind = dep.kind, byID[dep.dependsOnID] != nil else { continue }
                /* depends_on_id is the thing depended upon: for `blocks` it is the blocker. */
                switch kind {
                case .blocks:
                    blockers[issue.id, default: []].append(dep.dependsOnID)
                    blocking[dep.dependsOnID, default: []].append(issue.id)
                    allEdges.append(Edge(from: dep.dependsOnID, to: issue.id, kind: .blocks))
                case .parentChild:
                    allEdges.append(Edge(from: dep.dependsOnID, to: issue.id, kind: .parentChild))
                default:
                    allEdges.append(Edge(from: dep.dependsOnID, to: issue.id, kind: kind))
                }
            }
        }

        childrenOf = children
        blockersOf = blockers
        blockingOf = blocking
        edges = allEdges
        statusCounts = statuses
        typeCounts = types
        priorityCounts = priorities
        /* bd's own list first, then anything an issue still uses that bd no longer defines,
           so removing a status never hides the issues left behind in it. */
        let known = statusCatalog.allNames
        allStatuses = known + statuses.keys.filter { !known.contains($0) }.sorted()
        allTypes = types.keys.sorted()
        allAssignees = assignees.sorted()
    }

    /// An issue is ready when nothing it depends on is still open.
    func isReady(_ issue: Issue) -> Bool {
        guard !issue.isClosed else { return false }
        return (blockersOf[issue.id] ?? []).allSatisfy { byID[$0]?.isClosed ?? true }
    }

    // MARK: - Filtering

    func refilterInternal() {
        let needle = search.trimmingCharacters(in: .whitespaces).lowercased()
        let terms = needle.split(separator: " ").map(String.init)

        /* Status is left out here: the board's columns are the status dimension, so it
           shows every status and applies the status filters per column instead. */
        var result = issues.filter { issue in
            if !typeFilter.isEmpty, !typeFilter.contains(issue.issueType) { return false }
            if !priorityFilter.isEmpty, !priorityFilter.contains(issue.priority) { return false }
            if let assigneeFilter, issue.assignee != assigneeFilter { return false }
            if !terms.isEmpty, !terms.allSatisfy({ issue.haystack.contains($0) }) { return false }
            return true
        }
        if readyOnly { result = result.filter(isReady) }

        let asc = ascending
        result.sort { a, b in
            let ordered: Bool
            switch sort {
            case .priority:
                ordered = a.priority == b.priority
                    ? (a.updatedAt ?? .distantPast) > (b.updatedAt ?? .distantPast)
                    : a.priority < b.priority
            case .updated: ordered = (a.updatedAt ?? .distantPast) > (b.updatedAt ?? .distantPast)
            case .created: ordered = (a.createdAt ?? .distantPast) > (b.createdAt ?? .distantPast)
            case .status: ordered = a.status == b.status ? a.id < b.id : a.status < b.status
            case .type: ordered = a.issueType == b.issueType ? a.id < b.id : a.issueType < b.issueType
            case .id: ordered = a.id < b.id
            case .title: ordered = a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            }
            return asc ? ordered : !ordered
        }
        boardVisible = result
        visible = result.filter(passesStatusFilters)
    }

    /// Whether the list shows an issue in this status. The board asks the same question per
    /// column, so that a closed column honours "Hide closed" exactly as the list does.
    func showsStatus(_ status: String) -> Bool {
        if !statusFilter.isEmpty { return statusFilter.contains(status) }
        return !(hideClosed && status == "closed")
    }

    private func passesStatusFilters(_ issue: Issue) -> Bool { showsStatus(issue.status) }

    // MARK: - Shared plumbing for the mutations extension

    func setBusy(_ value: Bool) { isBusy = value }

    func cliRun(_ arguments: [String]) async throws { try await cli.run(arguments) }

    func cliText(_ arguments: [String]) async throws -> String {
        try await cli.runText(arguments)
    }

    func cliJSON<T: Decodable>(_ type: T.Type, _ arguments: [String]) async throws -> T {
        try await cli.runJSON(type, arguments)
    }

    func applyOptimistic(ids: [String], change: (inout Issue) -> Void) {
        for id in ids {
            guard var issue = byID[id] else { continue }
            change(&issue)
            issue.updatedAt = Date()
            byID[id] = issue
            if let index = issues.firstIndex(where: { $0.id == id }) { issues[index] = issue }
        }
        reindexInternal()
        refilterInternal()
    }

    func clearFilters() {
        statusFilter = []; typeFilter = []; priorityFilter = []
        assigneeFilter = nil; search = ""; readyOnly = false
    }
}
