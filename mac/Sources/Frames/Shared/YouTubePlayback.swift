import SwiftUI
import WebKit

/// Plays a YouTube video inside a tile through YouTube's own embedded player,
/// with the tile's controls in place of YouTube's. Nothing is downloaded.
@MainActor final class YouTubePlayback: NSObject, TilePlayer, WKScriptMessageHandler {
    var loops = true
    var muted = false { didSet { command(muted ? "player.mute()" : "player.unMute()") } }
    var onProgress: ((Double) -> Void)?
    var onFinish: (() -> Void)?
    var onUnavailable: (() -> Void)?

    private let webView: WKWebView
    private var ready = false
    private var duration = 0.0
    /// What to do once the player has loaded.
    private var wanted: (playing: Bool, speed: Float) = (false, 1)

    init(id: String, start: Int) {
        let configuration = WKWebViewConfiguration()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.applicationNameForUserAgent = "Version/18.0 Safari/605.1.15"
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.setValue(false, forKey: "drawsBackground")
        super.init()
        configuration.userContentController.add(WeakHandler(self), name: "youtube")
        webView.loadHTMLString(Self.page(id: id, start: start), baseURL: URL(string: "https://www.youtube.com"))
    }

    func play(speed: Float) {
        wanted = (true, speed)
        command("player.setPlaybackRate(\(speed)); player.playVideo()")
    }

    func pause() {
        wanted.playing = false
        command("player.pauseVideo()")
    }

    func setSpeed(_ speed: Float, playing: Bool) {
        wanted.speed = speed
        command("player.setPlaybackRate(\(speed))")
    }

    func seek(to fraction: Double) {
        guard duration > 0 else { return }
        command("player.seekTo(\(fraction * duration), true)")
        onProgress?(fraction)
    }

    func surface(fill: Bool) -> AnyView { AnyView(Surface(webView: webView).allowsHitTesting(false)) }

    private func command(_ script: String) {
        guard ready else { return }
        webView.evaluateJavaScript(script, completionHandler: nil)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        if body["ready"] != nil {
            ready = true
            command(muted ? "player.mute()" : "player.unMute()")
            if wanted.playing { play(speed: wanted.speed) }
        }
        if let time = body["time"] as? Double, let length = body["duration"] as? Double, length > 0 {
            duration = length
            onProgress?(min(max(time / length, 0), 1))
        }
        // The video can't be played here, for example when its owner doesn't allow embedding.
        if body["error"] != nil {
            wanted.playing = false
            onUnavailable?()
        }
        // 0 is YouTube's "ended".
        if let state = body["state"] as? Int, state == 0 {
            if loops {
                command("player.seekTo(0, true); player.playVideo()")
            } else {
                wanted.playing = false
                onFinish?()
                onProgress?(0)
            }
        }
    }

    private static func page(id: String, start: Int) -> String {
        """
        <!doctype html>
        <html><head><meta name="viewport" content="width=device-width, initial-scale=1">
        <style>html, body { margin: 0; height: 100%; background: transparent; overflow: hidden; }
        #player { position: absolute; inset: 0; width: 100%; height: 100%; }</style></head>
        <body><div id="player"></div>
        <script>
        const post = message => window.webkit.messageHandlers.youtube.postMessage(message);
        var player;
        function onYouTubeIframeAPIReady() {
          player = new YT.Player('player', {
            videoId: '\(id)',
            playerVars: { controls: 0, disablekb: 1, fs: 0, rel: 0, iv_load_policy: 3, playsinline: 1,
                          modestbranding: 1, start: \(start), origin: 'https://www.youtube.com' },
            events: {
              onReady: () => {
                post({ ready: true });
                setInterval(() => post({ time: player.getCurrentTime(), duration: player.getDuration() }), 100);
              },
              onStateChange: event => post({ state: event.data }),
              onError: event => post({ error: event.data })
            }
          });
        }
        </script>
        <script src="https://www.youtube.com/iframe_api"></script>
        </body></html>
        """
    }

    /// The content controller keeps its handlers alive; this keeps the player from being one of them.
    private final class WeakHandler: NSObject, WKScriptMessageHandler {
        weak var target: WKScriptMessageHandler?
        init(_ target: WKScriptMessageHandler) { self.target = target }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            target?.userContentController(controller, didReceive: message)
        }
    }

    private struct Surface: NSViewRepresentable {
        let webView: WKWebView

        func makeNSView(context: Context) -> Container {
            let container = Container()
            webView.frame = container.bounds
            webView.autoresizingMask = [.width, .height]
            container.addSubview(webView)
            return container
        }

        func updateNSView(_ view: Container, context: Context) {}

        /// Clicks and drags go to the frame or canvas item underneath.
        final class Container: NSView {
            override func hitTest(_ point: NSPoint) -> NSView? { nil }
        }
    }
}
