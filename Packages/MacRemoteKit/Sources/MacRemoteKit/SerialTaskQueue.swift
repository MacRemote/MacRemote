/// Runs async work on the main actor one item at a time, in the order of ``enqueue(_:)``.
///
/// The Mac runs the commands of the iPhone with it: a slide key that waits for a browser to come to the front is
/// not overtaken by the next key.
@MainActor
public final class SerialTaskQueue {
    private var last: Task<Void, Never>?
    /// All work that has not finished, so that ``cancelAll()`` reaches the work that runs.
    private var tasks: [Int: Task<Void, Never>] = [:]
    private var nextID = 0
    /// Increases with each ``cancelAll()``. Work from an older generation does not start.
    private var generation = 0

    public init() {}

    /// Adds work. It starts when all earlier work has finished.
    public func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = last
        let generation = generation
        let id = nextID
        nextID += 1
        let task = Task { @MainActor [weak self] in
            await previous?.value
            defer { self?.tasks[id] = nil }
            guard let self, self.generation == generation, !Task.isCancelled else { return }
            await work()
        }
        tasks[id] = task
        last = task
    }

    /// Cancels the work that runs and drops the work that waits, for example when the session ends.
    public func cancelAll() {
        generation += 1
        for task in tasks.values { task.cancel() }
    }

    /// Waits until all work that was added so far has finished or was dropped.
    public func waitUntilIdle() async {
        await last?.value
    }
}
