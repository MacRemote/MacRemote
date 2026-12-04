import AppKit
import SwiftUI

/// A weak reference to the window that shows a SwiftUI view.
@MainActor final class WindowReference {
    weak var window: NSWindow?

    /// True while the window is on screen and not fully covered.
    var isVisible: Bool {
        guard let window else { return true }
        return window.isVisible && window.occlusionState.contains(.visible)
    }
}

/// Puts the window of the view into a ``WindowReference``.
struct WindowReader: NSViewRepresentable {
    let reference: WindowReference

    func makeNSView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.reference = reference
        return view
    }

    func updateNSView(_ view: ReaderView, context: Context) {
        view.reference = reference
    }

    final class ReaderView: NSView {
        var reference: WindowReference?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            reference?.window = window
        }
    }
}
