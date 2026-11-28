import Foundation

/// Identifies one admission, even if another document or later request uses the same wire ID.
public struct BridgeCallback: Equatable, Sendable {
    let callbackID: String
    fileprivate let nonce = UUID()

    init(_ callbackID: String) {
        self.callbackID = callbackID
    }
}

/// Owned exclusively by one document's BridgeDispatcher actor.
struct CallbackRegistry: Sendable {
    struct Entry: Sendable {
        let callback: BridgeCallback
        let deadline: Duration
        let work: Task<Void, Never>
        let cancelTimer: @Sendable () -> Void
        let reply: @Sendable (Data) -> Void

        func stop() {
            cancelTimer()
            work.cancel()
        }
    }

    private var entries: [String: Entry] = [:]
    var count: Int { entries.count }

    func contains(_ id: String) -> Bool { entries[id] != nil }

    mutating func insert(_ entry: Entry) {
        entries[entry.callback.callbackID] = entry
    }

    mutating func take(_ callback: BridgeCallback) -> Entry? {
        guard entries[callback.callbackID]?.callback == callback else { return nil }
        return entries.removeValue(forKey: callback.callbackID)
    }

    mutating func retireAll() {
        let retired = entries
        entries.removeAll()
        for entry in retired.values { entry.stop() }
    }
}
