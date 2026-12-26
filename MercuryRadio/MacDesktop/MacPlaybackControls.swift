import SwiftUI

struct MacPlaybackControls: View {
    @EnvironmentObject private var player: PlayerModel
    var isCompact = false

    var body: some View {
        HStack(spacing: isCompact ? 4 : 16) {
            Button(action: dislike) {
                Label(player.disliked ? "Remove Thumbs Down" : "Dislike Song",
                      systemImage: player.disliked ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                    .font(isCompact ? .body.weight(.medium) : .title3.weight(.medium))
                    .imageScale(.large)
                    .frame(width: isCompact ? 32 : 40, height: isCompact ? 32 : 40)
            }
            .disabled(!player.canRate)
            Button(action: player.toggle) {
                Label(player.isPlaying || player.isLoading ? "Pause" : "Play",
                      systemImage: player.isPlaying || player.isLoading ? "pause.fill" : "play.fill")
                    .font(isCompact ? .title2.weight(.semibold) : .title.weight(.semibold))
                    .imageScale(.large)
                    .frame(width: isCompact ? 44 : 52, height: isCompact ? 44 : 52)
            }
            .disabled(player.stationToken == nil)
            .help("Play / pause (Space)")
            Button(action: player.next) {
                Label("Skip Song", systemImage: "forward.end.fill")
                    .font(isCompact ? .body.weight(.medium) : .title3.weight(.medium))
                    .imageScale(.large)
                    .frame(width: isCompact ? 32 : 40, height: isCompact ? 32 : 40)
            }
            .disabled(player.stationToken == nil || player.isLoading)
            .help("Skip song (⌘→)")
            Button(action: like) {
                Label(player.liked ? "Remove Thumbs Up" : "Like Song",
                      systemImage: player.liked ? "hand.thumbsup.fill" : "hand.thumbsup")
                    .font(isCompact ? .body.weight(.medium) : .title3.weight(.medium))
                    .imageScale(.large)
                    .frame(width: isCompact ? 32 : 40, height: isCompact ? 32 : 40)
            }
            .disabled(!player.canRate)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .controlSize(.large)
    }

    private func like() { player.rateCurrentTrack(positive: true) }
    private func dislike() { player.rateCurrentTrack(positive: false) }
}
