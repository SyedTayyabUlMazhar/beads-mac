//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import SwiftUI

enum GraphScope: String, CaseIterable, Identifiable {
    case neighbourhood = "Around selection"
    case connected = "All linked"
    case filtered = "Current filter"
    var id: String { rawValue }
}

struct GraphView: View {
    @Bindable var store: IssueStore

    @State private var scope: GraphScope = .neighbourhood
    @State private var depth = 2
    @State private var layout = GraphLayout()
    @State private var scale: CGFloat = 0.75
    @State private var offset: CGSize = .zero
    @State private var panStart: CGSize = .zero
    @State private var zoomStart: CGFloat = 0.75
    @State private var viewport: CGSize = .zero
    @State private var building = false

    private static let textThreshold: CGFloat = 0.5

    var body: some View {
        VStack(spacing: 0) {
            controls
            Divider()
            canvas
        }
        .task(id: rebuildKey) { await rebuild() }
    }

    private var rebuildKey: String {
        "\(scope.rawValue)|\(depth)|\(store.selectedID ?? "")|\(store.visible.count)|\(store.edges.count)"
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Picker("Scope", selection: $scope) {
                ForEach(GraphScope.allCases) { Text($0.rawValue).tag($0) }
            }
            .labelsHidden()
            .frame(width: 155)

            if scope == .neighbourhood {
                Stepper("Depth \(depth)", value: $depth, in: 1...5).fixedSize()
            }

            if building { ProgressView().controlSize(.small) }

            Spacer()

            Text("\(layout.nodes.count) nodes · \(layout.edges.count) edges")
                .font(.caption).foregroundStyle(.secondary).monospacedDigit()

            Button { zoom(by: 1 / 1.25) } label: { Image(systemName: "minus.magnifyingglass") }
            Button { zoom(by: 1.25) } label: { Image(systemName: "plus.magnifyingglass") }
            Button("Fit") { fit() }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private var canvas: some View {
        GeometryReader { proxy in
            Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                draw(context: context, size: size)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .contentShape(.rect)
            .gesture(
                DragGesture()
                    .onChanged { value in
                        offset = CGSize(width: panStart.width + value.translation.width,
                                        height: panStart.height + value.translation.height)
                    }
                    .onEnded { _ in panStart = offset }
            )
            .gesture(
                MagnifyGesture()
                    .onChanged { value in
                        scale = min(max(zoomStart * value.magnification, 0.08), 3)
                    }
                    .onEnded { _ in zoomStart = scale }
            )
            .onTapGesture(coordinateSpace: .local) { point in select(at: point) }
            .onAppear { viewport = proxy.size; fit() }
            .onChange(of: proxy.size) { _, new in viewport = new }
            .overlay(alignment: .bottomLeading) { legend }
            .overlay {
                if layout.nodes.isEmpty && !building {
                    ContentUnavailableView("Nothing to graph", systemImage: "point.3.connected.trianglepath.dotted",
                                           description: Text(emptyHint))
                }
            }
        }
    }

    private var emptyHint: String {
        switch scope {
        case .neighbourhood: "Select an issue in the list to see what it blocks and what blocks it."
        case .connected: "No issues in this workspace have dependency links."
        case .filtered: "The current filter matches no issues."
        }
    }

    private var legend: some View {
        HStack(spacing: 12) {
            ForEach([DependencyKind.blocks, .parentChild, .related], id: \.self) { kind in
                HStack(spacing: 4) {
                    Rectangle().fill(Theme.edgeColor(kind)).frame(width: 14, height: 2)
                    Text(kind.label).font(.caption2)
                }
            }
        }
        .padding(7)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
        .padding(10)
    }

    // MARK: - Drawing

    private func draw(context: GraphicsContext, size: CGSize) {
        guard !layout.nodes.isEmpty else { return }
        var context = context
        context.translateBy(x: offset.width, y: offset.height)
        context.scaleBy(x: scale, y: scale)

        /* Only what is on screen is drawn: at a workspace-wide scope this is the
           difference between a few dozen nodes and several hundred per frame. */
        let visibleRect = CGRect(
            x: -offset.width / scale, y: -offset.height / scale,
            width: size.width / scale, height: size.height / scale
        ).insetBy(dx: -GraphLayout.nodeSize.width, dy: -GraphLayout.nodeSize.height)

        for edge in layout.edges {
            let bounds = CGRect(x: min(edge.from.x, edge.to.x), y: min(edge.from.y, edge.to.y),
                                width: abs(edge.to.x - edge.from.x) + 1,
                                height: abs(edge.to.y - edge.from.y) + 1)
            guard bounds.intersects(visibleRect) else { continue }
            var path = Path()
            path.move(to: edge.from)
            let dx = max((edge.to.x - edge.from.x) * 0.45, 24)
            path.addCurve(to: edge.to,
                          control1: CGPoint(x: edge.from.x + dx, y: edge.from.y),
                          control2: CGPoint(x: edge.to.x - dx, y: edge.to.y))
            context.stroke(path, with: .color(Theme.edgeColor(edge.kind).opacity(0.55)),
                           lineWidth: edge.kind == .blocks ? 1.6 : 1.1)
        }

        let drawText = scale >= Self.textThreshold
        for node in layout.nodes {
            guard node.frame.intersects(visibleRect), let issue = store.byID[node.id] else { continue }
            let isSelected = node.id == store.selectedID
            let shape = Path(roundedRect: node.frame, cornerRadius: 8)
            context.fill(shape, with: .color(Color(nsColor: .controlBackgroundColor)))
            context.fill(
                Path(roundedRect: CGRect(x: node.frame.minX, y: node.frame.minY,
                                         width: 4, height: node.frame.height), cornerRadius: 2),
                with: .color(Theme.statusColor(issue.status)))
            context.stroke(shape,
                           with: .color(isSelected ? .accentColor : Color.secondary.opacity(0.35)),
                           lineWidth: isSelected ? 2.5 : 1)

            guard drawText else { continue }
            let inset = CGRect(x: node.frame.minX + 10, y: node.frame.minY + 6,
                               width: node.frame.width - 18, height: 16)
            context.draw(
                context.resolve(Text(issue.id.suffix(while: { $0 != "-" }))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)),
                in: inset)
            context.draw(
                context.resolve(Text(issue.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(issue.isClosed ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))),
                in: CGRect(x: inset.minX, y: inset.maxY, width: inset.width, height: 30))
        }
    }

    // MARK: - Interaction

    private func select(at point: CGPoint) {
        let graphPoint = CGPoint(x: (point.x - offset.width) / scale,
                                 y: (point.y - offset.height) / scale)
        if let id = layout.node(at: graphPoint) { store.selectedID = id }
    }

    private func zoom(by factor: CGFloat) {
        let centre = CGPoint(x: viewport.width / 2, y: viewport.height / 2)
        let before = CGPoint(x: (centre.x - offset.width) / scale, y: (centre.y - offset.height) / scale)
        scale = min(max(scale * factor, 0.08), 3)
        zoomStart = scale
        offset = CGSize(width: centre.x - before.x * scale, height: centre.y - before.y * scale)
        panStart = offset
    }

    private func fit() {
        guard layout.size.width > 0, viewport.width > 0 else { return }
        scale = min(max(fitScale, 0.08), 1.4)
        zoomStart = scale
        offset = CGSize(width: (viewport.width - layout.size.width * scale) / 2,
                        height: (viewport.height - layout.size.height * scale) / 2)
        panStart = offset
    }

    private var fitScale: CGFloat {
        let margin: CGFloat = 40
        return min((viewport.width - margin) / layout.size.width,
                   (viewport.height - margin) / layout.size.height)
    }

    /* Fitting a tall graph drops below the scale at which labels are drawn, so the
       opening view centres on the selected issue at a readable zoom instead. */
    private func focusOnSelection() {
        guard layout.size.width > 0, viewport.width > 0 else { return }
        guard fitScale < Self.textThreshold,
              let id = store.selectedID, let frame = layout.frames[id] else {
            fit()
            return
        }
        scale = min(max(fitScale, 0.7), 1.2)
        zoomStart = scale
        offset = CGSize(width: viewport.width / 2 - frame.midX * scale,
                        height: viewport.height / 2 - frame.midY * scale)
        panStart = offset
    }

    // MARK: - Layout

    private func rebuild() async {
        building = true
        defer { building = false }
        let ids = scopedIDs()
        let edges = store.edges
        let built = await Task.detached(priority: .userInitiated) {
            GraphLayout.build(nodeIDs: ids, edges: edges)
        }.value
        layout = built
        focusOnSelection()
    }

    private func scopedIDs() -> [String] {
        switch scope {
        case .filtered:
            return store.visible.map(\.id)
        case .connected:
            var linked = Set<String>()
            for edge in store.edges { linked.insert(edge.from); linked.insert(edge.to) }
            return store.issues.map(\.id).filter(linked.contains)
        case .neighbourhood:
            guard let root = store.selectedID, store.byID[root] != nil else { return [] }
            var neighbours: [String: [String]] = [:]
            for edge in store.edges {
                neighbours[edge.from, default: []].append(edge.to)
                neighbours[edge.to, default: []].append(edge.from)
            }
            var seen: Set<String> = [root]
            var frontier = [root]
            for _ in 0..<depth {
                var next: [String] = []
                for id in frontier {
                    for peer in neighbours[id] ?? [] where seen.insert(peer).inserted {
                        next.append(peer)
                    }
                }
                frontier = next
                if frontier.isEmpty { break }
            }
            return store.issues.map(\.id).filter(seen.contains)
        }
    }
}
