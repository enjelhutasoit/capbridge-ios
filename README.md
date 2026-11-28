# capbridge-ios

An iOS SDK design for hosting partner miniapps and controlling which native features each partner can use.

In the sample design, a loyalty miniapp can read a synthetic display name. A checkout miniapp can also ask the host to prepare a payment intent. The host owns sign-in, permissions and the confirmation screen. Preparing an intent moves no money.

## Start here

The first RFC proposes the JavaScript-to-native protocol. It includes copyable request and reply examples for all three methods, the order of authorization checks, and what happens to a pending callback when its page closes. The SDK and runnable samples are planned in subsequent changes.

[Read the partner bridge contract](docs/rfcs/0001-partner-bridge.md)

## Planned components

| Component | Responsibility |
|---|---|
| `CXBridgeCore` | Decode versioned messages, dispatch typed operations and settle callbacks |
| `CXAuthAndScopeKit` | Manage native sessions, store refresh credentials and evaluate partner grants |
| `CXTelemetryAndStability` | Record redacted diagnostics and gate individual methods during an incident |
| `HostSuperAppDemo` and `PartnerMiniAppSample` | Exercise native entry, partner permissions and checkout with a bundled page and a mock authority |

[MIT license](LICENSE)
