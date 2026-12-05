import CoreText
import Foundation
import SwiftUI
import Synchronization

/// Registers and supplies Kode Mono, the app font.
public enum MRFont {
    /// The family name of the bundled font.
    public static let familyName = "Kode Mono"

    private static let isRegistered = Mutex(false)

    /// Registers the bundled font for this process. Call it once at app start, before the first view draws.
    /// Further calls do nothing.
    /// - Returns: `true` if the font is available.
    @discardableResult
    public static func register() -> Bool {
        isRegistered.withLock { registered in
            if registered { return true }
            guard let url = Bundle.module.url(forResource: "KodeMono", withExtension: "ttf") else {
                return false
            }
            var error: Unmanaged<CFError>?
            let succeeded = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
            if succeeded {
                registered = true
            } else if let error = error?.takeRetainedValue(),
                CFErrorGetCode(error) == CTFontManagerError.alreadyRegistered.rawValue
            {
                registered = true
            }
            return registered
        }
    }

    /// `true` after a successful registration.
    static var isAvailable: Bool { isRegistered.withLock { $0 } }
}

extension Font {
    /// Kode Mono at a size. If the font is not registered, the system monospaced font is used.
    public static func mr(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        if MRFont.isAvailable {
            return .custom(MRFont.familyName, size: size).weight(weight)
        }
        return .system(size: size, weight: weight, design: .monospaced)
    }

    /// Screen titles.
    public static var mrTitle: Font { .mr(22, weight: .semibold) }
    /// Body text.
    public static var mrBody: Font { .mr(14) }
    /// Secondary text.
    public static var mrSmall: Font { .mr(12) }
    /// Labels and buttons. Use with `mrLabelStyle()`.
    public static var mrLabel: Font { .mr(10, weight: .medium) }
    /// Pairing codes. Use with `mrCodeStyle()`.
    public static var mrCode: Font { .mr(42, weight: .medium) }
}

extension View {
    /// Uppercase label text with letter spacing.
    public func mrLabelStyle() -> some View {
        font(.mrLabel).textCase(.uppercase).tracking(1.6)
    }

    /// Large code digits with wide letter spacing.
    public func mrCodeStyle() -> some View {
        font(.mrCode).monospacedDigit().tracking(5)
    }
}
