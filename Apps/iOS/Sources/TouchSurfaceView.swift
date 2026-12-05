import MacRemoteKit
import SwiftUI
import UIKit

/// The touch area of the session screen, in presenter and Air Mouse mode. It sends every touch to the controller,
/// and it runs a display link while the gesture engine needs ticks, so that a hold can start without movement.
struct TouchSurface: UIViewRepresentable {
    let controller: GestureController

    func makeUIView(context: Context) -> TouchSurfaceView {
        let view = TouchSurfaceView()
        view.controller = controller
        return view
    }

    func updateUIView(_ view: TouchSurfaceView, context: Context) {
        view.controller = controller
    }

    static func dismantleUIView(_ view: TouchSurfaceView, coordinator: ()) {
        view.stopTracking()
    }
}

final class TouchSurfaceView: UIView {
    var controller: GestureController?

    private var displayLink: CADisplayLink?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        controller?.setSurfaceSize(bounds.size)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            controller?.began(
                Self.id(touch), at: touch.location(in: self), radius: touch.majorRadius, time: touch.timestamp)
        }
        updateDisplayLink()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            controller?.moved(Self.id(touch), at: touch.location(in: self), time: touch.timestamp)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            controller?.ended(Self.id(touch), at: touch.location(in: self), time: touch.timestamp)
        }
        updateDisplayLink()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            controller?.cancelled(Self.id(touch), time: touch.timestamp)
        }
        updateDisplayLink()
    }

    /// A view that leaves the window may get no touch end. Stop the display link, so it does not run on.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { stopTracking() }
    }

    func stopTracking() {
        stopDisplayLink()
    }

    /// The display link runs only while the engine follows a finger or a scroll coasts, to save battery.
    private func updateDisplayLink() {
        if !(controller?.needsTicks ?? false) {
            stopDisplayLink()
        } else if displayLink == nil {
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }

    /// `CADisplayLink.timestamp` and `UITouch.timestamp` use the same clock (system uptime).
    @objc private func tick(_ link: CADisplayLink) {
        controller?.tick(time: link.timestamp)
        updateDisplayLink()
    }

    private static func id(_ touch: UITouch) -> Int {
        ObjectIdentifier(touch).hashValue
    }
}
