import AppKit
import QuartzCore

/// Calls a closure once per display frame with the frame's target time (the clock of `CACurrentMediaTime`).
///
/// A display link needs an Objective-C target. This object is that target, so the owner can stay a Swift class.
@MainActor final class FrameTicker: NSObject {
    private var link: CADisplayLink?
    private let onFrame: (TimeInterval) -> Void

    /// Starts a display link that follows the display of `view`, or of the main screen when `view` is `nil`.
    init(view: NSView?, onFrame: @escaping (TimeInterval) -> Void) {
        self.onFrame = onFrame
        super.init()
        let link =
            view?.displayLink(target: self, selector: #selector(frame(_:)))
            ?? NSScreen.main?.displayLink(target: self, selector: #selector(frame(_:)))
        link?.add(to: .main, forMode: .common)
        self.link = link
    }

    func invalidate() {
        link?.invalidate()
        link = nil
    }

    @objc private func frame(_ link: CADisplayLink) {
        onFrame(link.targetTimestamp)
    }
}
