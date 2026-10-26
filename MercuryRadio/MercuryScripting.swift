import AppKit

/// KVC bridge for the public scripting dictionary. It only calls normal player actions.
extension NSApplication {
    @objc dynamic var mercuryVolume: Int {
        get { Int((PandoraPanels.shared.player.volume * 100).rounded()) }
        set { PandoraPanels.shared.player.setVolume(Double(newValue) / 100) }
    }
    @objc dynamic var mercuryPosition: Double { PandoraPanels.shared.player.elapsed }
    @objc dynamic var mercuryDuration: Double { PandoraPanels.shared.player.duration }
    @objc dynamic var mercuryPlaybackState: NSNumber {
        get {
            let player = PandoraPanels.shared.player
            return NSNumber(value: player.currentTrack == nil ? 0x73746f70 : (player.isPlaying ? 0x706c6179 : 0x70617573))
        }
        set {
            if newValue.uint32Value == 0x706c6179 { PandoraPanels.shared.player.play() }
            else { PandoraPanels.shared.player.pause() }
        }
    }
    @objc dynamic var mercuryStations: [MercuryScriptStation] {
        PandoraPanels.shared.player.stations.map { MercuryScriptStation($0) }
    }
    @objc dynamic var mercuryCurrentStation: MercuryScriptStation? {
        get {
            let p = PandoraPanels.shared.player
            return p.stations.first(where: { $0.id == p.stationToken }).map(MercuryScriptStation.init)
        }
        set {
            guard let newValue else { return }
            let player = PandoraPanels.shared.player
            if player.stationToken == newValue.identifier { player.play() }
            else { player.selectStation(token: newValue.identifier) }
        }
    }
    @objc dynamic var mercuryCurrentSong: MercuryScriptSong? {
        let p = PandoraPanels.shared.player
        return p.currentTrack.map { MercuryScriptSong($0, liked: p.liked) }
    }
}

@objc(MercuryScriptStation) nonisolated final class MercuryScriptStation: NSObject {
    @objc let name: String
    @objc let identifier: String
    init(_ station: PandoraStation) { name = station.stationName; identifier = station.stationToken }
    override var objectSpecifier: NSScriptObjectSpecifier? {
        guard let description = NSScriptClassDescription(for: NSApplication.self) else { return nil }
        return NSUniqueIDSpecifier(containerClassDescription: description,
            containerSpecifier: nil, key: "mercuryStations", uniqueID: identifier)
    }
}
@objc(MercuryScriptSong) nonisolated final class MercuryScriptSong: NSObject {
    @objc let title: String
    @objc let artist: String
    @objc let album: String
    @objc let artworkURL: String
    @objc let rating: Int
    @objc let songURL: String
    @objc let artistURL: String
    @objc let albumURL: String
    init(_ song: PandoraTrack, liked: Bool) {
        title = song.title; artist = song.artist; album = song.album
        artworkURL = song.artworkURL?.absoluteString ?? ""; rating = liked ? 1 : song.rating
        songURL = song.songURL?.absoluteString ?? ""
        artistURL = song.artistURL?.absoluteString ?? ""; albumURL = song.albumURL?.absoluteString ?? ""
    }
    override var objectSpecifier: NSScriptObjectSpecifier? {
        guard let description = NSScriptClassDescription(for: NSApplication.self) else { return nil }
        return NSPropertySpecifier(containerClassDescription: description,
            containerSpecifier: nil, key: "mercuryCurrentSong")
    }
}
@objc(MercuryPlaybackCommand) nonisolated final class MercuryPlaybackCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        let command = commandDescription.commandName
        let supported = ["playpause", "play", "pause", "next song", "thumbs up", "thumbs down", "tired of song",
                         "increase volume", "decrease volume", "maximize volume", "mute", "unmute"]
        guard supported.contains(command) else {
            scriptErrorNumber = -1708; scriptErrorString = "Unsupported Mercury Radio command."
            return nil
        }
        // Cocoa dispatches application scripting commands on its main thread.
        MainActor.assumeIsolated {
            let player = PandoraPanels.shared.player
            switch command {
            case "playpause": player.toggle()
            case "play": player.play()
            case "pause": player.pause()
            case "next song": player.next()
            case "thumbs up": player.rateCurrentTrack(positive: true)
            case "thumbs down": player.rateCurrentTrack(positive: false)
            case "tired of song": player.tiredOfSong()
            case "increase volume": player.changeVolume(by: 0.05)
            case "decrease volume": player.changeVolume(by: -0.05)
            case "maximize volume": player.setVolume(1)
            case "mute": player.mute()
            case "unmute": player.unmute()
            default: break
            }
        }
        return nil
    }
}
