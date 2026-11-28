import Foundation
import XCTest
@testable import CXBridgeCore

final class BridgeCodecTests: XCTestCase {
    func testDecodesPublishedRequests() throws {
        let catalog = try decodeFixture("catalog")
        XCTAssertEqual(catalog.request, .capabilities(.init()))

        let profile = try decodeFixture("new-client-old-host")
        XCTAssertEqual(profile.protocolVersion, "1.1.0")
        XCTAssertEqual(profile.callbackID.utf8.count, 64)
        XCTAssertEqual(profile.request, .readProfile(.init()))

        let payment = try decodeFixture("checkout-prepared")
        let terms = try PreparePaymentIntentMethod.Parameters(
            amountMinor: 1_250, currency: .usd, idempotencyKey: "order-17"
        )
        XCTAssertEqual(payment.request, .preparePaymentIntent(terms))
    }

    func testRejectsPublishedFailuresWithOriginalID() throws {
        let examples: [(String, BridgeError)] = [
            ("missing-params", .invalidRequest),
            ("null-params", .invalidRequest),
            ("fractional-amount", .invalidRequest),
            ("unsupported-major", .unsupportedVersion),
            ("unknown-method", .unknownMethod)
        ]

        for (name, expected) in examples {
            let fixture = try fixture(named: name)
            let callbackID = try XCTUnwrap(fixture.request["callbackId"] as? String)
            XCTAssertThrowsError(try BridgeCodec.decode(fixture.message), name) { error in
                XCTAssertEqual(error as? BridgeIngressError, .rejected(callbackID: callbackID, error: expected))
            }
        }
    }

    func testIgnoresUncorrelatableMessages() throws {
        let invalid = try fixture(named: "invalid-callback")
        let messages = [
            invalid.message, "[]", "{", "{}",
            #"{"callbackId":"café"}"#, #"{"callbackId":null}"#,
            #"{"callbackId":1}"#
        ]
        for message in messages {
            XCTAssertThrowsError(try BridgeCodec.decode(message)) { error in
                XCTAssertEqual(error as? BridgeIngressError, .discard)
            }
        }
    }

    func testRejectsWrongTypesAndMalformedVersions() {
        let fields = [
            #""protocolVersion":1,"method":"profile.read","params":{}"#,
            #""protocolVersion":"1.0.0","method":"profile.read","params":[]"#,
            #""protocolVersion":"1.0.0","method":null,"params":{}"#,
            #""protocolVersion":"01.0.0","method":"profile.read","params":{}"#,
            #""protocolVersion":"1.0.0-beta","method":"profile.read","params":{}"#
        ]
        for field in fields {
            let message = "{\"callbackId\":\"bad-request\",\(field)}"
            XCTAssertThrowsError(try BridgeCodec.decode(message)) { error in
                XCTAssertEqual(
                    error as? BridgeIngressError,
                    .rejected(callbackID: "bad-request", error: .invalidRequest)
                )
            }
        }
    }

    func testRejectsInvalidPaymentParameters() {
        let amounts = ["true", "\"1250\"", "0", "1000000000", "1250.00000000000001"]
        let params = amounts.map { amount in
            "{\"amountMinor\":\(amount),\"currency\":\"USD\",\"idempotencyKey\":\"order-17\"}"
        } + [
            #"{"amountMinor":1,"currency":"usd","idempotencyKey":"order-17"}"#,
            #"{"amountMinor":1,"currency":"USD","idempotencyKey":"a b"}"#
        ]
        for value in params {
            let message = """
            {"protocolVersion":"1.0.0","callbackId":"payment","method":"paymentIntent.prepare","params":\(value)}
            """
            XCTAssertThrowsError(try BridgeCodec.decode(message)) { error in
                XCTAssertEqual(
                    error as? BridgeIngressError,
                    .rejected(callbackID: "payment", error: .invalidRequest)
                )
            }
        }
    }

    func testChecksUTF8ByteBudgetBeforeDecoding() throws {
        let base = #"{"protocolVersion":"1.0.0","callbackId":"size","method":"profile.read","params":{}}"#
        let atLimit = base + String(repeating: " ", count: BridgeCodec.maximumMessageBytes - base.utf8.count)
        XCTAssertEqual(try BridgeCodec.decode(atLimit).callbackID, "size")
        let multibyteText = String(repeating: "é", count: BridgeCodec.maximumMessageBytes / 2)
        let oversized = String(base.dropLast()) + ",\"optional\":\"\(multibyteText)\"}"
        XCTAssertLessThan(oversized.count, BridgeCodec.maximumMessageBytes)
        XCTAssertGreaterThan(oversized.utf8.count, BridgeCodec.maximumMessageBytes)
        XCTAssertThrowsError(try BridgeCodec.decode(oversized)) { error in
            XCTAssertEqual(error as? BridgeIngressError, .discard)
        }
    }

    func testRoundTripsPublishedRepliesAsJSONValues() throws {
        let profile = try fixture(named: "profile")
        let denied = try fixture(named: "loyalty-denied")
        let prepared = try fixture(named: "checkout-prepared")
        try assertRoundTrip(profile.reply, as: ReadProfileMethod.Result.self)
        try assertRoundTrip(denied.reply, as: PreparePaymentIntentMethod.Result.self)
        try assertRoundTrip(prepared.reply, as: PreparePaymentIntentMethod.Result.self)
    }

    func testRejectsUnknownCodesAndStatusesAndAmbiguousReplies() throws {
        typealias Reply = BridgeReply<PreparePaymentIntentMethod.Result>
        let decoder = JSONDecoder()
        for name in ["unknown-error", "unknown-status"] {
            let data = try JSONSerialization.data(withJSONObject: fixture(named: name).reply)
            XCTAssertThrowsError(try decoder.decode(Reply.self, from: data), name)
        }
        let ambiguous = #"{"protocolVersion":"1.0.0","callbackId":"id","result":{"intentId":"test","status":"prepared"},"error":null}"#
        XCTAssertThrowsError(try decoder.decode(Reply.self, from: Data(ambiguous.utf8)))
    }

    func testOlderClientCanReadExtendedProfileReply() throws {
        typealias Reply = BridgeReply<ReadProfileMethod.Result>
        let data = try JSONSerialization.data(withJSONObject: fixture(named: "old-client-new-host").reply)
        guard case let .success(version, _, profile) = try JSONDecoder().decode(Reply.self, from: data) else {
            return XCTFail("Expected a profile reply")
        }
        XCTAssertEqual(version, "1.1.0")
        XCTAssertEqual(profile.displayName, "Demo Member")
    }

    func testOversizedReplyBecomesCorrelatedInternalError() throws {
        typealias Reply = BridgeReply<ReadProfileMethod.Result>
        let data = try BridgeCodec.encode(Reply.success(
            protocolVersion: BridgeCodec.protocolVersion,
            callbackID: "big-reply",
            result: .init(displayName: String(repeating: "é", count: BridgeCodec.maximumMessageBytes))
        ))
        guard case let .failure(version, callbackID, error) = try JSONDecoder().decode(Reply.self, from: data) else {
            return XCTFail("Expected a bounded error reply")
        }
        XCTAssertEqual(version, BridgeCodec.protocolVersion)
        XCTAssertEqual(callbackID, "big-reply")
        XCTAssertEqual(error, .internalError)
        XCTAssertLessThan(data.count, BridgeCodec.maximumMessageBytes)
    }

    private func decodeFixture(_ name: String) throws -> BridgeEnvelope {
        try BridgeCodec.decode(fixture(named: name).message)
    }

    private func fixture(named name: String) throws -> Fixture {
        let file = URL(fileURLWithPath: #filePath)
        let root = (0..<5).reduce(file) { path, _ in path.deletingLastPathComponent() }
        let fixturePath = root.appendingPathComponent("Contracts/v1/fixtures/\(name).json")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: fixturePath))
        let fixture = try XCTUnwrap(object as? [String: Any])
        let request = try XCTUnwrap(fixture["request"] as? [String: Any])
        let message = try JSONSerialization.data(withJSONObject: request)
        return Fixture(
            request: request,
            message: String(decoding: message, as: UTF8.self),
            reply: try XCTUnwrap(fixture["reply"])
        )
    }

    private func assertRoundTrip<Payload: Codable & Sendable>(
        _ fixture: Any, as _: Payload.Type
    ) throws {
        let source = try JSONSerialization.data(withJSONObject: fixture, options: .sortedKeys)
        let decoded = try JSONDecoder().decode(BridgeReply<Payload>.self, from: source)
        let encoded = try BridgeCodec.encode(decoded)
        let object = try JSONSerialization.jsonObject(with: encoded)
        XCTAssertEqual(try JSONSerialization.data(withJSONObject: object, options: .sortedKeys), source)
    }

    private struct Fixture {
        let request: [String: Any]
        let message: String
        let reply: Any
    }
}
