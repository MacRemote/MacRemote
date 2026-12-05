import CoreMotion
import MacRemoteKit

/// Reads device motion and sends pointer movement while the user holds the pad.
///
/// Motion updates run from `start()` to `stop()`, so a new hold has no start-up delay.
@MainActor final class MotionStreamer {
    var mapper = MotionMapper()

    private let manager = CMMotionManager()
    private let send: (PointerDelta) -> Void
    private var lastTimestamp: TimeInterval?
    private var isHolding = false

    init(send: @escaping (PointerDelta) -> Void) {
        self.send = send
    }

    /// Starts motion updates at 100 Hz.
    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        lastTimestamp = nil
        manager.deviceMotionUpdateInterval = 1.0 / 100
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let motion else { return }
            let rate = RotationRate(x: motion.rotationRate.x, y: motion.rotationRate.y, z: motion.rotationRate.z)
            let timestamp = motion.timestamp
            MainActor.assumeIsolated { self?.handle(rate, at: timestamp) }
        }
    }

    /// Stops motion updates.
    func stop() {
        manager.stopDeviceMotionUpdates()
        isHolding = false
    }

    /// The user starts to hold the pad. Pointer movement starts.
    func begin() { isHolding = true }

    /// The user releases the pad. Pointer movement stops.
    func end() { isHolding = false }

    private func handle(_ rate: RotationRate, at timestamp: TimeInterval) {
        defer { lastTimestamp = timestamp }
        guard isHolding, let lastTimestamp else { return }
        // A still hand sends zero movement too. Thus the Mac sees a steady stream, and a gap means a Wi-Fi stall,
        // not a still hand: a movement from rest does not glide.
        send(mapper.delta(for: rate, interval: timestamp - lastTimestamp))
    }
}
