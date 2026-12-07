import AVFoundation
import CoreGraphics

/// Renders the animatic to an MP4: each frame for its duration, video frames
/// playing, annotations on top, and the soundtrack underneath.
public enum VideoExporter {
    static let rate: Int32 = 24

    public static func size(for aspect: FrameAspect, longSide: CGFloat = 1920) -> CGSize {
        func even(_ v: CGFloat) -> CGFloat { (v / 2).rounded() * 2 }
        return aspect.ratio >= 1 ? CGSize(width: even(longSide), height: even(longSide / aspect.ratio))
                                 : CGSize(width: even(longSide * aspect.ratio), height: even(longSide))
    }

    public static func export(_ board: Storyboard, to destination: URL, assets: AssetStore,
                              thumbnails: ThumbnailCache, longSide: CGFloat = 1920) async throws {
        guard !board.frames.isEmpty else { throw ExportError.nothingToExport }
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("frames-video-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let picture = work.appendingPathComponent("picture.mp4")
        try await writePicture(board, to: picture, assets: assets, thumbnails: thumbnails,
                               size: size(for: board.aspect, longSide: longSide))
        var finished = picture
        if let track = board.soundtrack {
            finished = work.appendingPathComponent("mixed.mp4")
            try await mix(picture, with: assets.directory.appendingPathComponent(track.fileName), to: finished)
        }
        if FileManager.default.fileExists(atPath: destination.path) {
            _ = try FileManager.default.replaceItemAt(destination, withItemAt: finished)
        } else {
            try FileManager.default.moveItem(at: finished, to: destination)
        }
    }

    private static func writePicture(_ board: Storyboard, to url: URL, assets: AssetStore,
                                     thumbnails: ThumbnailCache, size: CGSize) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height)])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height)])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? ExportError.failed }
        writer.startSession(atSourceTime: .zero)

        let timeline = Timeline(board)
        func tick(_ seconds: Double) -> Int { Int((seconds * Double(rate)).rounded()) }
        for (index, frame) in board.frames.enumerated() {
            let range = tick(timeline.start(of: index))..<tick(timeline.start(of: index + 1))
            var clip: AVAssetImageGenerator?
            if frame.asset.isVideo {
                let generator = AVAssetImageGenerator(asset: AVURLAsset(url: assets.url(for: frame.asset)))
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 1920, height: 1920)
                generator.requestedTimeToleranceBefore = CMTime(value: 1, timescale: rate)
                generator.requestedTimeToleranceAfter = CMTime(value: 1, timescale: rate)
                clip = generator
            }
            var still: CVPixelBuffer?
            for n in range {
                try Task.checkCancellation()
                if let clip {
                    let length = max((frame.asset.duration ?? 0) - 0.05, 0.05)
                    let at = (Double(n - range.lowerBound) / Double(rate)).truncatingRemainder(dividingBy: length)
                    let image = try? await clip.image(at: CMTime(seconds: at, preferredTimescale: 600)).image
                    still = try render(image, frame, size: size, pool: adaptor.pixelBufferPool)
                } else if still == nil {
                    still = try render(thumbnails.image(frame.asset, bucket: 2560), frame, size: size, pool: adaptor.pixelBufferPool)
                }
                while !input.isReadyForMoreMediaData {
                    if writer.status == .failed { throw writer.error ?? ExportError.failed }
                    try await Task.sleep(for: .milliseconds(4))
                }
                guard adaptor.append(still!, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: rate))
                else { throw writer.error ?? ExportError.failed }
            }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(tick(timeline.total)), timescale: rate))
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? ExportError.failed }
    }

    private static func render(_ image: CGImage?, _ frame: StoryboardFrame, size: CGSize,
                               pool: CVPixelBufferPool?) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        guard let pool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let buffer
        else { throw ExportError.failed }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { throw ExportError.failed }
        let area = CGRect(origin: .zero, size: size)
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(area)
        if let image {
            let a = CGFloat(image.width) / CGFloat(image.height), ratio = size.width / size.height
            let wide = frame.showsWholeImage ? a > ratio : a < ratio
            let drawn = wide ? CGSize(width: size.width, height: size.width / a) : CGSize(width: size.height * a, height: size.height)
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2,
                                           width: drawn.width, height: drawn.height))
        }
        if let strokes = frame.strokes { BoardExporter.annotate(strokes, over: area, in: context) }
        return buffer
    }

    private static func mix(_ picture: URL, with sound: URL, to output: URL) async throws {
        let video = AVURLAsset(url: picture), audio = AVURLAsset(url: sound)
        let composition = AVMutableComposition()
        let length = try await video.load(.duration)
        guard let source = try await video.loadTracks(withMediaType: .video).first,
              let pictureTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw ExportError.failed }
        try pictureTrack.insertTimeRange(CMTimeRange(start: .zero, duration: length), of: source, at: .zero)
        if let track = try await audio.loadTracks(withMediaType: .audio).first,
           let soundTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let available = try await audio.load(.duration)
            try soundTrack.insertTimeRange(CMTimeRange(start: .zero, duration: min(length, available)), of: track, at: .zero)
        }
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality)
        else { throw ExportError.failed }
        session.outputURL = output
        session.outputFileType = .mp4
        await session.export()
        guard session.status == .completed else { throw session.error ?? ExportError.failed }
    }
}
