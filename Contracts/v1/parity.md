# Wire v1 parity

Each JSON file describes one exchange. Start each scenario with a fresh native document and isolated authority state. The disabled-checkout scenario reuses its document for a second call. Use the registered loyalty partner with an active profile grant unless the table specifies checkout. Checkout additionally has the payment grant. For a successful preparation, enable the method, accept native consent and seed the authority to return `intent-demo-17`. These are harness inputs. The page sends only the `request` object, serialized for its transport.

Compare decoded JSON values, ignoring object-key order and whitespace. Preserve array order, value types and field casing. `reply: null` in a fixture means the transport produces **no reply**. A host must never send that null as a wire reply. For client-projection cases, feed the captured reply to the indicated client and observe its terminal state.

## Baseline and failure vectors

| Fixture | Native setup or input | Expected observation |
|---|---|---|
| [catalog](fixtures/catalog.json) | Trusted loyalty document | The host advertises all three methods in sorted order, including payment. |
| [profile](fixtures/profile.json) | Loyalty, signed in | The page reads the synthetic display name. |
| [loyalty-denied](fixtures/loyalty-denied.json) | Loyalty requests the checkout terms | `SCOPE_DENIED` before consent. |
| [checkout-prepared](fixtures/checkout-prepared.json) | Checkout, enabled and confirmed | The authority records the intent and the page receives `prepared`. |
| [checkout-disabled](fixtures/checkout-disabled.json) | Checkout, valid grant, payment disabled | `METHOD_DISABLED`. In the same live checkout session, replay [profile](fixtures/profile.json) with its distinct callback ID. The profile still succeeds. |
| [profile-timeout](fixtures/profile-timeout.json) | Hold profile completion and advance the host clock to 5 s | One native `TIMEOUT` reply. Release the held completion and expect no second reply. |
| [unknown-method](fixtures/unknown-method.json) | Valid v1 envelope, unrecognized method | `UNKNOWN_METHOD`. |
| [missing-params](fixtures/missing-params.json) and [null-params](fixtures/null-params.json) | Usable ID, absent or null parameter object | `INVALID_REQUEST` in both cases. |
| [fractional-amount](fixtures/fractional-amount.json) | Checkout sends a fractional number of cents | `INVALID_REQUEST` before consent. |
| [invalid-callback](fixtures/invalid-callback.json) | 65 ASCII characters in the ID | Discard at ingress. With no reply, the profile promise expires locally at 6 s. |

## Version compatibility and client projection

| Fixture | Client → host | Expected observation |
|---|---|---|
| [profile](fixtures/profile.json) | 1.0.0 → 1.0.0 | The baseline client reads `displayName`. |
| [old-client-new-host](fixtures/old-client-new-host.json) | 1.0.0 → 1.1.0 | Read the same name and ignore the extra reply and result fields. The reply advertises 1.1.0. |
| [new-client-old-host](fixtures/new-client-old-host.json) | 1.1.0 → 1.0.0 | Accept the 64-character ID, ignore extra request and parameter fields, and return the baseline profile in a 1.0.0 reply. |
| [unsupported-major](fixtures/unsupported-major.json) | 2.0.0 → 1.0.0 | Echo the usable ID with `UNSUPPORTED_VERSION` and host version 1.0.0, even though the requested method is unknown. |
| [unknown-error](fixtures/unknown-error.json) | 1.0.0 ← 1.1.0 reply | Settle as a recoverable generic failure. |
| [unknown-status](fixtures/unknown-status.json) | 1.0.0 ← incompatible payment result from a 1.1.0 host | Settle as a recoverable generic failure. Never display a prepared intent for an unfamiliar status. This vector tests defensive client behavior. |

## Platform evidence

| Platform | Contract coverage | Implementation evidence |
|---|---|---|
| iOS | All vectors specified | Unverified. Codec tests can cover decoded values. WebKit integration must also exercise the actual request and reply transport. |
| Android | All vectors specified | Unverified. An Android adapter must replay the vectors independently. |

To check fixture syntax from the repository root, run the following command with Python 3. It parses every file using the standard library and stops at the first parsing error.

```sh
for f in Contracts/v1/fixtures/*.json; do python3 -m json.tool "$f" > /dev/null || exit 1; done
```
