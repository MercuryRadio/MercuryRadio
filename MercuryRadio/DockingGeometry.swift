import Foundation
import CoreGraphics

nonisolated enum DockingGeometry {
    static func touches(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 1) -> Bool {
        let overlapX = min(a.maxX, b.maxX) - max(a.minX, b.minX)
        let overlapY = min(a.maxY, b.maxY) - max(a.minY, b.minY)
        return (overlapY > 1 && min(abs(a.maxX - b.minX), abs(b.maxX - a.minX)) <= tolerance)
            || (overlapX > 1 && min(abs(a.maxY - b.minY), abs(b.maxY - a.minY)) <= tolerance)
    }

    static func connected(to start: Int, frames: [CGRect]) -> Set<Int> {
        guard frames.indices.contains(start) else { return [] }
        var found: Set<Int> = [start]
        var pending = [start]
        while let index = pending.popLast() {
            for other in frames.indices where !found.contains(other) && touches(frames[index], frames[other]) {
                found.insert(other); pending.append(other)
            }
        }
        return found
    }

    enum Edge: CaseIterable { case left, right, below, above }
    enum Alignment { case start, end }

    /// One complete panel attachment, rather than unrelated X/Y candidates.
    struct Attachment {
        let movingIndex: Int
        let peerIndex: Int
        let edge: Edge
        var alignment: Alignment?

        private var horizontal: Bool { edge == .left || edge == .right }
        private func secondary(_ frame: CGRect, _ peer: CGRect, _ alignment: Alignment) -> CGFloat {
            if horizontal { return alignment == .start ? peer.minY - frame.minY : peer.maxY - frame.maxY }
            return alignment == .start ? peer.minX - frame.minX : peer.maxX - frame.maxX
        }
        mutating func correction(moving: [CGRect], peers: [CGRect], distance: CGFloat, alignmentDistance: CGFloat = 10) -> CGSize? {
            guard moving.indices.contains(movingIndex), peers.indices.contains(peerIndex) else { return nil }
            let frame = moving[movingIndex], peer = peers[peerIndex]
            let primary: CGFloat
            switch edge {
            case .left: primary = peer.minX - frame.maxX
            case .right: primary = peer.maxX - frame.minX
            case .below: primary = peer.minY - frame.maxY
            case .above: primary = peer.maxY - frame.minY
            }
            guard abs(primary) <= distance else { return nil }
            if let current = alignment, abs(secondary(frame, peer, current)) > distance { alignment = nil }
            if alignment == nil {
                // Stable tie-breaking: visually align top edges for side-by-side panels.
                let choices: [Alignment] = horizontal ? [.end, .start] : [.start, .end]
                for choice in choices where abs(secondary(frame, peer, choice)) <= alignmentDistance {
                    if alignment == nil || abs(secondary(frame, peer, choice)) < abs(secondary(frame, peer, alignment!)) {
                        alignment = choice
                    }
                }
            }
            let along = alignment.map { secondary(frame, peer, $0) } ?? 0
            let offset = horizontal ? CGSize(width: primary, height: along) : CGSize(width: along, height: primary)
            let result = frame.offsetBy(dx: offset.width, dy: offset.height)
            let overlap = horizontal ? min(result.maxY, peer.maxY) - max(result.minY, peer.minY)
                                     : min(result.maxX, peer.maxX) - max(result.minX, peer.minX)
            guard overlap > 1 else { return nil }
            return offset
        }
    }

    static func attachment(moving: [CGRect], against peers: [CGRect], distance: CGFloat = 10) -> Attachment? {
        var best: Attachment?
        var bestDistance = CGFloat.infinity
        for index in moving.indices {
            for peer in peers.indices {
                for edge in Edge.allCases {
                    var candidate = Attachment(movingIndex: index, peerIndex: peer, edge: edge)
                    guard let correction = candidate.correction(moving: moving, peers: peers, distance: distance) else { continue }
                    let cost = hypot(correction.width, correction.height)
                    if cost < bestDistance { best = candidate; bestDistance = cost }
                }
            }
        }
        return best
    }

    static func snap(moving: [CGRect], against peers: [CGRect], screens: [CGRect], distance: CGFloat = 10) -> CGSize {
        if var target = attachment(moving: moving, against: peers, distance: distance),
           let correction = target.correction(moving: moving, peers: peers, distance: distance) { return correction }
        return screenSnap(moving: moving, screens: screens, distance: distance)
    }

    /// Snap the group's outside boundary, never an internal panel edge.
    static func screenSnap(moving: [CGRect], screens: [CGRect], distance: CGFloat = 10) -> CGSize {
        guard let first = moving.first else { return .zero }
        let bounds = moving.dropFirst().reduce(first) { $0.union($1) }
        var xs: [CGFloat] = [], ys: [CGFloat] = []
        for screen in screens where screen.intersects(bounds) {
            xs += [screen.minX - bounds.minX, screen.maxX - bounds.maxX]
            ys += [screen.minY - bounds.minY, screen.maxY - bounds.maxY]
        }
        func closest(_ values: [CGFloat]) -> CGFloat {
            values.filter { abs($0) <= distance }.min { abs($0) < abs($1) } ?? 0
        }
        return CGSize(width: closest(xs), height: closest(ys))
    }

}

/// A drag uses the pointer displacement from mouse-down, never a previously snapped
/// window position. This prevents snapping corrections from accumulating into drift.
nonisolated struct DockingDragSession {
    let frames: [CGRect]
    let moving: Set<Int>
    let pointerDown: CGPoint
    private(set) var hasMoved = false
    private var attachment: DockingGeometry.Attachment?

    init(anchor: Int, frames: [CGRect], pointer: CGPoint, moveConnectedGroup: Bool) {
        self.frames = frames; self.pointerDown = pointer
        if !frames.indices.contains(anchor) { moving = [] }
        else { moving = moveConnectedGroup ? DockingGeometry.connected(to: anchor, frames: frames) : [anchor] }
    }
    mutating func update(pointer: CGPoint, screens: [CGRect], snapping: Bool) -> [Int: CGRect] {
        let dx = pointer.x - pointerDown.x, dy = pointer.y - pointerDown.y
        guard hasMoved || hypot(dx, dy) >= 3 else { return [:] }
        hasMoved = true
        let proposed = moving.sorted().map { frames[$0].offsetBy(dx: dx, dy: dy) }
        let peers = frames.indices.filter { !moving.contains($0) }.map { frames[$0] }
        let correction: CGSize
        if !snapping {
            attachment = nil
            correction = .zero
        } else if var target = attachment,
                  let held = target.correction(moving: proposed, peers: peers, distance: 18) {
            attachment = target
            correction = held
        } else if var target = DockingGeometry.attachment(moving: proposed, against: peers),
                  let captured = target.correction(moving: proposed, peers: peers, distance: 10) {
            attachment = target
            correction = captured
        } else {
            attachment = nil
            correction = DockingGeometry.screenSnap(moving: proposed, screens: screens)
        }
        return Dictionary(uniqueKeysWithValues: moving.map { index in
            (index, frames[index].offsetBy(dx: dx + correction.width, dy: dy + correction.height))
        })
    }
}

extension DockingGeometry {
    /// Preserve panel attachments and the screen edge that anchors a compact group.
    static func resizedGroup(frames: [CGRect], sizes: [CGSize], anchor: Int, screens: [CGRect] = []) -> [CGRect] {
        guard frames.count == sizes.count, frames.indices.contains(anchor) else { return frames }
        var result = frames
        var remaining = Set(frames.indices)
        for root in [anchor] + frames.indices.filter({ $0 != anchor }) where remaining.contains(root) {
            let members = connected(to: root, frames: frames)
            remaining.subtract(members)
            guard members.contains(where: { frames[$0].size != sizes[$0] }) else { continue }
            let oldBounds = members.reduce(CGRect.null) { $0.union(frames[$1]) }
            let screen = screens.filter { $0.intersects(oldBounds) }.max {
                let a = $0.intersection(oldBounds), b = $1.intersection(oldBounds)
                return a.width * a.height < b.width * b.height
            }
            let bottomAnchored = screen.map { abs(oldBounds.minY - $0.minY) <= 1 } ?? false
            for index in members {
                result[index] = CGRect(x: frames[index].minX,
                                       y: bottomAnchored ? frames[index].minY : frames[index].maxY - sizes[index].height,
                                       width: sizes[index].width, height: sizes[index].height)
            }
            var seen: Set<Int> = [root], pending = [root]
            while !pending.isEmpty {
                let parent = pending.removeFirst(), old = frames[parent], updated = result[parent]
                for child in frames.indices where members.contains(child) && !seen.contains(child) && touches(old, frames[child]) {
                    let peer = frames[child]
                    var frame = result[child]
                    func alignedX() -> CGFloat {
                        if abs(peer.minX - old.minX) <= 1 { return updated.minX }
                        if abs(peer.maxX - old.maxX) <= 1 { return updated.maxX - frame.width }
                        return updated.minX + peer.minX - old.minX
                    }
                    func alignedY() -> CGFloat {
                        if bottomAnchored && abs(peer.minY - old.minY) <= 1 { return updated.minY }
                        if abs(peer.maxY - old.maxY) <= 1 { return updated.maxY - frame.height }
                        if abs(peer.minY - old.minY) <= 1 { return updated.minY }
                        return updated.maxY + peer.maxY - old.maxY - frame.height
                    }
                    if abs(peer.maxY - old.minY) <= 1 { frame.origin = CGPoint(x: alignedX(), y: updated.minY - frame.height) }
                    else if abs(peer.minY - old.maxY) <= 1 { frame.origin = CGPoint(x: alignedX(), y: updated.maxY) }
                    else if abs(peer.minX - old.maxX) <= 1 { frame.origin = CGPoint(x: updated.maxX, y: alignedY()) }
                    else { frame.origin = CGPoint(x: updated.minX - frame.width, y: alignedY()) }
                    result[child] = frame; seen.insert(child); pending.append(child)
                }
            }
            // Move only the resized connected component. Detached windows retain
            // their positions, including windows on another display.
            if let screen {
                let bounds = members.reduce(CGRect.null) { $0.union(result[$1]) }
                let bottom = bounds.height > screen.height ? screen.maxY - bounds.height
                    : bottomAnchored ? screen.minY
                    : min(max(bounds.minY, screen.minY), screen.maxY - bounds.height)
                let dy = bottom - bounds.minY
                for index in members { result[index] = result[index].offsetBy(dx: 0, dy: dy) }
            }
        }
        return result
    }
}
