import SwiftUI
import UIKit

/// Square photo thumbnail used in list rows, pickers and detail-screen hero
/// slots. Shows the decoded image when `data` is non-nil; if nil (or
/// unreadable), optionally tries `fallback`; if that's also nil, falls back
/// to `PSPlaceholder` so empty slots stay visually consistent with the rest
/// of the app. UIKit only for `UIImage`, the type the cache holds.
///
/// Decoding goes through `PSThumbnailCache`: off the main actor, downsampled
/// to `maxPixels`, and cached, so a History list of photographed shots never
/// decodes full-size JPEGs on the main thread. The cache keys hash every
/// byte, so they are made once per photo and kept in state, not on every
/// redraw. Cache hits paint in the first frame (`onAppear` runs before it);
/// misses show the placeholder while the decode runs.
struct PSPhotoThumb: View {
    let data: Data?
    var label: String? = nil
    var radius: CGFloat = 10
    var fallback: Data? = nil
    /// Pass `true` for the full-width square hero on detail screens.
    var hero: Bool = false

    @State private var decoded: UIImage? = nil
    @State private var keys: Keys? = nil

    private var maxPixels: CGFloat { hero ? PSThumbnailCache.heroPixels : PSThumbnailCache.thumbPixels }
    private var source: Source { Source(data: data, fallback: fallback, hero: hero) }

    var body: some View {
        // The slot is square; the image fits inside it (scaledToFit), so any
        // legacy non-square photo sits as a centered rectangle with
        // transparent space around it — and never overflows into the row's
        // text. PSPlaceholder fills the whole slot when neither data nor
        // fallback yields a decodable image.
        ZStack {
            if let decoded {
                Image(uiImage: decoded)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                PSPlaceholder(label: label, radius: radius)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .onAppear(perform: showCached)
        .task(id: source) { await load() }
    }

    /// What the thumbnail shows; a change starts a new load.
    private struct Source: Equatable {
        let data: Data?
        let fallback: Data?
        let hero: Bool
    }

    /// The cache keys of `source`'s bytes.
    private struct Keys {
        let source: Source
        let primary: NSString?
        let fallback: NSString?
    }

    /// The keys for the bytes shown now, hashed only when they changed.
    private func currentKeys() -> Keys {
        if let keys, keys.source == source { return keys }
        let size = maxPixels
        let made = Keys(
            source: source,
            primary: data.map { PSThumbnailCache.key(for: $0, maxPixels: size) },
            fallback: fallback.map { PSThumbnailCache.key(for: $0, maxPixels: size) }
        )
        keys = made
        return made
    }

    /// Paints a cache hit in the first frame.
    private func showCached() {
        let keys = currentKeys()
        let cache = PSThumbnailCache.shared
        if let hit = keys.primary.flatMap(cache.cached) ?? keys.fallback.flatMap(cache.cached) {
            decoded = hit
        }
    }

    /// Shows the photo, or else the fallback, unless the load was cancelled.
    private func load() async {
        let keys = currentKeys()
        if case .show(let image) = await Self.image(data: data, key: keys.primary, fallback: fallback,
                                                    fallbackKey: keys.fallback, maxPixels: maxPixels) {
            decoded = image
        }
    }

    /// What a load found.
    enum Loaded: Equatable {
        /// The image to show; nil shows the placeholder.
        case show(UIImage?)
        /// The task was cancelled during a decode: the source changed (or the
        /// view went away), so the result is stale and must not be shown.
        case cancelled
    }

    /// The photo, or else the fallback, from the cache or decoded. A decode
    /// runs on after its task is cancelled, so the result is checked: a
    /// slow decode of a photo just removed or replaced never paints over
    /// what the slot shows now.
    static func image(data: Data?, key: NSString?, fallback: Data?, fallbackKey: NSString?,
                      maxPixels: CGFloat) async -> Loaded {
        let cache = PSThumbnailCache.shared
        if let data, let key {
            let image = await cache.image(for: data, key: key, maxPixels: maxPixels)
            if Task.isCancelled { return .cancelled }
            if let image { return .show(image) }
        }
        if let fallback, let fallbackKey {
            let image = await cache.image(for: fallback, key: fallbackKey, maxPixels: maxPixels)
            if Task.isCancelled { return .cancelled }
            return .show(image)
        }
        return .show(nil)
    }
}
