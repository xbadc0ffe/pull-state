// PSThumbnailCache.swift
//
// Decoding a multi-megabyte JPEG with `UIImage(data:)` on the main thread for
// every 32–78 pt thumbnail is the single biggest scroll-jank risk in the app.
// This cache decodes photos off the main actor with ImageIO's downsampling
// path (which never materialises the full-size bitmap) and keeps the result
// in an `NSCache` keyed by the photo bytes' hash plus the requested size.
// UIKit exception: the cache holds `UIImage`s (an `NSCache` value must be a
// class), which `PSPhotoThumb` shows with `Image(uiImage:)`.
import Foundation
import ImageIO
import UIKit

/// Off-main, size-bounded photo decoder with an in-memory cache.
/// `PSPhotoThumb` is the cache's only client; see that file for the display
/// side. `downsample` also prepares picked photos for cropping (`PSPhotoCrop`).
final class PSThumbnailCache: Sendable {
    static let shared = PSThumbnailCache()

    /// Longest edge, in pixels, for list/picker thumbnails (covers 78 pt @3x).
    static let thumbPixels: CGFloat = 320
    /// Longest edge for the square hero photo on detail screens (the
    /// content column's width, `PSContentColumn.maxWidth`, @3x).
    static let heroPixels: CGFloat = 1700

    /// Most decoded images kept, and their total size in bytes (a 320 px
    /// thumbnail is about 0.4 MB, a 1200 px hero about 5.8 MB), so a long
    /// scroll through photos can't grow memory without bound.
    static let countLimit = 400
    static let byteLimit = 64 * 1024 * 1024

    private let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = PSThumbnailCache.countLimit
        c.totalCostLimit = PSThumbnailCache.byteLimit
        return c
    }()

    private init() {}

    /// The cache key for `data` decoded at `maxPixels`: a hash of every byte
    /// plus the size. Hashing a large photo takes a moment, so a caller makes
    /// the key once per photo (`PSPhotoThumb` keeps it in its state), not on
    /// every redraw.
    nonisolated static func key(for data: Data, maxPixels: CGFloat) -> NSString {
        var hasher = Hasher()
        // The bytes themselves: on iOS 26, `Data`'s own hash reads only its
        // length and first 80 bytes, which every JPEG the crop writes shares.
        data.withUnsafeBytes { hasher.combine(bytes: $0) }
        return "\(hasher.finalize())-\(Int(maxPixels))" as NSString
    }

    /// Synchronous cache lookup for first paint; nil means "not decoded yet".
    func cached(_ key: NSString) -> UIImage? {
        cache.object(forKey: key)
    }

    /// The image for `data`, from the cache (no suspension) or decoded,
    /// downsampled, off the main actor and then cached under `key`, which
    /// must be `key(for: data, maxPixels: maxPixels)`.
    func image(for data: Data, key: NSString, maxPixels: CGFloat) async -> UIImage? {
        if let hit = cache.object(forKey: key) { return hit }
        let decoded = await Task.detached(priority: .userInitiated) {
            Self.downsample(data, maxPixels: maxPixels)
        }.value
        if let decoded { cache.setObject(decoded, forKey: key, cost: Self.byteCost(of: decoded)) }
        return decoded
    }

    /// The decoded bitmap's size in bytes, the cache's cost.
    nonisolated static func byteCost(of image: UIImage) -> Int {
        guard let cg = image.cgImage else { return 0 }
        return cg.bytesPerRow * cg.height
    }

    /// ImageIO downsample: honours EXIF orientation and never decodes the
    /// full-resolution bitmap into memory.
    nonisolated static func downsample(_ data: Data, maxPixels: CGFloat) -> UIImage? {
        let srcOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, srcOptions as CFDictionary) else {
            return nil
        }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cg)
    }
}
