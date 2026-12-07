import SwiftUI
import AVFoundation
import FramesCore

/// Shows a stored image, or a video that plays in place.
struct MediaView: View {
    @Environment(LibraryStore.self) private var store
    let asset: AssetRef
    let size: CGSize
    var fill = false
    /// Videos start by themselves, without controls: used in presentations.
    var autoplay: Autoplay?

    struct Autoplay: Equatable { var playing: Bool; var muted: Bool }

    var body: some View {
        if asset.isVideo, let autoplay {
            AutoVideo(url: store.assets.url(for: asset), asset: asset, size: size, fill: fill, state: autoplay)
                .id(asset.fileName)
        } else if asset.isVideo {
            VideoTile(url: store.assets.url(for: asset), asset: asset, size: size, fill: fill)
                .id(asset.fileName)
        } else {
            AssetImage(asset: asset, size: size, fill: fill)
        }
    }
}

/// A poster frame with a play button. Playback loops and stops when the view goes away.
private struct VideoTile: View {
    let url: URL
    let asset: AssetRef
    let size: CGSize
    let fill: Bool

    @State private var playback: Playback?
    @State private var playing = false
    @State private var muted = false
    @State private var hovering = false

    var body: some View {
        AssetImage(asset: asset, size: size, fill: fill)
            .overlay {
                if let playback {
                    PlayerSurface(player: playback.player, fill: fill).allowsHitTesting(false)
                }
            }
            .overlay {
                if (!playing || hovering) && min(size.width, size.height) >= 56 {
                    round(playing ? "pause.fill" : "play.fill", diameter: 40, help: playing ? "Pause" : "Play", action: toggle)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if size.width >= 110 && size.height >= 90 {
                    Text(Duration.seconds(asset.duration ?? 0).formatted(.time(pattern: .minuteSecond)))
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.55), in: Capsule())
                        .padding(6)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if playing && hovering && size.width >= 110 {
                    round(muted ? "speaker.slash.fill" : "speaker.wave.2.fill", diameter: 24,
                          help: muted ? "Unmute" : "Mute") {
                        muted.toggle()
                        playback?.player.isMuted = muted
                    }
                    .padding(6)
                }
            }
            .onHover { hovering = $0 }
            .onDisappear {
                playback?.player.pause()
                playback = nil
                playing = false
            }
    }

    private func toggle() {
        if playback == nil { playback = Playback(url: url) }
        playing.toggle()
        playback?.player.isMuted = muted
        if playing { playback?.player.play() } else { playback?.player.pause() }
    }

    private func round(_ symbol: String, diameter: CGFloat, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: diameter * 0.38))
                .foregroundStyle(.white)
                .frame(width: diameter, height: diameter)
                .background(.black.opacity(0.55), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(LocalizedStringKey(help))
        .accessibilityLabel(help)
    }
}

private struct AutoVideo: View {
    let url: URL
    let asset: AssetRef
    let size: CGSize
    let fill: Bool
    let state: MediaView.Autoplay
    @State private var playback: Playback?

    var body: some View {
        AssetImage(asset: asset, size: size, fill: fill)
            .overlay { if let playback { PlayerSurface(player: playback.player, fill: fill) } }
            .onAppear { playback = Playback(url: url); apply() }
            .onChange(of: state) { apply() }
            .onDisappear { playback?.player.pause(); playback = nil }
    }

    private func apply() {
        playback?.player.isMuted = state.muted
        if state.playing { playback?.player.play() } else { playback?.player.pause() }
    }
}

private final class Playback {
    let player = AVQueuePlayer()
    private let looper: AVPlayerLooper

    init(url: URL) { looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url)) }
}

private struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer
    let fill: Bool

    func makeNSView(context: Context) -> Surface { Surface() }

    func updateNSView(_ view: Surface, context: Context) {
        view.playerLayer.player = player
        view.playerLayer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
    }

    final class Surface: NSView {
        let playerLayer = AVPlayerLayer()

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            playerLayer.masksToBounds = true
            layer = playerLayer
        }

        required init?(coder: NSCoder) { fatalError() }

        /// Clicks and drags go to the frame or canvas item underneath.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
