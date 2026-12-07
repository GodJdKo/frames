import SwiftUI
import AVFoundation
import FramesCore

/// Full-screen playback of a storyboard: step through it, or run it as an animatic.
@MainActor @Observable
final class Presenter {
    private static var window: NSWindow?
    private static var current: Presenter?

    let board: Storyboard
    let timeline: Timeline
    private(set) var time: Double
    private(set) var playing = false
    @ObservationIgnored private var clock: Task<Void, Never>?
    @ObservationIgnored private var audio: AVAudioPlayer?

    var index: Int { timeline.index(at: time) }

    private init(board: Storyboard, start: Int, soundtrack: URL?) {
        self.board = board
        timeline = Timeline(board)
        time = timeline.start(of: start)
        audio = soundtrack.flatMap { try? AVAudioPlayer(contentsOf: $0) }
    }

    static func show(_ board: Storyboard, from start: Int = 0, store: LibraryStore) {
        guard !board.frames.isEmpty, window == nil,
              let screen = NSApp.keyWindow?.screen ?? NSScreen.main else { return }
        endTextEditing()
        let presenter = Presenter(board: board, start: start,
                                  soundtrack: board.soundtrack.map { store.assets.directory.appendingPathComponent($0.fileName) })
        let panel = KeyableWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
        panel.backgroundColor = .black
        panel.contentView = NSHostingView(rootView: PresentationView(presenter: presenter).environment(store))
        panel.setFrame(screen.frame, display: true)
        panel.makeKeyAndOrderFront(nil)
        window = panel
        current = presenter
    }

    static func close() {
        current?.pause()
        current = nil
        window?.contentView = nil
        window?.close()
        window = nil
    }

    func toggle() { playing ? pause() : play() }

    func step(_ delta: Int) {
        let target = min(max(index + delta, 0), board.frames.count - 1)
        time = timeline.start(of: target)
        if playing { startAudio() }
    }

    func play() {
        if time >= timeline.total - 0.05 { time = 0 }
        playing = true
        startAudio()
        clock = Task { [weak self] in
            var last = Date()
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(33))
                guard let self, !Task.isCancelled else { return }
                let now = Date()
                time = min(time + now.timeIntervalSince(last), timeline.total)
                last = now
                if time >= timeline.total { pause() }
            }
        }
    }

    func pause() {
        playing = false
        clock?.cancel()
        audio?.pause()
    }

    private func startAudio() {
        guard let audio, time < audio.duration else { self.audio?.pause(); return }
        audio.currentTime = time
        audio.play()
    }
}

private final class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

private struct PresentationView: View {
    let presenter: Presenter
    @State private var showsControls = true

    var body: some View {
        let index = presenter.index
        let frame = presenter.board.frames[index]
        GeometryReader { geo in
            let ratio = presenter.board.aspect.ratio
            let width = min(geo.size.width - 80, (geo.size.height - 190) * ratio)
            let size = CGSize(width: max(width, 100), height: max(width / ratio, 100))
            VStack(spacing: 18) {
                MediaView(asset: frame.asset, size: size, fill: !frame.showsWholeImage,
                          autoplay: .init(playing: presenter.playing, muted: presenter.board.soundtrack != nil))
                    .overlay { StrokeLayer(strokes: frame.strokes ?? [], scale: size) }
                    .clipped()
                    .id(frame.id)
                VStack(spacing: 6) {
                    if let scene = presenter.board.scenes.first(where: { $0.frames.contains(index) })?.title {
                        Text(scene).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.4))
                    }
                    if let shot = frame.shot, !shot.isEmpty {
                        Text(shot.summary).font(.system(size: 12, design: .monospaced)).foregroundStyle(.white.opacity(0.55))
                    }
                    Text(frame.note).font(.system(size: 17)).foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center).lineLimit(3)
                }
                .frame(width: size.width, height: 84, alignment: .top)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .overlay(alignment: .bottom) { controls }
        .background(Color.black)
        .background(WorkspaceEvents(onKey: handle))
        .onContinuousHover { _ in showsControls = true }
        .task(id: presenter.playing) {
            guard presenter.playing else { showsControls = true; return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { withAnimation { showsControls = false } }
        }
        .environment(\.colorScheme, .dark)
    }

    private var controls: some View {
        VStack(spacing: 0) {
            ProgressView(value: min(presenter.time / max(presenter.timeline.total, 0.1), 1))
                .progressViewStyle(.linear).frame(width: 360)
            FloatingBar {
                BarButton(symbol: "backward.end", help: "Previous frame") { presenter.step(-1) }
                BarButton(symbol: presenter.playing ? "pause.fill" : "play.fill", help: "Play animatic (Space)") { presenter.toggle() }
                BarButton(symbol: "forward.end", help: "Next frame") { presenter.step(1) }
                Text("\(presenter.index + 1) / \(presenter.board.frames.count)").monospacedDigit()
                if let track = presenter.board.soundtrack { Label(track.title, systemImage: "music.note").lineLimit(1).frame(maxWidth: 180) }
                BarButton(symbol: "xmark", help: "Close (Esc)") { Presenter.close() }
            }
        }
        .opacity(showsControls ? 1 : 0)
    }

    private func handle(_ key: WorkspaceKey) -> Bool {
        switch key {
        case .escape: Presenter.close()
        case .space: presenter.toggle()
        case .arrow(let dx, let dy): presenter.step(dx > 0 || dy > 0 ? 1 : -1)
        default: return false
        }
        return true
    }
}
