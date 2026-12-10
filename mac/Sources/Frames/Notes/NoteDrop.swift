import AppKit
import FramesCore

/// Lets something dragged on a board be dropped on a note in another area: on selected words it
/// links them, elsewhere in the text it writes the element's name as a link.
@MainActor
final class NoteDropTargets {
    static let shared = NoteDropTargets()

    private final class Box { weak var coordinator: NoteEditor.Coordinator?; init(_ c: NoteEditor.Coordinator) { coordinator = c } }
    private var boxes: [Box] = []
    private weak var hovered: NoteEditor.Coordinator?

    func register(_ coordinator: NoteEditor.Coordinator) {
        boxes.removeAll { $0.coordinator == nil || $0.coordinator === coordinator }
        boxes.append(Box(coordinator))
    }

    /// Where a drop at the pointer would go: the note under it, and the words it would link
    /// (its selection when the pointer is over that, else the insertion point under the pointer).
    private func target(at screenPoint: NSPoint) -> (NoteEditor.Coordinator, NSRange)? {
        for box in boxes {
            guard let c = box.coordinator, let textView = c.textView, let window = textView.window, window.isVisible,
                  let scroll = textView.enclosingScrollView else { continue }
            let inWindow = window.convertPoint(fromScreen: screenPoint)
            let inScroll = scroll.convert(inWindow, from: nil)
            guard scroll.bounds.contains(inScroll) else { continue }
            let selection = textView.selectedRange()
            if selection.length > 0 { return (c, selection) }
            let point = textView.convert(inWindow, from: nil)
            return (c, NSRange(location: textView.characterIndexForInsertion(at: point), length: 0))
        }
        return nil
    }

    /// Follows a drag: says whether it is over a note, and shows the words a drop would link.
    @discardableResult func hover(at screenPoint: NSPoint) -> Bool {
        guard let (c, range) = target(at: screenPoint) else { hovered = nil; return false }
        if hovered !== c {
            hovered = c
            if range.length > 0 { c.textView?.showFindIndicator(for: range) }
        }
        return true
    }

    func end() { hovered = nil }

    /// Drops a link at the pointer. True when a note took it.
    func drop(_ link: NoteLink, title: String, at screenPoint: NSPoint) -> Bool {
        defer { hovered = nil }
        guard let (c, range) = target(at: screenPoint) else { return false }
        c.insertLink(link, title: title, in: range)
        if let textView = c.textView {
            textView.window?.makeFirstResponder(textView)
            if range.length > 0 { textView.showFindIndicator(for: range) }
        }
        return true
    }
}
