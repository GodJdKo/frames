import SwiftUI
import FramesCore

/// Shows a stored image at roughly the resolution it is displayed, decoding off
/// the main thread. The image always keeps its proportions.
struct AssetImage: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.displayScale) private var displayScale

    let asset: AssetRef
    let size: CGSize
    var fill = false

    @State private var loaded: (name: String, image: CGImage)?
    /// Bumped when the full picture behind a preview arrives, to decode again.
    @State private var generation = 0
    /// The file hasn't arrived from another device yet.
    @State private var missing = false

    private var bucket: Int {
        // When filling, the image can overflow the box along one axis.
        let box = size.width / max(size.height, 1)
        let long: CGFloat
        if fill {
            let width = max(size.width, size.height * asset.aspectRatio)
            long = max(width, width / asset.aspectRatio)
        } else {
            long = asset.aspectRatio > box
                ? max(size.width, size.width / asset.aspectRatio)
                : max(size.height, size.height * asset.aspectRatio)
        }
        return ThumbnailCache.bucket(for: long * displayScale)
    }

    var body: some View {
        let image = store.thumbnails.cached(asset, bucket: bucket)
            ?? (loaded?.name == asset.fileName ? loaded?.image : nil)
        Color.clear
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: fill ? .fill : .fit)
                } else if missing {
                    WaitingForFile(asset: asset)
                } else {
                    Theme.placeholder
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .contentShape(Rectangle())
            .onReceive(NotificationCenter.default.publisher(for: OriginalCache.didArrive)) { note in
                guard note.object as? String == asset.fileName else { return }
                store.thumbnails.forget(asset.fileName)
                generation += 1
            }
            .task(id: "\(asset.fileName)@\(bucket)#\(generation).\(store.arrivals[asset.fileName] ?? 0)") {
                let (cache, asset, bucket) = (store.thumbnails, asset, bucket)
                let result = await Task.detached(priority: .userInitiated) {
                    cache.image(asset, bucket: bucket)
                }.value
                if let result { loaded = (asset.fileName, result) }
                missing = result == nil && !FileManager.default.fileExists(atPath: store.assets.url(for: asset).path)
            }
    }
}

/// In place of a file that hasn't arrived from another device yet: the picture from its source when that
/// is a picture online, otherwise the small thumbnail sent over Bluetooth, otherwise a box with a link to
/// where it came from (docs/sync.md, "Files").
struct WaitingForFile: View {
    @Environment(LibraryStore.self) private var store
    let asset: AssetRef

    private var source: URL? { store.library.info(for: asset).source }

    private var picture: URL? {
        guard let source, source.scheme == "https",
              ["jpg", "jpeg", "png", "gif", "webp", "avif"].contains(source.pathExtension.lowercased()) else { return nil }
        return source
    }

    var body: some View {
        // Read so that a thumbnail arriving shows at once.
        let _ = store.arrivals[asset.fileName]
        if let picture, !asset.isVideo {
            AsyncImage(url: picture) { phase in
                if let image = phase.image { image.resizable().aspectRatio(contentMode: .fill) } else if phase.error != nil { thumbnail } else { Theme.placeholder }
            }
        } else {
            thumbnail
        }
    }

    @ViewBuilder private var thumbnail: some View {
        if let url = store.syncThumbnail(for: asset.fileName), let image = NSImage(contentsOf: url) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .help("Arrives with the next sync on the same Wi-Fi")
        } else {
            box
        }
    }

    private var box: some View {
        ZStack {
            Theme.placeholder
            VStack(spacing: 6) {
                Image(systemName: asset.isVideo ? "play.rectangle" : "photo").font(.system(size: 18)).foregroundStyle(.secondary)
                if let source { Link("Open source", destination: source).font(.system(size: 11)) }
            }
        }
        .help("Arrives with the next sync on the same Wi-Fi")
    }
}
