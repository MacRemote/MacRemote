import CoreGraphics
import Foundation
import Testing

@testable import MacRemoteKit

/// Drives the engine with one finger (touch 1) unless a test names another touch.
private struct Driver {
    var engine = PresenterGestureEngine()

    init() { engine.surfaceSize = CGSize(width: 390, height: 600) }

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

    /// Touch down at the point and wait for the hold. Returns the outputs of the hold.
    mutating func hold(_ x: CGFloat, _ y: CGFloat) -> [GestureOutput] {
        _ = down(x, y, at: 0)
        return tick(0.31)
    }

    /// Hold at (200, 300), then slide up 60 pt twice: the spotlight locks. Then lift.
    mutating func lockSpotlight() {
        _ = hold(200, 300)
        _ = move(200, 240, at: 0.35)
        _ = move(200, 180, at: 0.40)
        _ = up(200, 180, at: 0.45)
    }
}

private func slides(_ outputs: [GestureOutput]) -> [SlideDirection] {
    outputs.compactMap { if case .slide(let direction) = $0 { direction } else { nil } }
}

private func tools(_ outputs: [GestureOutput]) -> [GestureOutput] {
    outputs.filter { if case .tool = $0 { true } else { false } }
}

struct PresenterGestureEngineTests {
    @Test func tapIsNextSlide() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        #expect(d.up(202, 300, at: 0.1) == [.slide(.next), .haptic(.tick)])
    }

    @Test func slowTapIsNothing() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        #expect(d.up(200, 300, at: 0.27).isEmpty)
    }

    @Test func swipeRightIsNext() {
        var d = Driver()
        _ = d.down(100, 300, at: 0)
        _ = d.move(120, 300, at: 0.02)
        let outputs = d.move(140, 301, at: 0.07)
        #expect(outputs == [.slide(.next), .haptic(.tick)])
        #expect(d.up(160, 301, at: 0.12).isEmpty)
    }

    @Test func swipeLeftIsPrevious() {
        var d = Driver()
        _ = d.down(300, 300, at: 0)
        _ = d.move(280, 300, at: 0.02)
        #expect(d.move(260, 302, at: 0.07) == [.slide(.previous), .haptic(.tick)])
    }

    @Test func verticalSwipeDoesNothing() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        _ = d.move(200, 280, at: 0.02)
        #expect(d.move(205, 260, at: 0.07).isEmpty)
        #expect(d.up(205, 240, at: 0.12).isEmpty)
    }

    @Test func slowMoveIsNotASwipe() {
        var d = Driver()
        _ = d.down(100, 300, at: 0)
        #expect(d.tick(0.2).isEmpty)
        #expect(d.move(150, 300, at: 0.22).isEmpty)
        #expect(d.tick(0.4).isEmpty)
        #expect(d.up(150, 300, at: 0.45).isEmpty)
    }

    @Test func holdShowsLaser() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        #expect(d.tick(0.29).isEmpty)
        let outputs = d.tick(0.31)
        #expect(outputs.contains(.tool(.laser, locked: false)))
        #expect(outputs.contains(.motion(true)))
        #expect(outputs.contains(.haptic(.toolOn)))
        #expect(outputs.contains(.hint(.toolMap(current: .laser, locked: false))))
        #expect(d.tick(0.5).isEmpty)
    }

    @Test func releaseHidesLaser() {
        var d = Driver()
        _ = d.hold(200, 300)
        let outputs = d.up(200, 300, at: 0.6)
        #expect(outputs.contains(.tool(nil, locked: false)))
        #expect(outputs.contains(.motion(false)))
        #expect(outputs.contains(.hint(nil)))
        #expect(slides(outputs).isEmpty)
    }

    @Test func slideUpGivesSpotlight() {
        var d = Driver()
        _ = d.hold(200, 300)
        #expect(!d.move(200, 260, at: 0.35).contains(.motion(false)))
        let outputs = d.move(200, 240, at: 0.40)
        #expect(outputs.contains(.tool(.spotlight, locked: false)))
        #expect(outputs.contains(.haptic(.double)))
        #expect(outputs.contains(.hint(.toolMap(current: .spotlight, locked: false))))
    }

    @Test func slideBackGivesLaser() {
        var d = Driver()
        _ = d.hold(200, 300)
        _ = d.move(200, 240, at: 0.35)
        let outputs = d.move(200, 300, at: 0.40)
        #expect(outputs.contains(.tool(.laser, locked: false)))
        #expect(outputs.contains(.haptic(.toolOn)))
    }

    @Test func slideDownFromLaserDoesNothing() {
        var d = Driver()
        _ = d.hold(200, 300)
        let outputs = d.move(200, 400, at: 0.35)
        #expect(tools(outputs).isEmpty)
        #expect(!outputs.contains(.haptic(.toolOn)))
    }

    @Test func lockByDistance() {
        var d = Driver()
        _ = d.hold(200, 300)
        _ = d.move(200, 240, at: 0.35)
        let outputs = d.move(200, 180, at: 0.40)
        #expect(outputs.contains(.tool(.spotlight, locked: true)))
        #expect(outputs.contains(.haptic(.strong)))
        #expect(d.engine.lockedTool == .spotlight)
    }

    @Test func lockByEdgeZoneFromLaser() {
        var d = Driver()
        _ = d.hold(200, 100)
        // 30 pt up ends inside the top 12 % (72 pt): the spotlight locks at once.
        let outputs = d.move(200, 70, at: 0.35)
        #expect(outputs.contains(.tool(.spotlight, locked: true)))
        #expect(outputs.contains(.haptic(.strong)))
        #expect(d.engine.lockedTool == .spotlight)
    }

    @Test func thumbInEdgeZoneLocksWithShortSlide() {
        var d = Driver()
        _ = d.hold(200, 50)
        let outputs = d.move(200, 26, at: 0.35)
        #expect(outputs.contains(.tool(.spotlight, locked: true)))
    }

    @Test func lockByEdgeZoneFromSpotlight() {
        var d = Driver()
        _ = d.hold(200, 140)
        #expect(d.move(200, 80, at: 0.35).contains(.tool(.spotlight, locked: false)))
        // 12 pt more up, inside the top 12 % (72 pt) of the surface.
        let outputs = d.move(200, 68, at: 0.40)
        #expect(outputs.contains(.tool(.spotlight, locked: true)))
        #expect(outputs.contains(.haptic(.strong)))
    }

    @Test func releaseInLockKeepsTool() {
        var d = Driver()
        _ = d.hold(200, 300)
        _ = d.move(200, 240, at: 0.35)
        _ = d.move(200, 180, at: 0.40)
        let outputs = d.up(200, 180, at: 0.45)
        #expect(tools(outputs).isEmpty)
        #expect(outputs.contains(.motion(false)) || !outputs.contains(.motion(true)))
        #expect(d.engine.lockedTool == .spotlight)
    }

    @Test func tapInLockUnlocks() {
        var d = Driver()
        d.lockSpotlight()
        _ = d.down(200, 300, at: 1)
        let outputs = d.up(200, 300, at: 1.1)
        #expect(outputs == [.tool(nil, locked: false), .haptic(.tick)])
        #expect(d.engine.lockedTool == nil)
    }

    @Test func swipeInLockChangesSlide() {
        var d = Driver()
        d.lockSpotlight()
        _ = d.down(300, 300, at: 1)
        _ = d.move(280, 300, at: 1.02)
        let outputs = d.move(250, 300, at: 1.07)
        #expect(outputs == [.slide(.previous), .haptic(.tick)])
        #expect(d.engine.lockedTool == .spotlight)
    }

    @Test func verticalInLockDoesNothing() {
        var d = Driver()
        d.lockSpotlight()
        _ = d.down(200, 300, at: 1)
        _ = d.tick(1.31)
        let outputs = d.move(200, 400, at: 1.35) + d.move(200, 200, at: 1.40)
        #expect(tools(outputs).isEmpty)
    }

    @Test func holdInLockMovesTool() {
        var d = Driver()
        d.lockSpotlight()
        _ = d.down(200, 300, at: 1)
        let outputs = d.tick(1.31)
        #expect(outputs.contains(.motion(true)))
        #expect(tools(outputs).isEmpty)
        #expect(!outputs.contains(.haptic(.toolOn)))
        let release = d.up(200, 300, at: 1.5)
        #expect(tools(release).isEmpty)
        #expect(release.contains(.motion(false)))
    }

    @Test func resizeSteps() {
        var d = Driver()
        _ = d.hold(200, 300)
        let bigger = d.move(250, 300, at: 0.35)
        #expect(bigger.filter { $0 == .resize(.laser, steps: 1) }.count == 2)
        #expect(bigger.filter { $0 == .haptic(.step) }.count == 2)
        #expect(bigger.contains(.hint(.sizeBar(.laser))))
        let smaller = d.move(220, 300, at: 0.40)
        #expect(smaller.contains(.resize(.laser, steps: -1)))
    }

    /// The laser keeps moving while the thumb slides: a tool change and a resize do not stop it.
    @Test func motionKeepsMovingWhileSliding() {
        var d = Driver()
        _ = d.hold(200, 300)
        var outputs = d.move(200, 276, at: 0.35)
        outputs += d.move(200, 230, at: 0.40)
        outputs += d.tick(0.6)
        outputs += d.move(240, 230, at: 0.7)
        #expect(outputs.contains(.tool(.spotlight, locked: false)))
        #expect(outputs.contains { if case .resize = $0 { true } else { false } })
        #expect(!outputs.contains(.motion(false)))
    }

    @Test func secondFingerIgnored() {
        var d = Driver()
        _ = d.hold(200, 300)
        #expect(d.down(100, 100, at: 0.4, touch: 2).isEmpty)
        #expect(d.up(100, 100, at: 0.45, touch: 2).isEmpty)
        // The first finger lifts, then a late second finger lifts: no tap, no stuck state.
        _ = d.down(50, 50, at: 0.5, touch: 3)
        _ = d.up(200, 300, at: 0.6)
        #expect(d.up(50, 50, at: 0.62, touch: 3).isEmpty)
        _ = d.down(200, 300, at: 1)
        #expect(d.up(200, 300, at: 1.1) == [.slide(.next), .haptic(.tick)])
    }

    /// iOS reports the radius in steps of about 12 pt. A flat thumb reports 36.3 pt.
    @Test func flatThumbIsNotPalm() {
        var d = Driver()
        _ = d.down(200, 300, at: 0, radius: 36.3)
        #expect(d.tick(0.35).first == .tool(.laser, locked: false))
    }

    /// A palm or a second finger is not tracked: the surface then needs no display link.
    @Test func onlyTheFirstFingerIsTracked() {
        var d = Driver()
        _ = d.down(200, 300, at: 0, radius: 60.5)
        #expect(!d.engine.isTracking)
        _ = d.down(100, 300, at: 0.1, touch: 2)
        #expect(d.engine.isTracking)
        _ = d.down(150, 300, at: 0.2, touch: 3)
        _ = d.up(100, 300, at: 0.25, touch: 2)
        #expect(!d.engine.isTracking)
    }

    @Test func palmIgnored() {
        var d = Driver()
        #expect(d.down(200, 300, at: 0, radius: 60.5).isEmpty)
        #expect(d.tick(0.4).isEmpty)
        #expect(d.up(200, 300, at: 0.1).isEmpty)
    }

    /// The thumb drifts while the hand moves the phone: here 40 pt up and 20 pt sideways in 2 s. Slow drift is not a
    /// slide, so the laser keeps moving.
    @Test func slowDriftKeepsTheLaser() {
        var d = Driver()
        _ = d.hold(200, 300)
        var outputs: [GestureOutput] = []
        for i in 1...40 {
            let t = 0.31 + Double(i) * 0.05
            outputs += d.move(200 + CGFloat(i) * 0.5, 300 - CGFloat(i), at: t)
            outputs += d.tick(t)
        }
        #expect(!outputs.contains(.motion(false)))
        #expect(tools(outputs).isEmpty)
        #expect(!outputs.contains { if case .resize = $0 { true } else { false } })
    }

    /// A quick slide after the thumb rested for a long time still counts from the rest point.
    @Test func quickSlideAfterLongRestChangesTool() {
        var d = Driver()
        _ = d.hold(200, 300)
        _ = d.tick(2)
        _ = d.move(200, 285, at: 2.0)
        _ = d.move(200, 265, at: 2.05)
        #expect(tools(d.move(200, 238, at: 2.1)) == [.tool(.spotlight, locked: false)])
    }

    @Test func cancelIsNotTap() {
        var d = Driver()
        _ = d.down(200, 300, at: 0)
        #expect(d.engine.cancelled(1, time: 0.1).isEmpty)
    }

    @Test func cancelDuringHoldHidesTool() {
        var d = Driver()
        _ = d.hold(200, 300)
        let outputs = d.engine.cancelled(1, time: 0.5)
        #expect(outputs.contains(.tool(nil, locked: false)))
        #expect(outputs.contains(.motion(false)))
        #expect(d.tick(0.7).isEmpty)
    }

    @Test func cancelDuringLockedHoldKeepsTool() {
        var d = Driver()
        d.lockSpotlight()
        _ = d.down(200, 300, at: 1)
        _ = d.tick(1.31)
        let outputs = d.engine.cancelled(1, time: 1.5)
        #expect(tools(outputs).isEmpty)
        #expect(outputs.contains(.motion(false)))
    }

    @Test func resetWithoutLockForgetsTheLock() {
        var d = Driver()
        d.lockSpotlight()
        d.engine.reset(keepingLock: false)
        #expect(d.engine.lockedTool == nil)
        #expect(d.engine.surfaceSize == CGSize(width: 390, height: 600))
        _ = d.down(200, 300, at: 1)
        #expect(d.up(200, 300, at: 1.1) == [.slide(.next), .haptic(.tick)])
    }

    @Test func resetKeepingLockKeepsTheLock() {
        var d = Driver()
        d.lockSpotlight()
        _ = d.down(200, 300, at: 1)
        _ = d.tick(1.31)
        d.engine.reset(keepingLock: true)
        #expect(d.engine.lockedTool == .spotlight)
        // The touch in progress is forgotten: its end has no effect.
        #expect(d.up(200, 300, at: 1.5).isEmpty)
        _ = d.down(200, 300, at: 2)
        #expect(d.up(200, 300, at: 2.1) == [.tool(nil, locked: false), .haptic(.tick)])
    }
}
