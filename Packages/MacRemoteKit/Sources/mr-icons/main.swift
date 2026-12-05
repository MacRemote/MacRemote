// Renders the app icon PNG files from the Laser ring mark.
// Usage: mr-icons <ios-appiconset> <mac-appiconset> [preview-folder]

import Foundation
import ImageIO
import MacRemoteDesign
import MacRemoteKit
import SwiftUI
import UniformTypeIdentifiers

/// The size of the design canvas, in points. Each image is this canvas at a different scale.
let canvas: CGFloat = 1024

enum Variant {
    case light, dark, tinted
}

/// A full-bleed square for iOS. The system applies the mask.
struct IOSIcon: View {
    let variant: Variant

    var body: some View {
        ZStack {
            background
            mark.frame(width: 620, height: 620)
        }
        .frame(width: canvas, height: canvas)
        .environment(\.colorScheme, variant == .light ? .light : .dark)
    }

    @ViewBuilder private var background: some View {
        switch variant {
        case .light: Color(ThemeColors.light.surface)
        case .dark: Color(ThemeColors.dark.surface)
        case .tinted: Color.black
        }
    }

    @ViewBuilder private var mark: some View {
        if variant == .tinted {
            LaserRingMark(style: .monochrome(.white))
        } else {
            LaserRingMark(glowingDot: true)
        }
    }
}

/// A rounded tile on the macOS icon grid: an 824-point body in a 1024-point canvas.
struct MacIcon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(Color(ThemeColors.dark.surface))
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .strokeBorder(Color(ThemeColors.dark.line2), lineWidth: 4)
                )
                .frame(width: 824, height: 824)
            LaserRingMark(glowingDot: true).frame(width: 500, height: 500)
        }
        .frame(width: canvas, height: canvas)
        .environment(\.colorScheme, .dark)
    }
}

/// A preview of the wordmark and the mark on one theme background, for a visual check.
struct Preview: View {
    let scheme: ColorScheme

    var body: some View {
        let theme = ThemeColors.forScheme(scheme)
        VStack(spacing: 40) {
            Wordmark().frame(width: 900)
            HStack(spacing: 60) {
                LaserRingMark().frame(width: 200)
                LaserRingMark(style: .monochrome(Color(theme.text)), filled: true).frame(width: 36)
                LaserRingMark(style: .monochrome(Color(theme.text)), filled: false).frame(width: 36)
            }
        }
        .padding(40)
        .frame(width: canvas)
        .background(Color(theme.background))
        .environment(\.colorScheme, scheme)
    }
}

@MainActor
func write(_ view: some View, pixels: Int, to url: URL, opaque: Bool = true) throws {
    let renderer = ImageRenderer(content: view)
    renderer.scale = CGFloat(pixels) / canvas
    renderer.isOpaque = opaque
    // Extended range keeps the Display P3 colors that are outside sRGB. The PNG then stores them in Display P3.
    renderer.colorMode = .extendedLinear
    guard let rendered = renderer.cgImage, let image = displayP3(rendered, opaque: opaque) else {
        throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
    }
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else {
        throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: url.path])
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
    }
    print("wrote \(url.lastPathComponent) (\(image.width)×\(image.height))")
}

/// Converts an image to 8-bit Display P3.
func displayP3(_ image: CGImage, opaque: Bool) -> CGImage? {
    guard let space = CGColorSpace(name: CGColorSpace.displayP3),
        let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: (opaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast).rawValue)
    else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return context.makeImage()
}

@MainActor
func run(_ arguments: [String]) throws {
    guard arguments.count >= 3 else {
        print("Usage: mr-icons <ios-appiconset> <mac-appiconset> [preview-folder]")
        exit(64)
    }
    _ = MRFont.register()
    let ios = URL(fileURLWithPath: arguments[1])
    let mac = URL(fileURLWithPath: arguments[2])

    try write(IOSIcon(variant: .light), pixels: 1024, to: ios.appending(path: "AppIcon-1024.png"))
    try write(IOSIcon(variant: .dark), pixels: 1024, to: ios.appending(path: "AppIcon-1024-dark.png"))
    try write(IOSIcon(variant: .tinted), pixels: 1024, to: ios.appending(path: "AppIcon-1024-tinted.png"))

    for points in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
            try write(MacIcon(), pixels: points * scale, to: mac.appending(path: name), opaque: false)
        }
    }

    if arguments.count >= 4 {
        let preview = URL(fileURLWithPath: arguments[3])
        try write(Preview(scheme: .dark), pixels: 1024, to: preview.appending(path: "preview-dark.png"))
        try write(Preview(scheme: .light), pixels: 1024, to: preview.appending(path: "preview-light.png"))
    }
}

try MainActor.assumeIsolated {
    try run(CommandLine.arguments)
}
