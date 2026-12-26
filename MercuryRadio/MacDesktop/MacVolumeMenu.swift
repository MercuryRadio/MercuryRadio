import SwiftUI

struct MacVolumeMenu: View {
    @State private var showsVolume = false

    var body: some View {
        Button("Volume", systemImage: "speaker.wave.2.fill") { showsVolume.toggle() }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .popover(isPresented: $showsVolume) { MacVolumeControl().frame(width: 160).padding(16) }
    }
}
