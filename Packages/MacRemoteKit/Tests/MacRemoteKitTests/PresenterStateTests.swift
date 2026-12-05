import CoreGraphics
import Testing

@testable import MacRemoteKit

struct PresenterStateTests {
    private let bounds = CGRect(x: 100, y: 0, width: 1000, height: 600)

    @Test func defaultLevelIsFour() {
        let state = PresenterState()
        #expect(state.sizeLevel(.laser) == 4)
        #expect(state.sizeLevel(.spotlight) == 4)
        #expect(state.tool == nil && !state.locked)
    }

    @Test func resizeClamps() {
        var state = PresenterState()
        state.resize(.laser, steps: 20)
        state.resize(.spotlight, steps: -20)
        #expect(state.sizeLevel(.laser) == 9)
        #expect(state.sizeLevel(.spotlight) == 0)
    }

    @Test func storedLevelsAreClamped() {
        let state = PresenterState(sizeLevels: [.laser: 12])
        #expect(state.sizeLevel(.laser) == 9)
    }

    @Test func pointerClampsToBounds() {
        var state = PresenterState()
        state.recenter(in: bounds)
        state.movePointer(dx: -5000, dy: 5000, in: bounds)
        #expect(state.pointer == CGPoint(x: 100, y: 600))
    }

    @Test func recenterIsTheCenter() {
        var state = PresenterState()
        state.recenter(in: bounds)
        #expect(state.pointer == CGPoint(x: 600, y: 300))
    }

    @Test func resetHidesToolAndKeepsSizes() {
        var state = PresenterState()
        state.apply(tool: .spotlight, locked: true)
        state.resize(.spotlight, steps: 2)
        state.reset()
        #expect(state.tool == nil && !state.locked)
        #expect(state.sizeLevel(.spotlight) == 6)
    }

    @Test func hugeResizeStepsDoNotOverflow() {
        var state = PresenterState(sizeLevels: [.laser: 9, .spotlight: 0])
        state.resize(.laser, steps: Int.max)
        state.resize(.spotlight, steps: Int.min)
        #expect(state.sizeLevel(.laser) == 9)
        #expect(state.sizeLevel(.spotlight) == 0)
    }

    /// A recenter is a jump: the overlay draws it at once, with no glide.
    @Test func recenterCountsAJump() {
        var state = PresenterState(sizeLevels: [:])
        let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
        let before = state.jumps
        state.movePointer(dx: 5, dy: 5, in: bounds)
        #expect(state.jumps == before)
        state.recenter(in: bounds)
        #expect(state.jumps == before + 1)
    }

    /// Each motion message counts, also one that does not move the pointer (a still hand). The overlay uses the
    /// count to tell a still hand from a Wi-Fi stall.
    @Test func everyMoveCounts() {
        var state = PresenterState(sizeLevels: [:])
        let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
        let before = state.moves
        state.movePointer(dx: 0, dy: 0, in: bounds)
        state.movePointer(dx: 3, dy: 0, in: bounds)
        #expect(state.moves == before + 2)
    }
}
