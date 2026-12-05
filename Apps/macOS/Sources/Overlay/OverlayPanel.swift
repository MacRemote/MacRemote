import AppKit
import QuartzCore

/// A transparent panel over one display that draws the laser or the spotlight.
///
/// It floats above full-screen apps, shows on all Spaces, never takes clicks and never becomes the key window.
final class OverlayPanel: NSPanel {
    let displayID: UInt32

    /// The laser: a soft glow under a bright core. Both are a little transparent, so the slide shows through.
    private let laserLayer = CALayer()
    private let laserGlow = CAGradientLayer()
    private let laserCore = CAGradientLayer()
    /// The spotlight dim: a container with a small layer that has the hole (``spotlightHole``) and four plain
    /// bands around it. A pointer move only sets five frames: no full-display path is drawn again.
    private let spotlightLayer = CALayer()
    private let spotlightHole = CAShapeLayer()
    private let spotlightBands = (0..<4).map { _ in CALayer() }
    private let ringLayer = CAShapeLayer()
    private var look: OverlayLook?
    /// The spotlight radius that the hole and ring paths have now.
    private var spotlightRadius: CGFloat?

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
        for layer in [root, container, spotlightLayer, spotlightHole, ringLayer, laserLayer, laserGlow, laserCore] {
            layer.contentsScale = scale
        }

        spotlightHole.fillRule = .evenOdd
        spotlightLayer.addSublayer(spotlightHole)
        for band in spotlightBands { spotlightLayer.addSublayer(band) }
        ringLayer.fillColor = nil
        ringLayer.strokeColor = NSColor.white.withAlphaComponent(0.35).cgColor
        ringLayer.lineWidth = 2
        for gradient in [laserGlow, laserCore] {
            gradient.type = .radial
            gradient.startPoint = CGPoint(x: 0.5, y: 0.5)
            gradient.endPoint = CGPoint(x: 1, y: 1)
            laserLayer.addSublayer(gradient)
        }
        laserGlow.locations = [0, 0.4, 1]
        laserCore.locations = [0, 1]
        laserCore.masksToBounds = true
        for layer in [spotlightLayer, ringLayer, laserLayer] {
            layer.opacity = 0
            container.addSublayer(layer)
        }
        setFrame(screen.frame, display: false)
    }

    /// The glow radius, as a multiple of the core radius.
    private static let laserGlowScale: CGFloat = 3
    /// The opacity of the glow at the center of the dot.
    private static let laserGlowAlpha: CGFloat = 0.45
    /// The part of white in the center of the core. It makes the center look hot.
    private static let laserCoreWhite: CGFloat = 0.45
    private static let laserCoreCenterAlpha: CGFloat = 0.92
    private static let laserCoreEdgeAlpha: CGFloat = 0.75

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
            let color = look.laserColor
            let hot = color.blended(withFraction: Self.laserCoreWhite, of: .white) ?? color
            laserCore.frame = circle
            laserCore.cornerRadius = look.radius
            laserCore.colors = [
                hot.withAlphaComponent(Self.laserCoreCenterAlpha).cgColor,
                color.withAlphaComponent(Self.laserCoreEdgeAlpha).cgColor,
            ]
            let glowRadius = look.radius * Self.laserGlowScale
            laserGlow.frame = circle.insetBy(dx: look.radius - glowRadius, dy: look.radius - glowRadius)
            laserGlow.colors = [
                color.withAlphaComponent(Self.laserGlowAlpha).cgColor,
                color.withAlphaComponent(Self.laserGlowAlpha * 0.4).cgColor,
                color.withAlphaComponent(0).cgColor,
            ]
        case .spotlight:
            // A radius in whole device pixels keeps all hole edges on pixels.
            let radius = (look.radius * backingScaleFactor).rounded() / backingScaleFactor
            if spotlightRadius != radius { buildSpotlightPaths(radius: radius) }
            layOutSpotlight(around: look.point, radius: radius)
            let dim = NSColor.black.withAlphaComponent(look.dimLevel).cgColor
            spotlightHole.fillColor = dim
            for band in spotlightBands { band.backgroundColor = dim }
        }
    }

    /// Builds the hole and ring paths for a radius. Only a new radius builds them again.
    private func buildSpotlightPaths(radius: CGFloat) {
        spotlightRadius = radius
        let square = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
        let hole = CGMutablePath()
        hole.addRect(square)
        hole.addEllipse(in: square)
        spotlightHole.path = hole
        ringLayer.bounds = square
        ringLayer.path = CGPath(ellipseIn: square, transform: nil)
    }

    /// Places the hole square at the pointer and the four bands around it: above, below, left and right. The
    /// square snaps to device pixels, so that no seam shows between the layers.
    private func layOutSpotlight(around point: CGPoint, radius: CGFloat) {
        let display = contentView?.bounds ?? .zero
        let scale = backingScaleFactor
        let snap = { (value: CGFloat) in (value * scale).rounded() / scale }
        let hole = CGRect(x: snap(point.x - radius), y: snap(point.y - radius), width: radius * 2, height: radius * 2)
        spotlightLayer.frame = display
        spotlightHole.frame = hole
        let frames = [
            CGRect(x: 0, y: 0, width: display.width, height: max(0, hole.minY)),
            CGRect(x: 0, y: hole.maxY, width: display.width, height: max(0, display.height - hole.maxY)),
            CGRect(x: 0, y: hole.minY, width: max(0, hole.minX), height: hole.height),
            CGRect(x: hole.maxX, y: hole.minY, width: max(0, display.width - hole.maxX), height: hole.height),
        ]
        for (band, frame) in zip(spotlightBands, frames) { band.frame = frame }
        ringLayer.position = CGPoint(x: hole.midX, y: hole.midY)
    }
}
