//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import SwiftUI

enum Theme {
    static func statusColor(_ status: String) -> Color {
        switch status {
        case "open": .blue
        case "in_progress": .orange
        case "blocked": .red
        case "closed": .secondary
        case "ai_verified": .purple
        case "deferred": .teal
        case "pinned": .yellow
        case "hooked": .pink
        default: hashedColor(for: status)
        }
    }

    /* Custom statuses and assignees have no fixed colour, so derive a stable one from the
       name rather than painting every one of them grey. */
    static func hashedColor(for text: String) -> Color {
        var hash: UInt64 = 5381
        for byte in text.utf8 { hash = (hash &* 33) &+ UInt64(byte) }
        return Color(hue: Double(hash % 360) / 360, saturation: 0.55, brightness: 0.85)
    }

    static func statusLabel(_ status: String) -> String {
        status.split(separator: "_").map(\.capitalized).joined(separator: " ")
    }

    static func priorityColor(_ priority: Int) -> Color {
        switch priority {
        case 0: .red
        case 1: .orange
        case 2: .blue
        case 3: .gray
        default: .secondary
        }
    }

    static func typeIcon(_ type: String) -> String {
        switch type {
        case "bug": "ladybug.fill"
        case "feature": "sparkles"
        case "epic": "square.stack.3d.up.fill"
        case "chore": "wrench.and.screwdriver.fill"
        case "decision": "signpost.right.fill"
        case "spike": "magnifyingglass"
        case "story": "book.fill"
        case "milestone": "flag.fill"
        default: "checkmark.circle"
        }
    }

    static func edgeColor(_ kind: DependencyKind) -> Color {
        switch kind {
        case .blocks: .red
        case .parentChild: .blue
        case .supersedes: .purple
        case .related: .green
        default: .gray
        }
    }
}

struct Pill: View {
    let text: String
    let color: Color
    var filled = false

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(filled ? 0.9 : 0.15), in: Capsule())
            .foregroundStyle(filled ? .white : color)
    }
}

extension Date {
    var relativeShort: String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f.localizedString(for: self, relativeTo: .now)
    }
}
