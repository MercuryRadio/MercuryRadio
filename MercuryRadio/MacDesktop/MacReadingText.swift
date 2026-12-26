import SwiftUI

/// Selectable, comfortably spaced text with the service's attribution preserved.
struct MacReadingText: View {
    let text: String?
    let credit: String?
    let unavailableMessage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(text)
                    .font(.title3)
                    .lineSpacing(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                if let credit, !credit.isEmpty {
                    Text(credit).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                }
            } else {
                Text(unavailableMessage).font(.body).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
