import AppKit
import QuartzCore

/// A transparent panel over one display that draws the laser or the spotlight.
///
/// It floats above full-screen apps, shows on all Spaces, never takes clicks and never becomes the key window.
final class OverlayPanel: NSPanel {
    let displayID: UInt32

    private let laserLayer = CAShapeLayer()
    private let spotlightLayer = CAShapeLayer()
    private let ringLayer = CAShapeLayer()
    private var look: OverlayLook?

    init(screen: NSScreen, displayID: UInt32) {
        self.displayID = displayID
        super.init(
            contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        ignoresMouseEvents = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none

        // A layer-hosting view (the layer is set before wantsLayer), with a flipped container for the drawing, so
        // that AppKit cannot reset the flip. The drawing uses the top-left origin of global display coordinates.
        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        let root = CALayer()
        view.layer = root
        view.wantsLayer = true
        contentView = view
        let container = CALayer()
        container.frame = view.bounds
        container.isGeometryFlipped = true
        root.addSublayer(container)
        let scale = screen.backingScaleFactor
        for layer in [root, container, spotlightLayer, ringLayer, laserLayer] {
            layer.contentsScale = scale
        }

        spotlightLayer.fillRule = .evenOdd
        ringLayer.fillColor = nil
        ringLayer.strokeColor = NSColor.white.withAlphaComponent(0.35).cgColor
        ringLayer.lineWidth = 2
        laserLayer.shadowOffset = .zero
        laserLayer.shadowOpacity = 0.8
        for layer in [spotlightLayer, ringLayer, laserLayer] {
            layer.opacity = 0
            container.addSublayer(layer)
        }
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Draws a look, or hides everything with `nil`. Tool changes fade in 0.1 s. Pointer moves do not animate.
    func render(_ look: OverlayLook?) {
        guard look != self.look else { return }
        let toolChanged = look?.tool != self.look?.tool
        self.look = look
        if look != nil, !isVisible { orderFrontRegardless() }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let look { updatePaths(look) }
        CATransaction.commit()

        if toolChanged || look == nil {
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.1)
            laserLayer.opacity = look?.tool == .laser ? 1 : 0
            spotlightLayer.opacity = look?.tool == .spotlight ? 1 : 0
            ringLayer.opacity = look?.tool == .spotlight ? 1 : 0
            CATransaction.commit()
        }
        if look == nil { orderOut(nil) }
    }

    private func updatePaths(_ look: OverlayLook) {
        let circle = CGRect(
            x: look.point.x - look.radius, y: look.point.y - look.radius, width: look.radius * 2,
            height: look.radius * 2)
        switch look.tool {
        case .laser:
            laserLayer.path = CGPath(ellipseIn: circle, transform: nil)
            laserLayer.fillColor = look.laserColor.cgColor
            laserLayer.shadowColor = look.laserColor.cgColor
            laserLayer.shadowRadius = look.radius * 2
        case .spotlight:
            let path = CGMutablePath()
            path.addRect(contentView?.bounds ?? .zero)
            path.addEllipse(in: circle)
            spotlightLayer.path = path
            spotlightLayer.fillColor = NSColor.black.withAlphaComponent(look.dimLevel).cgColor
            ringLayer.path = CGPath(ellipseIn: circle, transform: nil)
        }
    }
}
