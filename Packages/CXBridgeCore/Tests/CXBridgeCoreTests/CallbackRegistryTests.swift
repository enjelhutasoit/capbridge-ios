import Foundation
import XCTest
@testable import CXBridgeCore

final class CallbackRegistryTests: XCTestCase {
    func testLateCompletionCannotTakeReplacementReservation() {
        var registry = CallbackRegistry()
        let work = Task<Void, Never> {}
        defer { work.cancel() }
        func entry() -> CallbackRegistry.Entry {
            .init(callback: BridgeCallback("same"), deadline: .seconds(5),
                  work: work, cancelTimer: {}, reply: { _ in })
        }
        let original = entry()
        let replacement = entry()
        registry.insert(original)
        XCTAssertNotNil(registry.take(original.callback))
        registry.insert(replacement)
        XCTAssertNil(registry.take(original.callback))
        XCTAssertEqual(registry.count, 1)
        XCTAssertNotNil(registry.take(replacement.callback))
        XCTAssertEqual(registry.count, 0)
    }

    func testRetiringDocumentCancelsRunningHandler() async {
        let started = expectation(description: "Native operation running")
        let cancelled = expectation(description: "Native cancellation observed")
        let gate = AsyncStream<Void>.makeStream()
        let dispatcher = BridgeDispatcher(handler: Handler {
            await withTaskCancellationHandler {
                started.fulfill()
                for await _ in gate.stream {}
            } onCancel: {
                cancelled.fulfill()
            }
            return .init(displayName: "Late")
        }, scheduler: ManualScheduler())
        let replies = ReplyLog()
        await dispatcher.submit(profile("leave"), reply: replies.append)
        await fulfillment(of: [started], timeout: 3)
        await dispatcher.retire()
        gate.continuation.finish()
        await fulfillment(of: [cancelled], timeout: 3)
        let pending = await dispatcher.pendingCount
        XCTAssertEqual(pending, 0)
        XCTAssertEqual(try replies.objects().count, 0)
    }

    func testCompletedCallIgnoresRepeatedTimerAndCancellation() async throws {
        let timer = ManualScheduler()
        let dispatcher = BridgeDispatcher(handler: Handler { .init(displayName: "Member") }, scheduler: timer)
        let delivered = expectation(description: "Profile reply")
        let replies = ReplyLog()
        let handle = await dispatcher.submit(profile("id")) { data in
            replies.append(data)
            delivered.fulfill()
        }
        let callback = try XCTUnwrap(handle)
        await fulfillment(of: [delivered], timeout: 3)
        await timer.replay(0)
        await dispatcher.cancel(callback)
        let pending = await dispatcher.pendingCount
        XCTAssertEqual(pending, 0)
        XCTAssertEqual(timer.cancelledCount, 1)
        let values = try replies.objects()
        XCTAssertEqual(values.count, 1)
        XCTAssertEqual((values.first?["result"] as? [String: String])?["displayName"], "Member")
    }

    func testDuplicateSuppressionTimeoutAndIDReuse() async throws {
        let timer = ManualScheduler()
        let replies = ReplyLog()
        let dispatcher = BridgeDispatcher(handler: Handler.suspendedProfile, scheduler: timer)
        let first = await dispatcher.submit(profile("same"), reply: replies.append)
        let old = try XCTUnwrap(first)
        let duplicate = await dispatcher.submit(profile("same"), reply: replies.append)
        XCTAssertNil(duplicate)
        let malformed = #"{"callbackId":"same"}"#
        await dispatcher.submit(malformed, reply: replies.append)

        XCTAssertEqual(timer.deadlines, [.seconds(5)])
        await timer.advance(to: .seconds(5))
        let second = await dispatcher.submit(profile("same"), reply: replies.append)
        let current = try XCTUnwrap(second)
        await dispatcher.cancel(old)
        await timer.replay(0)
        let pending = await dispatcher.pendingCount
        XCTAssertEqual(pending, 1)
        await dispatcher.cancel(current)
        await dispatcher.cancel(current)
        let finalCount = await dispatcher.pendingCount
        XCTAssertEqual(finalCount, 0)
        XCTAssertEqual(try replies.codes(), ["TIMEOUT", "CANCELLED"])
    }

    func testCompletionObservesElapsedDeadlineBeforeTimerIsDelivered() async throws {
        let timer = ManualScheduler()
        let gate = AsyncStream<Void>.makeStream()
        let started = expectation(description: "Handler admitted")
        let delivered = expectation(description: "Timeout reply")
        let dispatcher = BridgeDispatcher(handler: Handler {
            started.fulfill()
            for await _ in gate.stream { break }
            return .init(displayName: "Too late")
        }, scheduler: timer)
        let replies = ReplyLog()
        await dispatcher.submit(profile("slow")) { data in
            replies.append(data)
            delivered.fulfill()
        }
        await fulfillment(of: [started], timeout: 3)
        timer.setTime(.seconds(5))
        gate.continuation.finish()
        await fulfillment(of: [delivered], timeout: 3)
        await timer.replay(0)
        XCTAssertEqual(try replies.codes(), ["TIMEOUT"])
    }

    func testDocumentLimitAndSilentRetirement() async throws {
        let timer = ManualScheduler()
        let dispatcher = BridgeDispatcher(handler: Handler.suspendedProfile, scheduler: timer)
        let replies = ReplyLog()
        for index in 0..<32 {
            let admitted = await dispatcher.submit(profile("p-\(index)"), reply: replies.append)
            XCTAssertNotNil(admitted)
        }
        await dispatcher.submit(profile("p-0"), reply: replies.append)
        await dispatcher.submit(profile("overflow"), reply: replies.append)
        XCTAssertEqual(try replies.codes(), ["BUSY"])
        await dispatcher.retire()
        await dispatcher.retire()
        await timer.advance(to: .seconds(60))
        await dispatcher.submit(profile("new"), reply: replies.append)
        let pending = await dispatcher.pendingCount
        XCTAssertEqual(pending, 0)
        XCTAssertEqual(timer.cancelledCount, 32)
        XCTAssertEqual(try replies.codes(), ["BUSY"])
    }

    func testLateEventsFromOldDocumentCannotSettleNewPayment() async throws {
        let oldTimer = ManualScheduler()
        let currentTimer = ManualScheduler()
        let old = BridgeDispatcher(handler: Handler.suspendedProfile, scheduler: oldTimer)
        let current = BridgeDispatcher(handler: Handler.suspendedProfile, scheduler: currentTimer)
        let replies = ReplyLog()
        let first = await old.submit(profile("repeat"), reply: replies.append)
        let stale = try XCTUnwrap(first)
        await old.retire()
        let payment = """
        {"protocolVersion":"1.0.0","callbackId":"repeat","method":"paymentIntent.prepare",
        "params":{"amountMinor":1,"currency":"USD","idempotencyKey":"order"}}
        """
        await current.submit(payment, reply: replies.append)
        await current.cancel(stale)
        await oldTimer.replay(0)
        XCTAssertEqual(currentTimer.deadlines, [.seconds(60)])
        await currentTimer.advance(to: .seconds(59))
        XCTAssertEqual(try replies.objects().count, 0)
        await currentTimer.advance(to: .seconds(60))
        XCTAssertEqual(try replies.codes(), ["TIMEOUT"])
        let pending = await current.pendingCount
        XCTAssertEqual(pending, 0)
    }

    private func profile(_ id: String) -> String {
        #"{"protocolVersion":"1.0.0","callbackId":"\#(id)","method":"profile.read","params":{}}"#
    }
}

private struct Handler: BridgeRequestHandler {
    let read: @Sendable () async throws -> ReadProfileMethod.Result

    static var suspendedProfile: Handler {
        Handler {
            let gate = AsyncStream<Void>.makeStream()
            defer { gate.continuation.finish() }
            for await _ in gate.stream {}
            throw CancellationError()
        }
    }

    func capabilities() async throws -> CapabilityCatalogMethod.Result { .init(methods: []) }
    func readProfile() async throws -> ReadProfileMethod.Result { try await read() }
    func preparePaymentIntent(_ terms: PreparePaymentIntentMethod.Parameters) async throws -> PreparePaymentIntentMethod.Result {
        _ = try await read()
        return .init(intentId: terms.idempotencyKey)
    }
}

private final class ReplyLog: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Data] = []

    func append(_ value: Data) { lock.withLock { values.append(value) } }

    func objects() throws -> [[String: Any]] {
        try lock.withLock { values }.map { try XCTUnwrap(JSONSerialization.jsonObject(with: $0) as? [String: Any]) }
    }

    func codes() throws -> [String] {
        try objects().map { try XCTUnwrap(($0["error"] as? [String: String])?["code"]) }
    }
}

private final class ManualScheduler: DeadlineScheduler, @unchecked Sendable {
    private struct Alarm {
        let deadline: Duration
        let fire: @Sendable () async -> Void
        var cancelled = false
    }

    private let lock = NSLock()
    private var time = Duration.zero
    private var alarms: [Alarm] = []

    var now: Duration { lock.withLock { time } }
    var deadlines: [Duration] { lock.withLock { alarms.map(\.deadline) } }
    var cancelledCount: Int { lock.withLock { alarms.filter(\.cancelled).count } }

    func schedule(at deadline: Duration, fire: @escaping @Sendable () async -> Void) -> @Sendable () -> Void {
        let index = lock.withLock {
            alarms.append(Alarm(deadline: deadline, fire: fire))
            return alarms.count - 1
        }
        return { self.lock.withLock { self.alarms[index].cancelled = true } }
    }

    func setTime(_ value: Duration) { lock.withLock { time = value } }

    func advance(to value: Duration) async {
        setTime(value)
        let due = lock.withLock { alarms.filter { !$0.cancelled && $0.deadline <= value } }
        for alarm in due { await alarm.fire() }
    }

    /// Simulate an already queued timer notification after cancellation.
    func replay(_ index: Int) async {
        let fire = lock.withLock { alarms[index].fire }
        await fire()
    }
}
