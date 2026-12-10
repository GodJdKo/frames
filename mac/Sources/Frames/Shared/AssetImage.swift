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
            .task(id: "\(asset.fileName)@\(bucket)#\(generation)") {
                let (cache, asset, bucket) = (store.thumbnails, asset, bucket)
                let result = await Task.detached(priority: .userInitiated) {
                    cache.image(asset, bucket: bucket)
                }.value
                if let result { loaded = (asset.fileName, result) }
            }
    }
}
