import Foundation
import ImageIO

/// Decodes only a small thumbnail and returns the same four samples used on iPad.
nonisolated enum MacAmbientPaletteLoader {
    @concurrent static func samples(from url: URL) async throws -> [SIMD3<Double>] {
        try Task.checkCancellation()
        let data: Data
        if url.isFileURL {
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } else {
            let response: URLResponse
            (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
        }
        try Task.checkCancellation()
        guard data.count <= 10_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 32,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { throw URLError(.cannotDecodeContentData) }
        try Task.checkCancellation()
        return MercuryArtworkPalette.samples(from: image)
    }
}
