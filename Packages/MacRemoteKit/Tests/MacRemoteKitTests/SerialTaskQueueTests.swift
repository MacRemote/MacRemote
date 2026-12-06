import Testing

@testable import MacRemoteKit

@MainActor
struct SerialTaskQueueTests {
    /// A slow command (a browser that comes to the front) must not be overtaken by the next command.
    @Test func workRunsInOrder() async {
        let queue = SerialTaskQueue()
        var order: [Int] = []
        queue.enqueue {
            try? await Task.sleep(for: .milliseconds(50))
            order.append(1)
        }
        queue.enqueue { order.append(2) }
        await queue.waitUntilIdle()
        #expect(order == [1, 2])
    }

    /// Work that waits when the session ends does not run.
    @Test func cancelDropsWaitingWork() async {
        let queue = SerialTaskQueue()
        var ran: [Int] = []
        queue.enqueue {
            try? await Task.sleep(for: .milliseconds(50))
            ran.append(1)
        }
        queue.enqueue { ran.append(2) }
        queue.cancelAll()
        await queue.waitUntilIdle()
        #expect(!ran.contains(2))
    }

    /// The work that runs sees the cancel, so a key does not post after the session ended.
    @Test func cancelReachesRunningWork() async {
        let queue = SerialTaskQueue()
        var sawCancel = false
        queue.enqueue {
            try? await Task.sleep(for: .seconds(5))
            sawCancel = Task.isCancelled
        }
        queue.enqueue {}
        try? await Task.sleep(for: .milliseconds(20))
        queue.cancelAll()
        await queue.waitUntilIdle()
        #expect(sawCancel)
    }
}
