import SwiftUI

/// Dragging here moves the window. The title bar is hidden, so a few strips stand in for it.
struct WindowDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Handle() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Handle: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
    }
}
