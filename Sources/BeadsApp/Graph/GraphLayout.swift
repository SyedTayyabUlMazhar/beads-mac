//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import CoreGraphics
import Foundation

struct LaidOutNode: Identifiable, Hashable {
    let id: String
    let frame: CGRect
}

struct LaidOutEdge: Hashable {
    let from: CGPoint
    let to: CGPoint
    let kind: DependencyKind
}

struct GraphLayout {
    var nodes: [LaidOutNode] = []
    var edges: [LaidOutEdge] = []
    var frames: [String: CGRect] = [:]
    var size: CGSize = .zero

    static let nodeSize = CGSize(width: 196, height: 56)
    static let hGap: CGFloat = 76
    static let vGap: CGFloat = 18

    static func empty() -> GraphLayout { GraphLayout() }

    /// Sugiyama-style layering: longest-path layers, barycenter ordering to cut crossings,
    /// then straight coordinate assignment. Cycles are tolerated by capping relaxation.
    static func build(nodeIDs: [String], edges allEdges: [Edge]) -> GraphLayout {
        guard !nodeIDs.isEmpty else { return GraphLayout() }
        let present = Set(nodeIDs)
        let edges = allEdges.filter { present.contains($0.from) && present.contains($0.to) }

        var outgoing: [String: [String]] = [:]
        var incoming: [String: [String]] = [:]
        for e in edges where e.from != e.to {
            outgoing[e.from, default: []].append(e.to)
            incoming[e.to, default: []].append(e.from)
        }

        let connected = nodeIDs.filter { outgoing[$0] != nil || incoming[$0] != nil }
        let isolated = nodeIDs.filter { outgoing[$0] == nil && incoming[$0] == nil }

        var layer: [String: Int] = [:]
        for id in connected { layer[id] = 0 }
        let rounds = min(connected.count, 128)
        for _ in 0..<max(rounds, 1) {
            var changed = false
            for e in edges where e.from != e.to {
                let candidate = (layer[e.from] ?? 0) + 1
                if candidate > (layer[e.to] ?? 0), candidate < connected.count {
                    layer[e.to] = candidate
                    changed = true
                }
            }
            if !changed { break }
        }

        var columns: [Int: [String]] = [:]
        for id in connected { columns[layer[id] ?? 0, default: []].append(id) }
        for key in columns.keys { columns[key]?.sort() }

        let maxLayer = columns.keys.max() ?? 0
        var order: [String: Int] = [:]
        for key in columns.keys {
            for (index, id) in (columns[key] ?? []).enumerated() { order[id] = index }
        }

        /* Four alternating barycenter sweeps: enough to untangle typical issue graphs
           without the cost of a full crossing count. */
        for pass in 0..<4 {
            let range = pass % 2 == 0 ? Array(0...maxLayer) : Array((0...maxLayer).reversed())
            for key in range {
                guard var column = columns[key], column.count > 1 else { continue }
                let neighbours = pass % 2 == 0 ? incoming : outgoing
                let barycentre: [String: Double] = column.reduce(into: [:]) { result, id in
                    let peers = (neighbours[id] ?? []).compactMap { order[$0] }
                    result[id] = peers.isEmpty
                        ? Double(order[id] ?? 0)
                        : Double(peers.reduce(0, +)) / Double(peers.count)
                }
                column.sort {
                    let a = barycentre[$0] ?? 0, b = barycentre[$1] ?? 0
                    return a == b ? $0 < $1 : a < b
                }
                columns[key] = column
                for (index, id) in column.enumerated() { order[id] = index }
            }
        }

        let step = nodeSize.height + vGap
        let tallest = columns.values.map(\.count).max() ?? 0
        let contentHeight = CGFloat(max(tallest, 1)) * step - vGap

        var frames: [String: CGRect] = [:]
        for key in columns.keys.sorted() {
            let column = columns[key] ?? []
            let columnHeight = CGFloat(column.count) * step - vGap
            let top = (contentHeight - columnHeight) / 2
            for (index, id) in column.enumerated() {
                frames[id] = CGRect(
                    x: CGFloat(key) * (nodeSize.width + hGap),
                    y: top + CGFloat(index) * step,
                    width: nodeSize.width, height: nodeSize.height)
            }
        }

        /* Unconnected issues would otherwise stack into one unreadable column, so they
           are packed into a grid off to the right of the graph proper. */
        var width = CGFloat(maxLayer + (connected.isEmpty ? 0 : 1)) * (nodeSize.width + hGap)
        var height = contentHeight
        if !isolated.isEmpty {
            let originX = connected.isEmpty ? 0 : width + hGap
            let rows = max(Int((contentHeight / step).rounded(.down)), 1)
            let capped = min(rows, max(isolated.count, 1))
            for (index, id) in isolated.enumerated() {
                let column = index / capped, row = index % capped
                frames[id] = CGRect(
                    x: originX + CGFloat(column) * (nodeSize.width + hGap),
                    y: CGFloat(row) * step,
                    width: nodeSize.width, height: nodeSize.height)
            }
            let columnsUsed = (isolated.count + capped - 1) / capped
            width = originX + CGFloat(columnsUsed) * (nodeSize.width + hGap)
            height = max(height, CGFloat(min(isolated.count, capped)) * step - vGap)
        }

        var layout = GraphLayout()
        layout.frames = frames
        layout.nodes = nodeIDs.compactMap { id in
            frames[id].map { LaidOutNode(id: id, frame: $0) }
        }
        layout.edges = edges.compactMap { e in
            guard let a = frames[e.from], let b = frames[e.to] else { return nil }
            return LaidOutEdge(
                from: CGPoint(x: a.maxX, y: a.midY),
                to: CGPoint(x: b.minX, y: b.midY),
                kind: e.kind)
        }
        layout.size = CGSize(width: max(width - hGap, nodeSize.width),
                             height: max(height, nodeSize.height))
        return layout
    }

    func node(at point: CGPoint) -> String? {
        nodes.last { $0.frame.contains(point) }?.id
    }
}
