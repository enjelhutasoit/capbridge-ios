public struct BridgeEnvelope: Equatable, Sendable {
    public let protocolVersion: String
    public let callbackID: String
    public let request: BridgeRequest

    static func isValidIdentifier(_ value: String) -> Bool {
        (1...64).contains(value.utf8.count) && value.utf8.allSatisfy { byte in
            switch byte {
            case 45, 48...57, 65...90, 95, 97...122: true
            default: false
            }
        }
    }
}

public enum BridgeRequest: Equatable, Sendable {
    case capabilities(CapabilityCatalogMethod.Parameters)
    case readProfile(ReadProfileMethod.Parameters)
    case preparePaymentIntent(PreparePaymentIntentMethod.Parameters)
}

public enum BridgeReply<Payload: Codable & Sendable>: Codable, Sendable {
    case success(protocolVersion: String, callbackID: String, result: Payload)
    case failure(protocolVersion: String, callbackID: String, error: BridgeError)

    private enum Key: String, CodingKey {
        case protocolVersion, result, error
        case callbackID = "callbackId"
    }

    private struct WireError: Codable {
        let code: BridgeError
    }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: Key.self)
        let version = try fields.decode(String.self, forKey: .protocolVersion)
        let callbackID = try fields.decode(String.self, forKey: .callbackID)

        switch (fields.contains(.result), fields.contains(.error)) {
        case (true, false):
            self = .success(
                protocolVersion: version,
                callbackID: callbackID,
                result: try fields.decode(Payload.self, forKey: .result)
            )
        case (false, true):
            self = .failure(
                protocolVersion: version,
                callbackID: callbackID,
                error: try fields.decode(WireError.self, forKey: .error).code
            )
        default:
            throw BridgeError.invalidRequest
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: Key.self)
        switch self {
        case let .success(version, callbackID, result):
            try fields.encode(version, forKey: .protocolVersion)
            try fields.encode(callbackID, forKey: .callbackID)
            try fields.encode(result, forKey: .result)
        case let .failure(version, callbackID, error):
            try fields.encode(version, forKey: .protocolVersion)
            try fields.encode(callbackID, forKey: .callbackID)
            try fields.encode(WireError(code: error), forKey: .error)
        }
    }
}
