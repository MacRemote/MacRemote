import CoreText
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
