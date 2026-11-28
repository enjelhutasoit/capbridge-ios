import Foundation

public enum BridgeIngressError: Error, Equatable, Sendable {
    /// The transport should produce no reply.
    case discard
    case rejected(callbackID: String, error: BridgeError)
}

public enum BridgeCodec {
    public static let protocolVersion = "1.0.0"
    public static let maximumMessageBytes = 16 * 1024

    public static func decode(_ message: String) throws(BridgeIngressError) -> BridgeEnvelope {
        guard message.utf8.prefix(maximumMessageBytes + 1).count <= maximumMessageBytes else {
            throw .discard
        }

        let data = Data(message.utf8)
        let decoder = JSONDecoder()
        guard let correlation = try? decoder.decode(Correlation.self, from: data),
              BridgeEnvelope.isValidIdentifier(correlation.callbackId) else {
            throw .discard
        }

        do {
            return try decoder.decode(Request.self, from: data).envelope
        } catch {
            throw .rejected(
                callbackID: correlation.callbackId,
                error: (error as? BridgeError) ?? .invalidRequest
            )
        }
    }

    public static func encode<Payload>(
        _ reply: BridgeReply<Payload>
    ) throws -> Data {
        let encoder = JSONEncoder()
        switch reply {
        case let .success(_, callbackID, _), let .failure(_, callbackID, _):
            guard BridgeEnvelope.isValidIdentifier(callbackID) else {
                throw BridgeError.invalidRequest
            }

            let data = try encoder.encode(reply)
            guard data.count > maximumMessageBytes else { return data }

            return try encoder.encode(BridgeReply<Payload>.failure(
                protocolVersion: protocolVersion,
                callbackID: callbackID,
                error: .internalError
            ))
        }
    }

    private struct Correlation: Decodable {
        let callbackId: String
    }

    private struct Request: Decodable {
        let envelope: BridgeEnvelope

        private enum Key: String, CodingKey {
            case protocolVersion, callbackId, method, params
        }

        init(from decoder: any Decoder) throws {
            let fields = try decoder.container(keyedBy: Key.self)
            let version = try fields.decode(String.self, forKey: .protocolVersion)
            let callbackID = try fields.decode(String.self, forKey: .callbackId)
            let method = try fields.decode(String.self, forKey: .method)
            _ = try fields.nestedContainer(keyedBy: Key.self, forKey: .params)

            let components = version.split(separator: ".", omittingEmptySubsequences: false)
            guard components.count == 3, components.allSatisfy(Self.isVersionComponent) else {
                throw BridgeError.invalidRequest
            }
            guard components.first == "1" else { throw BridgeError.unsupportedVersion }

            let request: BridgeRequest
            switch method {
            case CapabilityCatalogMethod.name:
                request = .capabilities(try fields.decode(CapabilityCatalogMethod.Parameters.self, forKey: .params))
            case ReadProfileMethod.name:
                request = .readProfile(try fields.decode(ReadProfileMethod.Parameters.self, forKey: .params))
            case PreparePaymentIntentMethod.name:
                let parameters = try fields.decode(PreparePaymentIntentMethod.Parameters.self, forKey: .params)
                request = .preparePaymentIntent(parameters)
            default:
                throw BridgeError.unknownMethod
            }

            envelope = BridgeEnvelope(protocolVersion: version, callbackID: callbackID, request: request)
        }

        private static func isVersionComponent(_ part: Substring) -> Bool {
            !part.isEmpty && (part.count == 1 || part.first != "0")
                && part.utf8.allSatisfy { (48...57).contains($0) }
        }
    }
}
