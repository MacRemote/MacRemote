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
        let size = NSSize(width: 18, height: 18)
        // One bitmap for each display scale: macOS picks the sharp one for the display of the menu bar, also when
        // the app starts on a display with another scale.
        let image = NSImage(size: size)
        for scale in [1.0, 2.0, 3.0] {
            let renderer = ImageRenderer(
                content: LaserRingMark(style: .monochrome(.black), filled: connected)
                    .frame(width: size.width, height: size.height))
            renderer.scale = scale
            guard let cgImage = renderer.cgImage else { continue }
            let rep = NSBitmapImageRep(cgImage: cgImage)
            rep.size = size
            image.addRepresentation(rep)
        }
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
