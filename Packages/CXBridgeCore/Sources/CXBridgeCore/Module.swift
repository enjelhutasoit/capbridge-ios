/// A method in the partner bridge contract.
public protocol BridgeMethod {
    associatedtype Parameters: Codable & Sendable
    associatedtype Result: Codable & Sendable

    static var name: String { get }
}
