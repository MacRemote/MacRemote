import CoreText
import SwiftUI
import Testing

@testable import MacRemoteDesign

@Test func registersKodeMono() {
    #expect(MRFont.register())
    let families = CTFontManagerCopyAvailableFontFamilyNames() as? [String] ?? []
    #expect(families.contains(MRFont.familyName))
}

@Test func registerIsIdempotent() {
    #expect(MRFont.register())
    #expect(MRFont.register())
}

/// A font made before the app registers Kode Mono is Kode Mono too: the choice does not depend on the call order.
/// Run it alone to see the order problem: `swift test --filter fontNeedsNoEarlierRegister`.
@Test func fontNeedsNoEarlierRegister() {
    #expect(Font.mr(12) == Font.custom(MRFont.familyName, size: 12).weight(.regular))
}
