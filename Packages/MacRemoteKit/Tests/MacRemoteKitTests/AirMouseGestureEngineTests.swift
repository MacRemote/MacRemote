import CoreGraphics
import Foundation
import Testing

@testable import MacRemoteKit

private struct Driver {
    var engine = AirMouseGestureEngine()

    mutating func down(_ x: CGFloat, _ y: CGFloat, at t: TimeInterval, touch: Int = 1, radius: CGFloat = 8)
        -> [GestureOutput]
    {
        engine.began(touch, at: CGPoint(x: x, y: y), radius: radius, time: t)
    }

    mutating func move(_ x: CGFloat, _ y: CGFloat, at t: TimeInterval, touch: Int = 1) -> [GestureOutput] {
        engine.moved(touch, at: CGPoint(x: x, y: y), time: t)
    }

    mutating func up(_ x: CGFloat, _ y: CGFloat, at t: TimeInterval, touch: Int = 1) -> [GestureOutput] {
        engine.ended(touch, at: CGPoint(x: x, y: y), time: t)
    }

    mutating func tick(_ t: TimeInterval) -> [GestureOutput] { engine.tick(time: t) }

    mutating func tap(at t: TimeInterval, _ x: CGFloat = 200, _ y: CGFloat = 300) -> [GestureOutput] {
        _ = down(x, y, at: t)
        return up(x, y, at: t + 0.08)
    }
}

struct AirMouseGestureEngineTests {
    @Test func tapIsLeftClick() {
        var d = Driver()
        #expect(d.tap(at: 0) == [.click(.left), .haptic(.tick)])
    }

    @Test func armedTapIsRightClickOnce() {
        var d = Driver()
        d.engine.rightClickArmed = true
        #expect(d.tap(at: 0) == [.click(.right), .haptic(.tick)])
        #expect(!d.engine.rightClickArmed)
        #expect(d.tap(at: 1) == [.click(.left), .haptic(.tick)])
    }

    @Test func doubleTapIsDoubleClick() {
        var d = Driver()
        _ = d.tap(at: 0)
        #expect(d.tap(at: 0.25, 210, 305) == [.doubleClick, .haptic(.tick)])
    }

    @Test func thirdTapIsSingleClick() {
        var d = Driver()
        _ = d.tap(at: 0)
        _ = d.tap(at: 0.25)
        #expect(d.tap(at: 0.5) == [.click(.left), .haptic(.tick)])
    }

    @Test func slowSecondTapIsTwoClicks() {
        var d = Driver()
        _ = d.tap(at: 0)
        #expect(d.tap(at: 0.5) == [.click(.left), .haptic(.tick)])
    }

    @Test func farSecondTapIsTwoClicks() {
        var d = Driver()
        _ = d.tap(at: 0)
        #expect(d.tap(at: 0.2, 300, 300) == [.click(.left), .haptic(.tick)])
    }

    @Test func holdMovesThePointer() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        #expect(d.tick(0.2).isEmpty)
        #expect(d.tick(0.31) == [.motion(true), .haptic(.toolOn)])
        #expect(d.up(200, 300, at: 1) == [.motion(false)])
    }

    @Test func holdThenSlideScrolls() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        _ = d.tick(0.31)
        // A quick slide up: the pointer stops and the content scrolls down (positive).
        let start = d.move(200, 276, at: 0.4)
        #expect(start.contains(.motion(false)))
        let up = d.move(200, 266, at: 0.45)
        #expect(up == [.scroll(dy: 20)])
        let down = d.move(200, 276, at: 0.5)
        #expect(down == [.scroll(dy: -20)])
        #expect(d.up(200, 276, at: 0.6).isEmpty)
    }

    @Test func sidewaysDuringHoldKeepsMoving() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        _ = d.tick(0.31)
        #expect(d.move(230, 302, at: 0.4).isEmpty)
    }

    @Test func doubleTapHoldDrags() {
        var d = Driver()
        _ = d.tap(at: 0)
        _ = d.down(200, 300, at: 0.2)
        #expect(d.tick(0.51) == [.button(.left, down: true), .motion(true), .haptic(.double)])
        #expect(d.up(200, 300, at: 1) == [.button(.left, down: false), .motion(false)])
    }

    @Test func cancelDuringDragReleases() {
        var d = Driver()
        _ = d.tap(at: 0)
        _ = d.down(200, 300, at: 0.2)
        _ = d.tick(0.51)
        #expect(d.engine.cancelled(1, time: 0.7) == [.button(.left, down: false), .motion(false)])
    }

    @Test func resetDuringDragReleases() {
        var d = Driver()
        _ = d.tap(at: 0)
        _ = d.down(200, 300, at: 0.2)
        _ = d.tick(0.51)
        #expect(d.engine.reset() == [.button(.left, down: false), .motion(false)])
        #expect(d.up(200, 300, at: 1).isEmpty)
    }

    @Test func cancelIsNotAClick() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        #expect(d.engine.cancelled(1, time: 0.1).isEmpty)
    }

    @Test func moveWithoutHoldDoesNothing() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        #expect(d.move(260, 300, at: 0.05).isEmpty)
        #expect(d.tick(0.4).isEmpty)
        #expect(d.up(260, 300, at: 0.1).isEmpty)
    }

    /// The thumb drifts while the hand moves the phone: here 40 pt up in 2 s. Slow drift is not a scroll, so the
    /// pointer keeps moving.
    @Test func slowDriftDoesNotScroll() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        _ = d.tick(0.31)
        var outputs: [GestureOutput] = []
        for i in 1...40 {
            outputs += d.move(200, 300 - CGFloat(i), at: 0.31 + Double(i) * 0.05)
        }
        #expect(outputs.isEmpty)
    }

    /// iOS reports the radius in steps of about 12 pt. A flat thumb reports 36.3 pt.
    @Test func flatThumbIsNotPalm() {
        var d = Driver()
        _ = d.down(200, 300, at: 0, radius: 36.3)
        #expect(d.tick(0.35).contains(.motion(true)))
    }

    @Test func palmAndSecondFingerIgnored() {
        var d = Driver()
        #expect(d.down(200, 300, at: 0, radius: 60.5).isEmpty)
        #expect(d.up(200, 300, at: 0.05).isEmpty)
        _ = d.down(200, 300, at: 1)
        #expect(d.down(100, 100, at: 1.02, touch: 2).isEmpty)
        #expect(d.up(100, 100, at: 1.05, touch: 2).isEmpty)
        #expect(d.up(200, 300, at: 1.08) == [.click(.left), .haptic(.tick)])
    }
}
