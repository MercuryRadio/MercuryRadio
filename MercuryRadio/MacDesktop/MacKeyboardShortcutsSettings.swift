import SwiftUI

struct MacKeyboardShortcutsSettings: View {
    var body: some View {
        Form {
            Section("Keyboard Shortcuts") {
                LabeledContent("Play / pause", value: "Space")
                LabeledContent("Skip song", value: "⌘→")
                LabeledContent("Like / dislike", value: "⇧⌘L / ⇧⌘D")
                LabeledContent("Tired of song", value: "⇧⌘T")
                LabeledContent("Volume up / down", value: "⌘↑ / ⌘↓")
                LabeledContent("Mute / unmute", value: "⇧⌘M")
                LabeledContent("Now Playing / Stations / History", value: "⌘1 / ⌘2 / ⌘3")
                LabeledContent("Read information / show artwork", value: "⌘I")
                LabeledContent("Toggle sidebar", value: "⌃⌘S")
                LabeledContent("Main window / Mini Player", value: "⇧⌘1")
            }
        }.formStyle(.grouped)
    }
}
