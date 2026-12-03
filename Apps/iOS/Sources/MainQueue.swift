import Foundation

/// Runs `work` on the main actor, in the order of the calls.
func onMain(_ work: @escaping @MainActor @Sendable () -> Void) {
    DispatchQueue.main.async { MainActor.assumeIsolated(work) }
}
