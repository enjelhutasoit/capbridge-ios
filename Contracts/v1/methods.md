# Partner bridge v1 methods

The native host binds each document to an enrolled partner before accepting calls. The three methods below describe what a partner page can send and observe. The [parity vectors](parity.md) include the native conditions for replaying each exchange.

| Method | Required parameters | Successful result | When it can succeed |
|---|---|---|---|
| `platform.capabilities` | Empty object | `methods`, an array of case-sensitive method names in lexicographic order | An enrolled document is active. Discovery lists implemented methods even when a grant or configuration would block a call. Clients can skip unfamiliar catalog entries. |
| `profile.read` | Empty object | `displayName`, a string. The sample returns `"Demo Member"`. | The signed-in user's grant covers this partner, audience and `profile:read`. |
| `paymentIntent.prepare` | `amountMinor`, `currency`, `idempotencyKey` | `intentId`, an opaque string, and `status`, the string `"prepared"` | The grant covers `payments:prepare`, the method is enabled, the user confirms the terms in native UI and the authority accepts them. Preparing an intent moves no money. |

Send USD cents as a JSON integer from 1 through 999999999 inclusive. Encode USD 12.50 as `{"amountMinor":1250,"currency":"USD"}`. Validate the numeric value exactly. A fractional cent, a numeric string, a Boolean or an out-of-range value gives `INVALID_REQUEST`. The sample accepts only the case-sensitive currency code `USD`.

For an approved retry, use a fresh callback ID and the same business key. Within 24 hours, the authority returns the previously recorded intent for the same user, partner, key and terms. Changing the amount under that key returns `IDEMPOTENCY_CONFLICT`.

## Native authorization by method

The host resolves a catalog tap or a registered deep link to a bundled main document and its native partner registration. The trusted entry point for loyalty is its catalog entry. Checkout also supports its registered deep link. At either entry, the host checks the active WebView, main frame and document generation before accepting any call. An untrusted or retired document receives no wire reply.

| Method | Partner audience and scope | Native consent | Correlated failure |
|---|---|---|---|
| `platform.capabilities` | Any live enrolled document. No user grant or audience-specific scope required. | None | A native deadline yields `TIMEOUT`. Discovery grants no access to listed methods. |
| `profile.read` | Current user's grant for the launched partner and its registered audience, with `profile:read`. | No per-call prompt | Missing or expired sign-in yields `UNAUTHENTICATED`. Wrong partner, audience or scope yields `SCOPE_DENIED`. |
| `paymentIntent.prepare` | Current user's grant for the launched partner and its registered audience, with `payments:prepare`. Only checkout has this grant in the sample. | Confirm these terms in native UI on each preparation request. | Check sign-in and grant first. Then a disabled method yields `METHOD_DISABLED`, dismissal yields `CANCELLED`, and changed terms under an accepted key yield `IDEMPOTENCY_CONFLICT`. |

The [trust model](../../docs/security/threat-model.md) covers changes during consent, refresh and navigation. The [data inventory](../../docs/security/data-inventory.md) defines what each boundary may retain.

## Reading envelopes

- Send a JSON object with `protocolVersion`, `callbackId`, `method` and `params`. Replies carry the host's wire version, the original callback ID and exactly one object named `result` or `error`. The test harness unwraps each fixture. It sends the value of `request` and compares the response with `reply`. A null expected reply represents transport silence.
- Use a stable SemVer triple for the wire version. A v1 host accepts compatible later v1 minor and patch requests. For a well-formed unsupported major, reply `UNSUPPORTED_VERSION` before method lookup. A caller needing a new method discovers it first. SDK release numbers have a separate lifecycle.
- Require 1–64 ASCII characters from `A–Z`, `a–z`, `0–9`, `_` or `-` for both `callbackId` and `idempotencyKey`. At ingress, silently discard a missing, null, malformed or duplicate active callback ID. An invalid business key in a correlated payment call receives `INVALID_REQUEST`.
- Once correlation succeeds, a missing, null or wrongly typed required request field gives `INVALID_REQUEST`. Send `{}` for methods without parameters. Receivers ignore unrecognized optional object members, including ones with null values. An extra member cannot override native identity, grants, consent or method configuration.
- Compare method names and enum values exactly. An unknown method gives `UNKNOWN_METHOD`. An unsupported input enum such as an unfamiliar currency gives `INVALID_REQUEST`. A client that encounters a malformed success or an unfamiliar payment status exposes a recoverable generic failure and must not report successful preparation.
- A client receiving an unfamiliar string in `error.code` settles the call as a recoverable generic failure. The fallback is local to the client. The code in the wire example stays unchanged. A retry is an explicit action and payment retries retain the original business key.

## Who settles a timeout?

| Method | Native deadline from admission | Partner promise deadline from sending |
|---|---:|---:|
| Discovery and profile | 5 s | 6 s |
| Payment preparation, including consent | 60 s | 65 s |

Use a monotonic clock. If the native deadline wins, the host retires the pending entry and sends `TIMEOUT` to the live originating document. If no reply arrives, the partner client settles locally with `TIMEOUT` and ignores late delivery. A timeout leaves the authority's acceptance of an intent unknown to the caller. Document replacement retires the old generation and prevents delivery to the new page.

The [bridge RFC](../../docs/rfcs/0001-partner-bridge.md) specifies the full error catalog, message size limits, outstanding-call limit and teardown behavior.
