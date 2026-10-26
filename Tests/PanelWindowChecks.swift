import AppKit

/// Hidden test windows only: no player, credentials, network, or user input.
@main
struct PanelWindowChecks {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        var count = 0
        func check(_ condition: Bool, _ label: String) throws {
            guard condition else { throw NSError(domain: "PanelWindowChecks", code: 1, userInfo: [NSLocalizedDescriptionKey: label]) }
            count += 1
        }
        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1200, height: 900)
        let origin = CGPoint(x: screen.minX + 80, y: screen.minY + 100)
        let mainFrame = CGRect(origin: origin, size: CGSize(width: 320, height: 420))
        let stationFrame = CGRect(x: mainFrame.maxX + 7, y: mainFrame.minY - 5, width: 300, height: 420)
        let main = PandoraPanelWindow(frame: mainFrame, title: "Test Player", identifier: "test-player", minimumSize: CGSize(width: 300, height: 380))
        let stations = PandoraPanelWindow(frame: stationFrame, title: "Test Stations", identifier: "test-stations", minimumSize: CGSize(width: 280, height: 380), resizable: true)
        for window in [main, stations] {
            try check(!window.styleMask.contains(.titled), "No titled frame or system corner mask")
            try check(window.canBecomeKey && window.canBecomeMain, "Borderless panels retain keyboard focus")
            try check(window.styleMask.contains(.resizable) == (window === stations), "Only Stations can be resized manually")
            try check(!window.isMovable && !window.isMovableByWindowBackground, "Native dragging cannot compete with custom snapping")
            try check(!window.isOpaque && window.backgroundColor == .clear && !window.hasShadow, "Transparent rectangular window without seam shadows")
            let content = NSView()
            window.setPanelContent(content)
            let surface = window.contentView as? PanelGlassSurface
            window.contentView?.layoutSubtreeIfNeeded()
            try check(surface?.layer?.cornerRadius == 14 && surface?.layer?.masksToBounds == true, "Rounded surface clips all content to widget-like corners")
            try check(surface?.content === content && window.alphaValue == 1, "Only the backdrop changes, not whole-window opacity")
            try check(surface?.glass.frame == surface?.bounds, "Regular backdrop fills the panel after layout")
            try check(surface?.glass.style == .regular && surface?.glass.tintColor == nil, "Fixed Regular glass has no app tint override")
            try check(surface?.glass.contentView === content, "Content uses the documented native glass container")
            try check(window.appearance == nil, "Window inherits the system appearance")
            try check(window.animationBehavior == .none, "No native frame animation")
        }
        try check(main.frame == mainFrame && stations.frame == stationFrame, "Visual panel frame is exactly the docking rectangle")
        var drag = DockingDragSession(anchor: 1, frames: [main.frame, stations.frame], pointer: .zero, moveConnectedGroup: false)
        // Repeated noisy pointer events within the held edge must produce one
        // identical real NSWindow frame, with no native-drag counter-movement.
        for index in 0..<200 {
            let pointer = CGPoint(x: 3 + index % 5, y: index % 4)
            let update = drag.update(pointer: pointer, screens: [], snapping: true)
            guard let frame = update[1] else { throw NSError(domain: "PanelWindowChecks", code: 2) }
            if stations.frame != frame { stations.setFrame(frame, display: false, animate: false) }
            try check(stations.frame.minX == main.frame.maxX && stations.frame.maxY == main.frame.maxY, "Held NSWindow frame remains flush through pointer noise")
        }
        let repeated = drag.update(pointer: CGPoint(x: 5, y: 2), screens: [], snapping: true)[1]
        try check(repeated == stations.frame, "An unchanged snap needs no redundant frame update")
        print("Passed \(count) hidden panel-window checks")
    }
}
