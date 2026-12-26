import SwiftUI

struct MacArtworkPreview: View {
    @Environment(\.dismiss) private var dismiss
    let url: URL?
    let title: String

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text(title).font(.headline).lineLimit(2)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            AsyncImage(url: url) { phase in
                if let image = phase.image { image.resizable().scaledToFit() }
                else if phase.error != nil {
                    ContentUnavailableView("Artwork couldn’t be loaded", systemImage: "photo")
                } else { ProgressView() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityLabel("Full-size album artwork")
        }
        .padding(20)
        .frame(minWidth: 320, idealWidth: 520, maxWidth: 700, minHeight: 360, idealHeight: 560, maxHeight: 740)
    }
}
