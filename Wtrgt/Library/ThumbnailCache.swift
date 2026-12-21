import Foundation
import UIKit

/// Decodes library thumbnails once off the main actor and keeps the small
/// images in memory so SwiftData query re-emissions do not re-read files.
@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()

    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 400
    }

    func cachedImage(id: UUID, fileName: String) -> UIImage? {
        cache.object(forKey: Self.key(id: id, fileName: fileName) as NSString)
    }

    func image(id: UUID, fileName: String) async -> UIImage? {
        let key = Self.key(id: id, fileName: fileName)
        if let cached = cache.object(forKey: key as NSString) {
            return cached
        }
        let data: Data? = await Task.detached(priority: .utility) { () -> Data? in
            if let small = ScanFiles.existingFile(ScanFiles.smallThumbnailName, id: id),
               let data = try? Data(contentsOf: small), !data.isEmpty {
                return data
            }
            if let full = ScanFiles.existingFile(fileName, id: id),
               let data = ScanFiles.downsampledJPEG(from: full) {
                return data
            }
            return nil
        }.value
        guard let data, let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key as NSString)
        return image
    }

    func removeAll() {
        cache.removeAllObjects()
    }

    private static func key(id: UUID, fileName: String) -> String {
        "\(id.uuidString)-\(fileName)"
    }
}
