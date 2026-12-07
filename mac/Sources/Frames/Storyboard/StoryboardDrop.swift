import SwiftUI
import FramesCore

enum DropTarget: Equatable {
    case insert(Int)
    case replace(Int)
}

/// Dropping inserts between frames. Holding Option over a frame replaces it.
struct StoryboardDrop: DropDelegate {
    let layout: BoardLayout
    let margin: CGFloat
    @Binding var target: DropTarget?
    let perform: ([NSItemProvider], DropTarget) -> Void

    private func resolve(_ info: DropInfo) -> DropTarget {
        let point = CGPoint(x: info.location.x - margin, y: info.location.y - margin)
        if NSEvent.modifierFlags.contains(.option), let index = layout.frameIndex(at: point) {
            return .replace(index)
        }
        return .insert(layout.insertionIndex(at: point))
    }

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: MediaImport.dropTypes) }
    func dropEntered(info: DropInfo) { target = resolve(info) }
    func dropExited(info: DropInfo) { target = nil }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        let next = resolve(info)
        if target != next { target = next }
        return DropProposal(operation: .copy)
    }

    func performDrop(info: DropInfo) -> Bool {
        let resolved = resolve(info)
        target = nil
        let providers = info.itemProviders(for: MediaImport.dropTypes)
        guard !providers.isEmpty else { return false }
        perform(providers, resolved)
        return true
    }
}
