import AppKit
import SwiftUI

/// Stops decorative drawing when the hosting window is hidden or fully occluded.
struct MacAmbientVisibility: NSViewRepresentable {
    @Binding var isVisible: Bool

    func makeNSView(context: Context) -> VisibilityView {
        let view = VisibilityView()
        view.onVisibilityChange = updateVisibility
        view.startObserving()
        return view
    }

    func updateNSView(_ view: VisibilityView, context: Context) {
        view.onVisibilityChange = updateVisibility
        view.reportVisibility()
    }

    static func dismantleNSView(_ view: VisibilityView, coordinator: ()) {
        view.onVisibilityChange = nil
        NotificationCenter.default.removeObserver(view)
    }

    private func updateVisibility(_ visible: Bool) {
        if isVisible != visible { isVisible = visible }
    }

    final class VisibilityView: NSView {
        var onVisibilityChange: (@MainActor (Bool) -> Void)?

        func startObserving() {
            for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification,
                         NSWindow.didDeminiaturizeNotification, NSApplication.didHideNotification,
                         NSApplication.didUnhideNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(visibilityChanged), name: name, object: nil)
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            reportVisibility()
        }

        @objc private func visibilityChanged(_ notification: Notification) { reportVisibility() }

        func reportVisibility() {
            // Defer the binding update out of AppKit's layout/update callbacks.
            Task { @MainActor [weak self] in
                guard let self else { return }
                let visible = window.map {
                    $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible) && !NSApp.isHidden
                } ?? false
                onVisibilityChange?(visible)
            }
        }

        deinit { NotificationCenter.default.removeObserver(self) }
    }
}
