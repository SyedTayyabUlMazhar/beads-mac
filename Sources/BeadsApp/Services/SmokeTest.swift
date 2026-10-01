//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import Foundation

/// Headless check of everything the UI depends on: locating bd, loading a workspace,
/// decoding it, building the indices and laying out the graph. Run with
/// `BEADSAPP_SMOKE=<workspace path>` to exercise the whole stack without a window.
enum SmokeTest {
    static var requestedWorkspace: String? {
        ProcessInfo.processInfo.environment["BEADSAPP_SMOKE"]
    }

    static func run(workspacePath: String) -> Never {
        let clock = Date()
        guard let executable = BeadsCLI.locate() else {
            FileHandle.standardError.write(Data("FAIL: bd not found\n".utf8))
            exit(1)
        }
        print("bd: \(executable.path)")

        let workspace = URL(fileURLWithPath: workspacePath)
        let cli = BeadsCLI(executable: executable, workspace: workspace)
        let done = DispatchSemaphore(value: 0)
        var failure: String?

        Task {
            defer { done.signal() }
            do {
                let loaded = Date()
                let data = try await cli.run(["list", "--all", "--json", "--limit", "0", "--no-pager"])
                let fetch = Date().timeIntervalSince(loaded)
                let issues = try JSONDecoder().decode([Issue].self, from: data)
                let parse = Date().timeIntervalSince(loaded) - fetch

                var edges: [Edge] = []
                var byID = Set(issues.map(\.id))
                for issue in issues {
                    for dep in issue.dependencies where byID.contains(dep.dependsOnID) {
                        guard let kind = dep.kind else { continue }
                        edges.append(Edge(from: dep.dependsOnID, to: issue.id, kind: kind))
                    }
                }
                byID.removeAll()

                let linked = Set(edges.flatMap { [$0.from, $0.to] })
                let layoutStart = Date()
                let layout = GraphLayout.build(
                    nodeIDs: issues.map(\.id).filter(linked.contains), edges: edges)
                let layoutTime = Date().timeIntervalSince(layoutStart)

                let statuses = Dictionary(grouping: issues, by: \.status).mapValues(\.count)
                let priorities = Dictionary(grouping: issues, by: \.priority).mapValues(\.count)
                let withParent = issues.count { $0.parent != nil }
                let undecodedPriority = issues.count { $0.priority < 0 || $0.priority > 4 }

                print("""
                    issues: \(issues.count)   fetch: \(ms(fetch))   decode: \(ms(parse))
                    statuses: \(statuses.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " "))
                    priorities: \(priorities.sorted { $0.key < $1.key }.map { "P\($0.key)=\($0.value)" }.joined(separator: " "))
                    parented: \(withParent)   edges: \(edges.count)   out-of-range priority: \(undecodedPriority)
                    graph: \(layout.nodes.count) nodes, \(layout.edges.count) edges, \
                    canvas \(Int(layout.size.width))x\(Int(layout.size.height)), layout: \(ms(layoutTime))
                    titles decoded: \(issues.count { !$0.title.isEmpty })/\(issues.count)
                    """)

                if issues.isEmpty { failure = "no issues decoded" }
                if layout.nodes.count != layout.frames.count { failure = "layout dropped nodes" }
                let overlapping = detectOverlaps(layout)
                if overlapping > 0 { failure = "\(overlapping) overlapping node pairs" }
            } catch {
                failure = "\(error)"
            }
        }
        done.wait()

        if let failure {
            FileHandle.standardError.write(Data("FAIL: \(failure)\n".utf8))
            exit(1)
        }
        print("OK in \(ms(Date().timeIntervalSince(clock)))")
        exit(0)
    }

    private static func detectOverlaps(_ layout: GraphLayout) -> Int {
        var byColumn: [Int: [CGRect]] = [:]
        for node in layout.nodes {
            byColumn[Int(node.frame.minX.rounded()), default: []].append(node.frame)
        }
        var overlaps = 0
        for (_, rects) in byColumn {
            let sorted = rects.sorted { $0.minY < $1.minY }
            for i in 1..<max(sorted.count, 1) where sorted[i].minY < sorted[i - 1].maxY {
                overlaps += 1
            }
        }
        return overlaps
    }

    private static func ms(_ seconds: TimeInterval) -> String {
        String(format: "%.0fms", seconds * 1000)
    }
}

extension Array {
    func count(where predicate: (Element) -> Bool) -> Int {
        reduce(0) { predicate($1) ? $0 + 1 : $0 }
    }
}
