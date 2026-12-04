import CoreGraphics
import SwiftUI
import Testing

@testable import MacRemoteDesign

@Test func wordmarkWidth() {
    #expect(MarkGeometry.wordmarkWidth == CGFloat(9 * 64 + 8 * 18))
}

@Test(arguments: Array("MACREMOTE"))
func everyLetterHasStrokes(letter: Character) {
    let strokes = MarkGeometry.letter(letter)
    #expect(!strokes.isEmpty)
    for stroke in strokes {
        let box = stroke.path.boundingRect
        #expect(box.minX >= 0 && box.maxX <= MarkGeometry.letterWidth)
        #expect(box.minY >= 0 && box.maxY <= MarkGeometry.letterHeight)
    }
}

@Test func lettersHaveBothStrokeKinds() {
    // Frame strokes are double lines. Detail strokes are single lines.
    let m = MarkGeometry.letter("M")
    #expect(m.filter(\.isDouble).count == 2)
    #expect(m.filter { !$0.isDouble }.count == 1)
    #expect(MarkGeometry.letter("C").allSatisfy { $0.isDouble })
}

@Test func laserRingFitsItsBox() {
    let box = CGRect(x: 0, y: 0, width: 72, height: 72)
    for stroke in MarkGeometry.laserRing() {
        #expect(box.contains(stroke.path.boundingRect))
    }
}

@Test func laserRingIsOpenAtTheTopRight() {
    guard case .double(let ring) = MarkGeometry.laserRing().first else {
        Issue.record("The first stroke must be the ring")
        return
    }
    let outline = ring.strokedPath(StrokeStyle(lineWidth: 2))
    func point(degrees: Double) -> CGPoint {
        let radians = degrees * .pi / 180
        return CGPoint(x: 36 + 28 * cos(radians), y: 36 + 28 * sin(radians))
    }
    #expect(!outline.contains(point(degrees: -45)))
    #expect(outline.contains(point(degrees: 90)))
    #expect(outline.contains(point(degrees: 180)))
    #expect(outline.contains(point(degrees: 0)))
}
