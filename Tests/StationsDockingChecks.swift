import Foundation
import CoreGraphics

@main
struct StationsDockingChecks {
    static func main() throws {
        var count = 0
        func check(_ value: Bool, _ label: String) throws {
            guard value else { throw NSError(domain: "StationsDocking", code: 1, userInfo: [NSLocalizedDescriptionKey: label]) }
            count += 1
        }
        let main = CGRect(x: 100, y: 300, width: 320, height: 420)
        let stations = CGRect(x: 420, y: 300, width: 300, height: 420)
        try check(DockingGeometry.touches(main, stations), "Right attachment")
        try check(DockingGeometry.touches(main, stations.offsetBy(dx: -620, dy: 0)), "Left attachment")
        try check(DockingGeometry.touches(main, CGRect(x: 100, y: 720, width: 300, height: 200)), "Top attachment")
        try check(DockingGeometry.touches(main, CGRect(x: 100, y: 100, width: 300, height: 200)), "Bottom attachment")
        try check(!DockingGeometry.touches(main, stations.offsetBy(dx: 20, dy: 0)), "Detached gap")
        try check(!DockingGeometry.touches(main, stations.offsetBy(dx: 0, dy: 420)), "Corner-only contact")
        try check(DockingGeometry.snap(moving: [stations.offsetBy(dx: 7, dy: -5)], against: [main], screens: []) == CGSize(width: -7, height: 5), "Snap right edge and align top")
        try check(DockingGeometry.snap(moving: [stations.offsetBy(dx: 15, dy: 0)], against: [main], screens: []) == .zero, "Outside snap threshold")
        var group = DockingDragSession(anchor: 0, frames: [main, stations], pointer: .zero, moveConnectedGroup: true)
        try check(group.update(pointer: CGPoint(x: 1, y: 1), screens: [], snapping: true).isEmpty, "Click does not move")
        let moved = group.update(pointer: CGPoint(x: 60, y: -30), screens: [], snapping: true)
        try check(moved[0] == main.offsetBy(dx: 60, dy: -30), "Player follows pointer")
        try check(moved[1] == stations.offsetBy(dx: 60, dy: -30), "Snapped Stations follows player")
        var detach = DockingDragSession(anchor: 1, frames: [main, stations], pointer: .zero, moveConnectedGroup: false)
        let separated = detach.update(pointer: CGPoint(x: 40, y: 30), screens: [], snapping: true)
        try check(separated[0] == nil && separated[1] == stations.offsetBy(dx: 40, dy: 30), "Stations drag detaches from player")
        var option = DockingDragSession(anchor: 0, frames: [main, stations], pointer: .zero, moveConnectedGroup: false)
        try check(option.update(pointer: CGPoint(x: 5, y: 0), screens: [], snapping: false)[0] == main.offsetBy(dx: 5, dy: 0), "Option bypasses snapping and group")
        let drift = group.update(pointer: CGPoint(x: 80, y: -20), screens: [], snapping: true)
        try check(drift[1] == stations.offsetBy(dx: 80, dy: -20), "Repeated updates do not accumulate drift")
        var separatePlayer = DockingDragSession(anchor: 0, frames: [main, stations.offsetBy(dx: 100, dy: 0)], pointer: .zero, moveConnectedGroup: true)
        try check(separatePlayer.update(pointer: CGPoint(x: 60, y: 0), screens: [], snapping: true)[1] == nil, "Unsnapped Stations stays put")
        let screen = CGRect(x: 0, y: 0, width: 1200, height: 900)
        try check(DockingGeometry.snap(moving: [main.offsetBy(dx: -95, dy: 0)], against: [], screens: [screen]).width == -5, "Snap to visible screen edge")
        let competingScreen = CGRect(x: 430, y: 0, width: 1200, height: 900)
        let nearPeer = stations.offsetBy(dx: 7, dy: -5)
        let prioritized = DockingGeometry.snap(moving: [nearPeer], against: [main], screens: [competingScreen])
        try check(prioritized == CGSize(width: -7, height: 5), "Peer attachment wins over closer screen target")
        let uneven = CGRect(x: 427, y: 304, width: 300, height: 412)
        try check(DockingGeometry.snap(moving: [uneven], against: [main], screens: []) == CGSize(width: -7, height: 4), "Unequal heights prefer top on an alignment tie")
        var held = DockingDragSession(anchor: 1, frames: [main, uneven], pointer: .zero, moveConnectedGroup: false)
        let captured = held.update(pointer: CGPoint(x: 3, y: 0), screens: [], snapping: true)
        try check(captured[1] == CGRect(x: 420, y: 308, width: 300, height: 412), "Capture one complete attachment")
        let stable = held.update(pointer: CGPoint(x: 6, y: -3), screens: [], snapping: true)
        try check(stable[1] == captured[1], "Hold edge and top alignment despite a closer bottom target")
        let released = held.update(pointer: CGPoint(x: 12, y: -3), screens: [], snapping: true)
        try check(released[1] == uneven.offsetBy(dx: 12, dy: -3), "Release after moving outside the hold threshold")
        let noImmediateRecapture = held.update(pointer: CGPoint(x: 10, y: -3), screens: [], snapping: true)
        try check(noImmediateRecapture[1] == uneven.offsetBy(dx: 10, dy: -3), "Release does not recapture outside the capture threshold")
        let recaptured = held.update(pointer: CGPoint(x: 2, y: -3), screens: [], snapping: true)
        try check(recaptured[1]?.minX == main.maxX, "Recapture at the exact edge")
        let bypass = held.update(pointer: CGPoint(x: 6, y: -3), screens: [], snapping: false)
        try check(bypass[1] == uneven.offsetBy(dx: 6, dy: -3), "Option immediately releases a held attachment")
        let afterBypass = held.update(pointer: CGPoint(x: 6, y: -3), screens: [], snapping: true)
        try check(afterBypass[1]?.minX == uneven.minX + 6, "Option clears attachment memory")
        let partialOffscreen = [main.offsetBy(dx: -415, dy: 0), stations.offsetBy(dx: -415, dy: 0)]
        try check(DockingGeometry.screenSnap(moving: partialOffscreen, screens: [screen]) == .zero, "Screen snapping ignores internal group edges")
        let corner = CGRect(x: main.maxX + 5, y: main.maxY + 5, width: 300, height: 412)
        try check(DockingGeometry.snap(moving: [corner], against: [main], screens: []) == .zero, "No phantom attachment beyond a corner")
        var sliding = DockingDragSession(anchor: 1, frames: [main, uneven], pointer: .zero, moveConnectedGroup: false)
        _ = sliding.update(pointer: CGPoint(x: 3, y: 0), screens: [], snapping: true)
        let slid = sliding.update(pointer: CGPoint(x: 3, y: -40), screens: [], snapping: true)
        try check(slid[1]?.minX == main.maxX && slid[1]?.minY == uneven.minY - 40, "Slide along an edge after releasing corner alignment")
        let neighbors = [stations,
            CGRect(x: main.minX - 300, y: main.minY, width: 300, height: main.height),
            CGRect(x: main.minX, y: main.maxY, width: 300, height: 420),
            CGRect(x: main.minX, y: main.minY - 420, width: 300, height: 420)]
        for peer in neighbors {
            let compact = DockingGeometry.resizedGroup(frames: [main, peer], sizes: [CGSize(width: main.width, height: 36), CGSize(width: peer.width, height: 36)], anchor: 0)
            try check(DockingGeometry.touches(compact[0], compact[1]), "Compacting preserves each possible edge attachment")
            let full = DockingGeometry.resizedGroup(frames: compact, sizes: [main.size, peer.size], anchor: 0)
            try check(full == [main, peer], "Restoring each attachment returns its original frames")
        }
        let bottomScreen = CGRect(x: 0, y: 70, width: 1600, height: 830)
        let bars = [CGRect(x: 100, y: 70, width: 320, height: 36),
                    CGRect(x: 420, y: 70, width: 300, height: 36),
                    CGRect(x: 720, y: 70, width: 600, height: 36)]
        let expandedSizes = [CGSize(width: 320, height: 420), CGSize(width: 300, height: 420), CGSize(width: 600, height: 520)]
        var bottomGroup = bars
        for index in bars.indices {
            var sizes = bottomGroup.map(\.size); sizes[index] = expandedSizes[index]
            bottomGroup = DockingGeometry.resizedGroup(frames: bottomGroup, sizes: sizes, anchor: 0, screens: [bottomScreen])
            try check(bottomGroup.allSatisfy { $0.minY == bottomScreen.minY && bottomScreen.contains($0) }, "Expanding each bottom-docked panel grows upward inside the visible screen")
            try check(DockingGeometry.connected(to: 0, frames: bottomGroup) == Set([0, 1, 2]), "Bottom-docked expansion preserves all three attachments")
        }
        let collapsedAgain = DockingGeometry.resizedGroup(frames: bottomGroup, sizes: bars.map(\.size), anchor: 0, screens: [bottomScreen])
        try check(collapsedAgain == bars, "Compacting a bottom-docked group keeps its bottom screen attachment")
        let topBars = bars.map { CGRect(x: $0.minX, y: bottomScreen.maxY - 36, width: $0.width, height: 36) }
        let topGroup = DockingGeometry.resizedGroup(frames: topBars, sizes: expandedSizes, anchor: 0, screens: [bottomScreen])
        try check(topGroup.allSatisfy { $0.maxY == bottomScreen.maxY }, "Top-docked groups still expand downward from the top screen edge")
        let nearBottom = [CGRect(x: 100, y: 76, width: 320, height: 36)]
        let keptVisible = DockingGeometry.resizedGroup(frames: nearBottom, sizes: [expandedSizes[0]], anchor: 0, screens: [bottomScreen])
        try check(keptVisible[0].minY == bottomScreen.minY, "Expansion near the bottom is corrected onto the visible screen")
        let secondScreen = CGRect(x: -1200, y: -900, width: 1200, height: 900)
        let detached = [main, CGRect(x: -1000, y: -900, width: 300, height: 36)]
        let detachedExpanded = DockingGeometry.resizedGroup(frames: detached, sizes: [main.size, expandedSizes[1]], anchor: 0, screens: [bottomScreen, secondScreen])
        try check(detachedExpanded[0] == main && detachedExpanded[1].minY == secondScreen.minY, "A detached panel expands on its own display without moving the player")
        for order in [[2, 1, 0], [1, 0, 2]] {
            var group = bars
            for index in order {
                var sizes = group.map(\.size); sizes[index] = expandedSizes[index]
                group = DockingGeometry.resizedGroup(frames: group, sizes: sizes, anchor: 0, screens: [bottomScreen])
                try check(group.allSatisfy { $0.minY == bottomScreen.minY } && DockingGeometry.connected(to: 0, frames: group).count == 3,
                          "Bottom alignment and attachments are independent of expansion order")
            }
        }
        let unequalTopAligned = [CGRect(x: 100, y: 170, width: 320, height: 420),
                                 CGRect(x: 420, y: 70, width: 600, height: 520)]
        let shrinkTall = DockingGeometry.resizedGroup(frames: unequalTopAligned,
            sizes: [unequalTopAligned[0].size, CGSize(width: 600, height: 36)], anchor: 0, screens: [bottomScreen])
        try check(shrinkTall.map(\.minY).min() == bottomScreen.minY && DockingGeometry.touches(shrinkTall[0], shrinkTall[1]),
                  "Shrinking the tallest bottom-docked panel retains the group's outer screen edge")
        print("Passed \(count) Stations docking checks")
    }
}
