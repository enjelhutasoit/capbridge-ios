# Partner trust boundaries

**Design target for wire v1.** Loyalty and checkout load the same bundled page. A native catalog entry binds each launch to a partner, an audience and a bundled document. A shared signed-in user can have different grants for the two partners. The [method policy](../../Contracts/v1/methods.md) describes what each caller observes.

## Where authority changes hands

1. **Entry and navigation.** A catalog tap or an exact registered deep link selects a native catalog entry. Reject unknown routes before opening a page. Only the host can register a partner or choose its audience and resource. Serve the bundled document with access limited to its resource directory. Remote partner distribution would require a separate enrollment and publication policy.
2. **Document and ingress.** Bind a fresh generation to the WebView and its committed, registered document. Accept messages only from that WebView's main frame while the generation is live. The same file URL can serve both partners. Ignore identity and scope claims in page data. Apply the RFC's size, correlation and envelope checks before dispatch.
3. **Grant and consent.** Resolve the signed-in user, partner and audience from native state. Check the grant and method policy before presenting payment terms. Bind native confirmation to the user, partner, generation, amount, currency and business key. After confirmation, recheck the live context, grant and gate immediately before submission. The authority independently checks the grant and deduplicates accepted terms.
4. **Sign-in and revocation.** Native code owns authorization state, code exchange, token rotation and revocation. The offline presenter and authority use synthetic credentials. A production presenter uses an external user-agent. On logout, invalidate the session generation before clearing credentials and attempting remote revocation. A late refresh cannot restore the session. [Native-app authorization guidance](https://www.rfc-editor.org/rfc/rfc8252.html)
5. **Reply and retirement.** Key pending calls by document generation and callback ID. Retire the generation on navigation replacement, close or web-process termination. Cancel pending work, detach the handler and deliver only to the still-live originating document. An accepted intent can outlive a lost reply. Retry with the same business key to retrieve its recorded result.

## Tabletop review

The outcomes below are acceptance criteria. Each check names the card that will supply executable evidence.

| Case | Decision and observable outcome | Planned executable check |
|---|---|---|
| Profile access | A live loyalty document with its own active profile grant receives only the synthetic display name. Missing sign-in yields `UNAUTHENTICATED`. A checkout grant presented in the loyalty context yields `SCOPE_DENIED` and discloses no profile. | C11 ScopePolicyTests exercises user, partner and audience mismatch. C17 WebKitRoundTripTests verifies the projected reply. |
| Payment consent | Loyalty receives `SCOPE_DENIED` before any prompt. Checkout sees native terms. Dismissal yields `CANCELLED`. If payment is disabled during consent, return `METHOD_DISABLED` before creating an intent. A subsequent profile call still succeeds. | C17 AuthorityContractTests covers cancellation and intent counts. C14 MethodGateTests checks policy changes. C19 CheckoutContainmentUITests covers the surviving profile call. |
| Logout during refresh | Hold a refresh, log out, then release a successful response. Discard the stale credentials. The vault stays empty after successful deletion, and the next scoped call requires sign-in even if remote revocation is unavailable. | C10 RefreshLifecycleTests gates the authority response and inspects vault writes. C11 ScopePolicyTests expects `UNAUTHENTICATED` for the next scoped call. |
| Document replacement | Admit a call, replace its document, then complete the old call while the new page is using the same callback ID. The old reservation is gone. Neither its result nor its error reaches the replacement page. A subframe never receives a correlated reply. | C07 CallbackRegistryTests checks reservations, C08 MessageContextTests checks frames, and C17 WebKitRoundTripTests checks delivery across navigation. |

The [data inventory](data-inventory.md) covers retention, erasure and diagnostic projection. C12 RedactionTests and C13 DiagnosticProjectionTests will check the allowlists. C21 records locked-device observations separately.
