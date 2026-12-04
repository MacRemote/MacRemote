import Testing

@testable import MacRemoteKit

struct MotionMapperTests {
    @Test func stillPhoneGivesNoDelta() {
        let delta = MotionMapper().delta(for: RotationRate(x: 0, y: 0, z: 0), interval: 0.01)
        #expect(delta == PointerDelta(dx: 0, dy: 0))
    }

    @Test func rateBelowDeadZoneIsIgnored() {
        let delta = MotionMapper().delta(for: RotationRate(x: 0.01, y: 0, z: -0.019), interval: 0.01)
        #expect(delta == PointerDelta(dx: 0, dy: 0))
    }

    @Test func turningLeftMovesCursorLeft() {
        let delta = MotionMapper(sensitivity: 0.5).delta(for: RotationRate(x: 0, y: 0, z: 1), interval: 0.01)
        #expect(delta == PointerDelta(dx: -18, dy: 0))
    }

    @Test func tiltingUpMovesCursorUp() {
        let delta = MotionMapper(sensitivity: 0.5).delta(for: RotationRate(x: 1, y: 0, z: 0), interval: 0.01)
        #expect(delta == PointerDelta(dx: 0, dy: -18))
    }

    @Test func sensitivityScalesGain() {
        #expect(MotionMapper(sensitivity: 0).gain == 600)
        #expect(MotionMapper(sensitivity: 1).gain == 3000)
    }

    @Test func defaultSensitivityIsSixtyPercent() {
        #expect(MotionMapper.defaultSensitivity == 0.6)
        #expect(MotionMapper().sensitivity == MotionMapper.defaultSensitivity)
    }

    @Test func rollIsIgnored() {
        let delta = MotionMapper().delta(for: RotationRate(x: 0, y: 5, z: 0), interval: 0.01)
        #expect(delta == PointerDelta(dx: 0, dy: 0))
    }

    @Test func longIntervalIsCapped() {
        let mapper = MotionMapper(sensitivity: 0.5)
        let capped = mapper.delta(for: RotationRate(x: 0, y: 0, z: 1), interval: 30)
        #expect(capped == mapper.delta(for: RotationRate(x: 0, y: 0, z: 1), interval: MotionMapper.maxInterval))
        #expect(MotionMapper.maxInterval == 0.05)
    }
}
