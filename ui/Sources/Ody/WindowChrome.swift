import AppKit
import SwiftUI

/// Where the window's title bar would be. As on a title bar, a click makes the window key, a drag moves it, and a
/// double-click does what System Settings asks of a title bar's, zooming by default.
struct WindowDragRegion: NSViewRepresentable {
    var onDragStart: (() -> Void)?

    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) { view.onDragStart = onDragStart }

    /// Handles the mouse itself: left to the window server (`mouseDownCanMoveWindow`), the click never reaches the
    /// app, so a background window doesn't become key and its page doesn't move to it.
    final class DragView: NSView {
        var onDragStart: (() -> Void)?
        override var mouseDownCanMoveWindow: Bool { false }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return super.mouseDown(with: event) }
            if !window.isKeyWindow { window.makeKeyAndOrderFront(nil) }
            if event.clickCount == 2 {
                window.performTitleBarDoubleClickAction()
            } else {
                onDragStart?()
                window.performDrag(with: event)
            }
        }
    }
}

extension NSWindow {
    /// System Settings ▸ Desktop & Dock. Fill has no public API, so it zooms.
    func performTitleBarDoubleClickAction() {
        let defaults = UserDefaults.standard
        switch defaults.string(forKey: "AppleActionOnDoubleClick") {
        case "Minimize": performMiniaturize(nil)
        case "None": break
        case nil where defaults.bool(forKey: "AppleMiniaturizeOnDoubleClick"): performMiniaturize(nil)
        default: performZoom(nil)
        }
    }
}
