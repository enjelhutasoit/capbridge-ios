# Demo data inventory

The offline demo uses synthetic values throughout. These tables define the permitted fields, owners and removal points for the planned implementation.

## Partner document

| Exchange | Allowed fields |
|---|---|
| Request envelope | `protocolVersion`, `callbackId`, `method`, `params` |
| Reply envelope | `protocolVersion`, `callbackId` and exactly one of `result` or `error`. Errors expose `code`. |
| Discovery and profile | Empty parameters. Discovery returns `methods`. Profile returns only `displayName`, seeded as `Demo Member`. |
| Payment preparation | Parameters are `amountMinor`, `currency` and `idempotencyKey`. The synthetic result contains `intentId` and `status`. |

These are the fields the sample constructs or projects. The [v1 contract](../../Contracts/v1/methods.md) defines forward-compatible handling of additional fields. Keep promise entries in document memory until settlement, local timeout or teardown. Keep rendered sample values in the page only for its lifetime. Use an ephemeral web data store and keep partner payloads out of browser persistence.

## Native and authority records

| Record and permitted contents | Location and lifetime | Clearing mechanism |
|---|---|---|
| Catalog entry and document binding · partner, audience, registered asset, WebView identity and generation | Catalog in bundle, binding in native memory | Retire the binding and cancel callbacks on close, replacement or web-process termination. |
| Sign-in transaction · state, PKCE verifier, one-use code and registered redirect | Native presenter and mock authority memory, for one exchange | Consume or invalidate at completion, cancellation or expiry. |
| Grant and access credential · synthetic user, partner, audience, scopes, access token, expiry and session generation | Native session memory, through expiry or invalidation | Invalidate on logout, invalid grant or failed rotation. Fence in-flight refreshes before accepting results. |
| Rotated refresh credential | Native Keychain, keyed by user, partner and audience, using `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` | Replace on rotation. Delete the affected item on invalid grant and all signed-out session items on logout. Surface deletion failure, keep access closed and retry removal when storage is available. |
| Payment terms and consent decision | Native presenter memory for one pending operation | Release on cancellation, completion or teardown. |
| Accepted intent · synthetic user, partner, business key, normalized currency and amount, intent ID, prepared status and acceptance time | Mock authority memory, up to the 24-hour deduplication window | Expire entries after the window. Restarting the offline authority clears its in-memory ledger. Closing a page or signing out preserves the authority's prior acceptance. |
| Method configuration · revision, expiry and enabled state by method | Host-owned snapshot cache through its TTL | Replace with a newer valid revision and discard expired snapshots. Without a valid policy, payment preparation defaults to disabled. |

## Diagnostics

Use a fixed-capacity in-memory ring for session breadcrumbs. Permit only known screen and lifecycle enums, known method and outcome codes, bounded pending counts and coarse timing buckets. Evict the oldest entry at capacity and explicitly clear the ring at sign-out. Keep tokens, display names, amounts, keys, callback IDs, URLs, payloads, file paths and free-form error messages out of every sink.

Distinguish a handled bridge error, a terminated web process and an OS-delivered native crash. For the demo, retain only a diagnostic category and an allowlisted code in a bounded local memory sink. Clear the sink at sign-out or process exit. Project OS metadata before handing an event to the sink. Never persist or forward a raw crash report, stack or exception description. App cleanup covers the app's projected records. OS diagnostic retention and delivery remain platform-managed.

The [tabletop cases](threat-model.md) identify the planned tests and their observable outcomes.
