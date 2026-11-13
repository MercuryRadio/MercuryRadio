import AppKit
import SwiftUI

/// Install only inside this application's windows, including SwiftUI-created
/// Settings and sheets. AppKit continues to own scrolling and visibility policy.
@MainActor
final class MercuryScrollbarStyling {
    private var observer: NSObjectProtocol?
    func start() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: NSWindow.didUpdateNotification, object: nil, queue: .main) { notification in
            guard let window = notification.object as? NSWindow else { return }
            MainActor.assumeIsolated {
                if let content = window.contentView { Self.install(in: content) }
            }
        }
        for window in NSApp.windows {
            if let content = window.contentView { Self.install(in: content) }
        }
    }
    static func install(in view: NSView) {
        if let scrollView = view as? NSScrollView, scrollView.hasVerticalScroller,
           let original = scrollView.verticalScroller, !(original is MercuryVerticalScroller) {
            let scroller = MercuryVerticalScroller(frame: original.frame)
            scroller.controlSize = original.controlSize
            scroller.doubleValue = original.doubleValue
            scroller.knobProportion = original.knobProportion
            scroller.isEnabled = original.isEnabled
            // Let NSScrollView establish the new control's target/action.
            // The old scroller may belong to a private AppKit/SwiftUI subclass;
            // its callbacks aren't a contract we can transplant to our control.
            scrollView.verticalScroller = scroller
        }
        for child in view.subviews { install(in: child) }
    }
}

/// Override only the native knob drawing so AppKit retains overlay fading,
/// hit testing, dragging, track clicks, keyboard and accessibility behavior.
@MainActor
final class MercuryVerticalScroller: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { true }
    private var thumbImage: NSImage?
    private var imageSize = NSSize.zero
    private var imageContrast = false
    private var imageScale: CGFloat = 0
    override func drawKnob() {
        let knob = rect(for: .knob)
        let drawingRect = knob.insetBy(dx: scrollerStyle == .overlay ? 1 : 2, dy: 1)
        guard drawingRect.width > 0, drawingRect.height > 0 else { return }
        let contrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let scale = window?.backingScaleFactor ?? 2
        if thumbImage == nil || imageSize != drawingRect.size || imageContrast != contrast || imageScale != scale {
            let renderer = ImageRenderer(content: MercuryScrollThumb(increasedContrast: contrast)
                .frame(width: drawingRect.width, height: drawingRect.height))
            renderer.scale = scale
            if let image = renderer.cgImage {
                thumbImage = NSImage(cgImage: image, size: drawingRect.size)
                imageSize = drawingRect.size
                imageContrast = contrast
                imageScale = scale
            }
        }
        guard let thumbImage else { super.drawKnob(); return }
        thumbImage.draw(in: drawingRect, from: .zero, operation: .sourceOver,
                        fraction: isEnabled ? 1 : 0.42, respectFlipped: true, hints: nil)
    }
}
