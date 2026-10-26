import AppKit
import SwiftUI

final class PandoraPanelWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        handlePlaybackSpace(event) || super.performKeyEquivalent(with: event)
    }
    override func keyDown(with event: NSEvent) {
        if !handlePlaybackSpace(event) { super.keyDown(with: event) }
    }
    private func handlePlaybackSpace(_ event: NSEvent) -> Bool {
        // Keep Space local to the player panels; editors and sheets retain
        // normal typing, and Settings keeps its native keyboard navigation.
        if event.type == .keyDown, event.charactersIgnoringModifiers == " ",
           event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
           attachedSheet == nil, !(firstResponder is NSTextView), !(firstResponder is NSTextField) {
            let player = PandoraPanels.shared.player
            if player.connected, player.stationToken != nil {
                if !event.isARepeat { player.toggle() }
                return true
            }
        }
        return false
    }
    init(frame: CGRect, title: String, identifier: String, minimumSize: CGSize, resizable: Bool = false) {
        var style: NSWindow.StyleMask = [.borderless, .miniaturizable, .closable]
        if resizable { style.insert(.resizable) }
        super.init(contentRect: frame, styleMask: style, backing: .buffered, defer: false)
        self.title = title
        self.identifier = NSUserInterfaceItemIdentifier(identifier)
        minSize = minimumSize
        isReleasedWhenClosed = false
        isMovable = false
        isMovableByWindowBackground = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        animationBehavior = .none
    }
    func setPanelContent(_ content: NSView) {
        contentView = PanelGlassSurface(content: content)
    }
}

/// One native Regular material per panel. No app
/// tint, forced color scheme, or active-state override competes with the user's
/// system appearance, Liquid Glass preference, or accessibility settings.
final class PanelGlassSurface: NSView {
    static let radius: CGFloat = 14
    let content: NSView
    let glass: NSGlassEffectView
    init(content: NSView) {
        self.content = content
        glass = NSGlassEffectView()
        glass.style = .regular
        glass.cornerRadius = Self.radius
        glass.contentView = content
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Self.radius
        layer?.masksToBounds = true
        addSubview(glass)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layout() {
        super.layout()
        if glass.frame != bounds { glass.frame = bounds }
    }
}
