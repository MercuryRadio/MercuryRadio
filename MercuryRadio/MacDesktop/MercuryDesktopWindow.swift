import AppKit

/// Fixed-size Mac windows with native titlebar and minimize/close controls.
final class MercuryDesktopWindow: NSWindow {
    private let player: PlayerModel

    init(frame: CGRect, player: PlayerModel, mini: Bool = false) {
        self.player = player
        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        super.init(contentRect: frame, styleMask: style, backing: .buffered, defer: false)
        title = mini && !player.station.isEmpty ? player.station : "Mercury Radio"
        identifier = NSUserInterfaceItemIdentifier(mini ? "mercury-mini-player" : "mercury-desktop")
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        minSize = mini ? CGSize(width: 400, height: 200) : PandoraPanels.minimumSize
        maxSize = minSize
        collectionBehavior.insert(.fullScreenNone)
        standardWindowButton(.zoomButton)?.isEnabled = false
        if mini { standardWindowButton(.zoomButton)?.isHidden = true }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        handlePlaybackSpace(event) || super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if !handlePlaybackSpace(event) { super.keyDown(with: event) }
    }

    private func handlePlaybackSpace(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, event.charactersIgnoringModifiers == " ",
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
              attachedSheet == nil, !(firstResponder is NSTextView), !(firstResponder is NSTextField),
              !(firstResponder is NSControl), player.connected, player.stationToken != nil else { return false }
        if !event.isARepeat { player.toggle() }
        return true
    }
}
