import Foundation

protocol DeadlineScheduler: Sendable {
    /// Monotonic elapsed time from a scheduler-local origin.
    var now: Duration { get }
    func schedule(at deadline: Duration, fire: @escaping @Sendable () async -> Void) -> @Sendable () -> Void
}

struct ContinuousDeadlineScheduler: DeadlineScheduler {
    private let clock = ContinuousClock()
    private let origin = ContinuousClock.now

    var now: Duration { origin.duration(to: clock.now) }

    func schedule(at deadline: Duration, fire: @escaping @Sendable () async -> Void) -> @Sendable () -> Void {
        let instant = origin.advanced(by: deadline)
        let task = Task {
            do {
                try await clock.sleep(until: instant)
                await fire()
            } catch {
                // Cancelling the timer wakes its sleep during settlement or teardown.
            }
        }
        return { task.cancel() }
    }
}
