//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import Foundation

enum StatusCategory: String, CaseIterable, Identifiable, Decodable {
    case active, wip, done, frozen

    var id: String { rawValue }
    var label: String {
        switch self {
        case .active: "Active"
        case .wip: "In flight"
        case .done: "Done"
        case .frozen: "Frozen"
        }
    }
    var explanation: String {
        switch self {
        case .active: "Available to work on"
        case .wip: "Being worked on, counts as open"
        case .done: "Complete; treated like closed"
        case .frozen: "Parked, hidden from ready work"
        }
    }
}

struct BeadStatus: Identifiable, Hashable, Decodable {
    let name: String
    let category: StatusCategory
    var description: String?
    var icon: String?

    var id: String { name }
}

/// The statuses `bd` itself recognises, which is a superset of those any issue happens to
/// use. Loaded from `bd statuses --json` so a newly created status appears before anything
/// has been moved into it.
struct StatusCatalog: Decodable {
    var builtIn: [BeadStatus] = []
    var custom: [BeadStatus] = []

    private enum CodingKeys: String, CodingKey {
        case builtIn = "built_in_statuses"
        case custom = "custom_statuses"
    }

    init() {}

    /* bd omits custom_statuses entirely when there are none, and the synthesised decoder
       would reject that rather than use the empty default. */
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        builtIn = try c.decodeIfPresent([BeadStatus].self, forKey: .builtIn) ?? []
        custom = try c.decodeIfPresent([BeadStatus].self, forKey: .custom) ?? []
    }

    var allNames: [String] { builtIn.map(\.name) + custom.map(\.name) }

    func category(of name: String) -> StatusCategory? {
        (builtIn + custom).first { $0.name == name }?.category
    }

    func isCustom(_ name: String) -> Bool { custom.contains { $0.name == name } }

    /// Left-to-right order for board columns: workflow order by category (to do, in flight,
    /// done, then parked), bd's own order within a category. A status bd no longer defines
    /// has no category, so it goes with the in-flight ones rather than being lost at an end.
    func boardOrder(_ names: [String]) -> [String] {
        func rank(_ name: String) -> Double {
            switch category(of: name) {
            case .active: 0
            case .wip: 1
            case nil: 1.5
            case .done: 2
            case .frozen: 3
            }
        }
        return names.enumerated()
            .sorted { a, b in
                let (ra, rb) = (rank(a.element), rank(b.element))
                return ra == rb ? a.offset < b.offset : ra < rb
            }
            .map(\.element)
    }

    /// The exact `status.custom` value bd expects: comma-separated `name:category` pairs.
    func customConfigValue(replacing replacement: [BeadStatus]) -> String {
        replacement.map { "\($0.name):\($0.category.rawValue)" }.joined(separator: ",")
    }

    static let namePattern = "^[a-z][a-z0-9_]*$"

    /// bd rejects the whole `status.custom` value if any entry is malformed, so the same
    /// rules are enforced before the call rather than after it fails.
    func validationFailure(forNewName name: String) -> String? {
        if name.isEmpty { return "Enter a name." }
        if name.range(of: Self.namePattern, options: .regularExpression) == nil {
            return "Use lowercase letters, digits and underscores, starting with a letter."
        }
        if builtIn.contains(where: { $0.name == name }) {
            return "\(name) is a built-in status."
        }
        if custom.contains(where: { $0.name == name }) {
            return "\(name) already exists."
        }
        return nil
    }
}
