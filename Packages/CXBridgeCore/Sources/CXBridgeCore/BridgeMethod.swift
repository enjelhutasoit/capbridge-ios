import Foundation

public struct EmptyBridgeParameters: Codable, Equatable, Sendable {
    public init() {}

    public init(from decoder: any Decoder) throws {
        _ = try decoder.container(keyedBy: Key.self)
    }

    private enum Key: String, CodingKey {
        case unused
    }
}

public enum CapabilityCatalogMethod: BridgeMethod {
    public static let name = "platform.capabilities"
    public typealias Parameters = EmptyBridgeParameters

    public struct Result: Codable, Equatable, Sendable {
        public let methods: [String]

        public init(methods: [String]) {
            self.methods = methods.sorted()
        }
    }
}

public enum ReadProfileMethod: BridgeMethod {
    public static let name = "profile.read"
    public typealias Parameters = EmptyBridgeParameters

    public struct Result: Codable, Equatable, Sendable {
        public let displayName: String

        public init(displayName: String) {
            self.displayName = displayName
        }
    }
}

public enum PreparePaymentIntentMethod: BridgeMethod {
    public static let name = "paymentIntent.prepare"

    public enum Currency: String, Codable, Sendable {
        case usd = "USD"
    }

    public struct Parameters: Codable, Equatable, Sendable {
        public let amountMinor: Int
        public let currency: Currency
        public let idempotencyKey: String

        public init(amountMinor: Int, currency: Currency, idempotencyKey: String) throws {
            guard (1...999_999_999).contains(amountMinor),
                  BridgeEnvelope.isValidIdentifier(idempotencyKey) else {
                throw BridgeError.invalidRequest
            }
            self.amountMinor = amountMinor
            self.currency = currency
            self.idempotencyKey = idempotencyKey
        }

        public init(from decoder: any Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            let integer = try fields.decode(Int.self, forKey: .amountMinor)
            let decimal = try fields.decode(Decimal.self, forKey: .amountMinor)
            guard Decimal(integer) == decimal else { throw BridgeError.invalidRequest }

            try self.init(
                amountMinor: integer,
                currency: fields.decode(Currency.self, forKey: .currency),
                idempotencyKey: fields.decode(String.self, forKey: .idempotencyKey)
            )
        }
    }

    public struct Result: Codable, Equatable, Sendable {
        public enum Status: String, Codable, Sendable {
            case prepared
        }

        public let intentId: String
        public let status: Status

        public init(intentId: String) {
            self.intentId = intentId
            self.status = .prepared
        }
    }
}
