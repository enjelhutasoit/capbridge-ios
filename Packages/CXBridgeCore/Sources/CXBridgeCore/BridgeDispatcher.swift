import Foundation

public protocol BridgeRequestHandler: Sendable {
    func capabilities() async throws -> CapabilityCatalogMethod.Result
    func readProfile() async throws -> ReadProfileMethod.Result
    func preparePaymentIntent(_ terms: PreparePaymentIntentMethod.Parameters) async throws -> PreparePaymentIntentMethod.Result
}

/// Create one dispatcher per trusted document. Retire it when the host replaces the document.
public actor BridgeDispatcher {
    private let handler: any BridgeRequestHandler
    private let scheduler: any DeadlineScheduler
    private var registry = CallbackRegistry()
    private var retired = false

    var pendingCount: Int { registry.count }

    public init(handler: any BridgeRequestHandler) {
        self.handler = handler
        self.scheduler = ContinuousDeadlineScheduler()
    }

    init(handler: any BridgeRequestHandler, scheduler: any DeadlineScheduler) {
        self.handler = handler
        self.scheduler = scheduler
    }

    deinit { registry.retireAll() }

    /// The sink runs synchronously on this actor. If forwarding to WebKit, check the
    /// originating document again at delivery on the main actor.
    @discardableResult
    public func submit(_ message: String, reply: @escaping @Sendable (Data) -> Void) -> BridgeCallback? {
        guard !retired else { return nil }

        let envelope: BridgeEnvelope
        do {
            envelope = try BridgeCodec.decode(message)
        } catch {
            if case let .rejected(id, reason) = error, !registry.contains(id) {
                sendError(reason, id: id, reply: reply)
            }
            return nil
        }

        let id = envelope.callbackID
        guard !registry.contains(id) else { return nil }
        guard registry.count < 32 else {
            sendError(.busy, id: id, reply: reply)
            return nil
        }

        let callback = BridgeCallback(id)
        let budget: Duration
        switch envelope.request {
        case .capabilities, .readProfile: budget = .seconds(5)
        case .preparePaymentIntent: budget = .seconds(60)
        }

        let deadline = scheduler.now + budget
        let cancelTimer = scheduler.schedule(at: deadline) { [weak self] in
            await self?.settle(callback, outcome: .failure(.timeout))
        }

        let work = Task.detached { [weak self, handler, scheduler] in
            guard !Task.isCancelled else { return }
            guard scheduler.now < deadline else {
                await self?.settle(callback, outcome: .failure(.timeout))
                return
            }
            let outcome: Result<Data, BridgeError>
            do {
                let data: Data
                switch envelope.request {
                case .capabilities:
                    data = try await Self.encode(handler.capabilities(), id: id)
                case .readProfile:
                    data = try await Self.encode(handler.readProfile(), id: id)
                case let .preparePaymentIntent(terms):
                    data = try await Self.encode(handler.preparePaymentIntent(terms), id: id)
                }
                outcome = .success(data)
            } catch is CancellationError {
                outcome = .failure(.cancelled)
            } catch {
                outcome = .failure((error as? BridgeError) ?? .internalError)
            }
            await self?.settle(callback, outcome: outcome)
        }
        registry.insert(.init(callback: callback, deadline: deadline, work: work, cancelTimer: cancelTimer, reply: reply))
        return callback
    }

    public func cancel(_ callback: BridgeCallback) {
        settle(callback, outcome: .failure(.cancelled))
    }

    public func retire() {
        retired = true
        registry.retireAll()
    }

    private func settle(_ callback: BridgeCallback, outcome: Result<Data, BridgeError>) {
        guard let entry = registry.take(callback) else { return }
        entry.stop()
        if scheduler.now >= entry.deadline {
            sendError(.timeout, id: callback.callbackID, reply: entry.reply)
            return
        }
        switch outcome {
        case let .success(data): entry.reply(data)
        case let .failure(error): sendError(error, id: callback.callbackID, reply: entry.reply)
        }
    }

    private static func encode<T: Codable & Sendable>(_ result: T, id: String) throws -> Data {
        try BridgeCodec.encode(BridgeReply.success(protocolVersion: BridgeCodec.protocolVersion, callbackID: id, result: result))
    }

    private func sendError(_ error: BridgeError, id: String, reply: @Sendable (Data) -> Void) {
        let failure = BridgeReply<EmptyBridgeParameters>.failure(
            protocolVersion: BridgeCodec.protocolVersion, callbackID: id, error: error
        )
        // All error fields are bounded, scalar values and the codec already validated the ID.
        if let data = try? BridgeCodec.encode(failure) { reply(data) }
    }
}
