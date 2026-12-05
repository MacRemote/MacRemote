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
    /// The session screen shows what the thumb does now.
    @Test func activityFollowsTheGesture() {
        var d = Driver()
        #expect(d.engine.activity == nil)
        _ = d.down(200, 300, at: 0)
        #expect(d.engine.activity == nil)
        _ = d.tick(0.31)
        #expect(d.engine.activity == .moving)
        _ = d.up(200, 300, at: 0.5)
        #expect(d.engine.activity == nil)
        _ = d.down(200, 300, at: 1)
        _ = d.up(200, 300, at: 1.05)
        _ = d.down(200, 300, at: 1.1)
        _ = d.tick(1.41)
        #expect(d.engine.activity == .dragging)
        _ = d.up(200, 300, at: 1.5)
        #expect(d.engine.activity == nil)
    }

    /// A palm or a second finger is not tracked: the surface then needs no display link.
    @Test func onlyTheFirstFingerIsTracked() {
        var d = Driver()
        _ = d.down(200, 300, at: 0, radius: 60.5)
        #expect(!d.engine.isTracking)
        _ = d.down(100, 300, at: 0.1, touch: 2)
        #expect(d.engine.isTracking)
        _ = d.up(100, 300, at: 0.15, touch: 2)
        #expect(!d.engine.isTracking)
    }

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

    /// A quick slide without a hold scrolls, like a page on the phone. Thumb up scrolls the content down
    /// (positive).
    @Test func quickSlideScrolls() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        #expect(d.move(200, 285, at: 0.05) == [.scroll(dy: 30)])
        #expect(d.move(200, 275, at: 0.1) == [.scroll(dy: 20)])
        #expect(d.move(200, 285, at: 0.15) == [.scroll(dy: -20)])
        #expect(d.tick(0.4).isEmpty)
        #expect(d.up(200, 285, at: 0.5).isEmpty)
    }

    /// A fast flick at 1000 pt/s: drives a flick and returns the scroll of the ticks until `end`, one tick per
    /// 1/60 s.
    private func flickAndCoast(_ d: inout Driver, until end: TimeInterval) -> [Double] {
        _ = d.down(200, 300, at: 0)
        _ = d.move(200, 280, at: 0.02)
        _ = d.move(200, 260, at: 0.04)
        _ = d.up(200, 240, at: 0.06)
        var scrolls: [Double] = []
        var t = 0.06
        while t < end {
            t += 1.0 / 60
            for case .scroll(let dy) in d.tick(t) { scrolls.append(dy) }
        }
        return scrolls
    }

    /// After a fast flick, the content keeps scrolling and slows down, like a page on the iPhone.
    @Test func fastFlickCoastsAndSlowsDown() {
        var d = Driver()
        let scrolls = flickAndCoast(&d, until: 0.5)
        #expect(scrolls.count >= 20)
        #expect(scrolls.allSatisfy { $0 > 0 })
        #expect(scrolls.last! < scrolls.first!)
        #expect(d.engine.needsTicks)
    }

    /// The coast stops by itself after a finite distance.
    @Test func coastStops() {
        var d = Driver()
        let scrolls = flickAndCoast(&d, until: 6)
        let total = scrolls.reduce(0, +)
        #expect(total > 500 && total < 2000)
        #expect(!d.engine.needsTicks)
        #expect(d.tick(7).isEmpty)
    }

    /// A thumb that stops before it lifts does not coast.
    @Test func restBeforeLiftDoesNotCoast() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        _ = d.move(200, 260, at: 0.04)
        #expect(d.up(200, 260, at: 0.3).isEmpty)
        #expect(d.tick(0.32).isEmpty)
        #expect(!d.engine.needsTicks)
    }

    /// A touch stops the coast, and that tap does not click.
    @Test func touchStopsCoastWithoutClick() {
        var d = Driver()
        _ = flickAndCoast(&d, until: 0.1)
        #expect(d.down(200, 300, at: 0.11).isEmpty)
        #expect(d.tick(0.13).isEmpty)
        #expect(d.up(200, 300, at: 0.15).isEmpty)
        #expect(d.tap(at: 1) == [.click(.left), .haptic(.tick)])
    }

    /// During a hold, the cursor follows the phone and thumb movement does nothing: a quick slide does not stop
    /// the cursor and does not scroll.
    @Test func holdIgnoresThumbSlide() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        _ = d.tick(0.31)
        var outputs = d.move(200, 270, at: 0.35)
        outputs += d.move(200, 230, at: 0.4)
        outputs += d.move(200, 290, at: 0.45)
        #expect(outputs.isEmpty)
        #expect(d.up(200, 290, at: 0.6) == [.motion(false)])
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

    /// Only a vertical slide scrolls. A sideways slide without a hold does nothing.
    @Test func sidewaysSlideWithoutHoldDoesNothing() {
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

    /// The thumb drifts 11 pt while it waits for the hold. A slow drift is not a scroll: the hold still starts.
    @Test func slowDriftBeforeTheHoldStillHolds() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        var outputs: [GestureOutput] = []
        for i in 1...11 {
            outputs += d.move(200, 300 - CGFloat(i), at: Double(i) * 0.025)
        }
        outputs += d.tick(0.31)
        #expect(!outputs.contains { if case .scroll = $0 { true } else { false } })
        #expect(outputs.contains(.motion(true)))
    }

    /// A slow sideways drift before the hold does not spend the touch either.
    @Test func slowSidewaysDriftBeforeTheHoldStillHolds() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        _ = d.move(212, 300, at: 0.25)
        #expect(d.tick(0.31).contains(.motion(true)))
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

    /// An armed tap right after a left click is a right click, not a double click.
    @Test func armedSecondTapIsARightClick() {
        var d = Driver()
        #expect(d.tap(at: 0) == [.click(.left), .haptic(.tick)])
        d.engine.rightClickArmed = true
        #expect(d.tap(at: 0.15) == [.click(.right), .haptic(.tick)])
        #expect(!d.engine.rightClickArmed)
    }

    /// A tap soon after a right click is a left click: the right click does not start a double click.
    @Test func tapAfterARightClickIsALeftClick() {
        var d = Driver()
        d.engine.rightClickArmed = true
        #expect(d.tap(at: 0) == [.click(.right), .haptic(.tick)])
        #expect(d.tap(at: 0.15) == [.click(.left), .haptic(.tick)])
    }

    /// During a hold, a diagonal thumb slide does nothing either.
    @Test func holdIgnoresDiagonalSlide() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        _ = d.tick(0.31)
        var outputs = d.move(240, 260, at: 0.35)
        outputs += d.move(280, 220, at: 0.4)
        #expect(outputs.isEmpty)
        #expect(d.engine.activity == .moving)
    }

    /// A drag that moved still releases the button when the thumb lifts.
    @Test func dragEndsAfterAMove() {
        var d = Driver()
        _ = d.tap(at: 0)
        _ = d.down(200, 300, at: 0.15)
        #expect(d.tick(0.46).contains(.button(.left, down: true)))
        #expect(d.move(230, 260, at: 0.6).isEmpty)
        let outputs = d.up(230, 260, at: 0.8)
        #expect(outputs.contains(.button(.left, down: false)))
        #expect(outputs.contains(.motion(false)))
    }
}
