/// Stable error codes shared with partner clients.
public enum BridgeError: String, Codable, Error, Sendable {
    case invalidRequest = "INVALID_REQUEST"
    case unsupportedVersion = "UNSUPPORTED_VERSION"
    case unknownMethod = "UNKNOWN_METHOD"
    case busy = "BUSY"
    case unauthenticated = "UNAUTHENTICATED"
    case scopeDenied = "SCOPE_DENIED"
    case methodDisabled = "METHOD_DISABLED"
    case cancelled = "CANCELLED"
    case timeout = "TIMEOUT"
    case idempotencyConflict = "IDEMPOTENCY_CONFLICT"
    case internalError = "INTERNAL_ERROR"
}
