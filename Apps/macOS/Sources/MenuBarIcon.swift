import AppKit
import MacRemoteDesign
import SwiftUI

/// The menu bar icon: the Laser ring as a template image, so macOS tints it for the menu bar.
@MainActor
enum MenuBarIcon {
    private static var cache: [Bool: NSImage] = [:]

    /// The icon with a filled center when connected, and an outlined center while waiting.
    static func image(connected: Bool) -> NSImage {
        if let image = cache[connected] { return image }
        let size: CGFloat = 18
        let renderer = ImageRenderer(
            content: LaserRingMark(style: .monochrome(.black), filled: connected).frame(width: size, height: size))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        let image = renderer.nsImage ?? NSImage(size: NSSize(width: size, height: size))
        image.size = NSSize(width: size, height: size)
        image.isTemplate = true
        image.accessibilityDescription = connected ? "MacRemote, connected" : "MacRemote, waiting"
        cache[connected] = image
        return image
    }
}

extension RemoteServer.Status {
    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}
