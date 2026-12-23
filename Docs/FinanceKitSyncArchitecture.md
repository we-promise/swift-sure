# FinanceKit device publisher architecture

## Decision

FinanceKit is an on-device publisher into Sure, not a conventional provider that
Sure can poll. Sure's `Provider::FinancekitAdapter` should own canonical account
and transaction import behavior after an upload is accepted. A separate device
publisher boundary owns Wallet permission, source collection, Apple history
tokens, background delivery, bounded uploads, receipts, and device lifecycle.

This design incorporates the review of
[Sure PR 3529](https://github.com/we-promise/sure/pull/3529) and the requirements
in [Sure issue 3485](https://github.com/we-promise/sure/issues/3485). PR 3529's
family scoping, whole-payload validation, exact money/sign rules, explicit
mapping, identity-only import, pending-to-booked handling, tombstones, and
conservative disconnect behavior should remain. Its foreground-only transport,
decorative history metadata, enrollment-scoped source identity, and absence of
replacement, conflict, and background-delivery workflows should not become the
shipping contract.

The Apple client does not call PR 3529's draft sync endpoint. It speaks the
revised publisher contract (protocol 2), which merged into Sure with PR #3633
and is held as a supplemental pin in `SureContractBaseline.md`. It never falls
back to generic account or transaction mutation APIs.

## Product boundaries

Local Wallet access and remote upload are separate decisions:

- FinanceKit authorization continues to power the free on-device Wallet preview
  without a Sure login, trial, or subscription.
- Upload requires a verified Sure connection, access to that destination,
  supported publisher capability, an explicit set of mapped accounts, and a
  separate consent screen. Consent must explain that selected Wallet account,
  balance, merchant, and transaction data becomes visible to the user's Sure
  family and may reach enrichment destinations configured on that Sure instance.
- A Sure logout disables background delivery, removes the scoped publisher
  credential and protected outbox. Authorized local Wallet accounts remain
  accessible independently of the Sure session. It does not claim to delete records already
  accepted by Sure.
- For private servers entitlement loss disables delivery and the final HTTP gate. It preserves the
  publisher configuration and unacknowledged outbox so verified access can
  resume without changing source identity.
- Wallet revocation stops collection. Missing accounts, a narrower authorization
  window, or an incomplete snapshot never implies deletion from Sure.

No financial record, account identifier, merchant, server URL, credential, or
free-form error is sent to PostHog or written to diagnostics.

### Sharing and withdrawal

Setup and More → Accounts → Wallet sync use the same review. It shows the full
server address, each eligible account, family visibility, potential processing
by the server's enrichment providers, and the request for hourly delivery on
supported devices. iOS controls the schedule. Selection starts empty, including
after an earlier Apple grant. Cancel leaves local access alone and sends nothing.

The [public demo decision](PurchaseAccessPlan.md) keeps the demo free. Sharing
there requires a warning that other demo visitors may see the data and a
specific **Share with the public demo** action. An earlier review without that
warning cannot enable a demo publisher, even with a subscription. The extra
acknowledgment stays in protected local state. The server consent format is unchanged.

Only “Share selected accounts” authorizes the current connection and up to 20
selected source IDs. The device checks the live selection before enrollment,
each mapping and activation. It saves its own approval in protected publisher
state. Both processes check the destination and exact source IDs before reading
Wallet or draining a pending batch. A previous switch, an older publisher or a
server reply alone cannot authorize sharing. To change accounts, stop the old
publisher and review the new selection.

Accounts reads local publisher state even offline, after subscription expiry
and with Wallet turned off. **Stop Wallet sync** revokes delivery on the device
first and cancels enrollment. It preserves imported records on Sure. If the
server is unreachable, **Retry disconnect** remains available after relaunch.
Restoring access never re-enables that publisher.

## Publisher and lineage model

The server creates a durable account lineage for every explicit create/link
decision. A device binding contains both the FinanceKit-local account UUID and
the server lineage UUID. Ledger identity must use the lineage plus the source
transaction identity and retain aliases/tombstones across ordinary disconnect
and re-enrollment; it must not depend on an enrollment or mapping row ID.

FinanceKit UUIDs are device-local. A second or replacement device is a new
publisher and may not assert continuity merely because names, amounts, or dates
look similar. Replacement must:

1. fence the previous publishing generation;
2. retain canonical lineage and prior source identities;
3. ask the user to confirm each account binding;
4. prove stable source IDs where available; and
5. create reviewable reconciliation work when account or transaction UUIDs
   change.

Only one active publisher may write a canonical lineage initially. Conflicts
remain visible through a typed API and UI until resolved; the client does not
silently claim manual, CSV, SimpleFIN, Plaid, or another device's entries.

## Stream protocol

Enrollment happens in the foreground with the normal gated Sure transport. The
server returns a same-origin upload URL, publisher ID, generation, stream ID,
record and byte limits, durable account bindings, and a revocable credential restricted to
that publisher and upload operation. The extension receives no API key, OAuth
access token, or refresh token. The upload URL is accepted only when it is HTTPS,
has the authenticated server's origin, stays below the configured base path, and
contains no user info, query, or fragment. Upload sessions reject redirects.

Credential renewal and repair acquire the same cross-process lock as the sync
engine before contacting the control plane. The lock remains held until the
returned credential and configuration are installed. Uploaders read credentials
only after acquiring that lock. Renewal preserves the checkpoint, sequence,
digest chain, and exact pending capture; only explicit repair resets a stream.
The foreground runner handles `publisher_unauthorized` with at most one renewal
and replay per pass. It never substitutes an OAuth token or creates a replacement
connection to recover a batch authentication failure.

Each immutable batch binds:

- protocol version, connection, publisher, generation, and stream;
- random batch and capture IDs;
- positive sequence and the exact previous payload digest;
- chunk index/count, snapshot or delta mode, capture time, and selected scope;
- typed account, balance, transaction, unavailable-account, and transaction
  tombstone events.

The planner uses one JSON encoder and one UTC formatter per capture.
It writes three fractional digits when it measures events and when it
encodes each batch. The digest covers the exact bytes that the planner saves.

The extension posts the exact persisted bytes with a batch idempotency key and
SHA-256 digest. A receipt is valid only when it binds the same connection,
publisher, generation, stream, batch, sequence, and digest. `accepted` means the
server has durably stored the entire bounded batch and can finish without another
phone wake. `processing` and `applied` also acknowledge custody. A `failed`
receipt blocks the stream for explicit repair.

The server may receive retries or future sequences, but applies only a contiguous
stream. Reusing an identity or sequence with different bytes is a conflict.
Canonical source changes and the applied receipt commit atomically, followed by
recoverable normal Sure recalculation, rules, transfers, and enrichment work.
Health reports source observation, durable acceptance, canonical application,
and downstream completion separately.

## History tokens, chunks, and repair

FinanceKit account history is global; balance and transaction histories have an
opaque token per selected source account. Tokens remain encoded only in the App
Group state file and are never uploaded.

The collector keeps the last update for each source ID. It sorts the
positions of those records by UUID before it builds the events.
This preserves the order of the UUID strings without formatting them.

Collection writes all chunks and the candidate next checkpoint to the protected
outbox before network access. More than the server record limit is split into
ordered batches. The checkpoint advances only after every chunk receives a valid
durable receipt. An interrupted or ambiguous request retries the same bytes,
batch ID, sequence, and digest. This covers lost responses without duplicating
ledger transactions or creating sequence gaps.

An invalid Apple token marks the stream as requiring repair. The client does not
clear it and continue under the same stream. Foreground repair negotiates a new
stream/generation and a full snapshot. Snapshot completion describes coverage;
it never authorizes deletion. Explicit FinanceKit transaction deletions are the
only automatic retraction requests, and protected Sure entries remain conflicts
for review.

## Financial fidelity

The source event vocabulary keeps exact unsigned decimal magnitudes and a
separate credit/debit direction. The server normalizes Sure's sign once. Values
outside the published precision fail instead of rounding. Balance events preserve
every observed booked/available value, its source ID and observation time.
Transaction events preserve transacted and posted times, status, type, merchant,
original and display descriptions, merchant category code, foreign amount, and
exchange rate. The device performs no authoritative FX conversion.

Pending, authorized, booked, rejected, and memo states remain distinct.
Same-source-ID transitions update the same source identity. Different IDs are
not joined by amount/date heuristics. A pending replacement that cannot be proven
becomes server review work.

## Triggers

`FinanceKitSyncRunner` assembles the publishing stack and runs one pass. Two
triggers call it, and nothing else about the stack differs between them:

- the foreground trigger, `run(changedTypes:)`, which returns the outcome and
  throws so the settings surface can say what happened. It is called by **Sync
  now** and, debounced, when the scene becomes active. An empty `changedTypes`
  is the supported request to collect everything since the checkpoint.
- the background trigger, `runQuietly(changedTypes:)`, which swallows both, so
  the extension never logs credentials, payloads, account identifiers, or
  financial data.

The foreground trigger requires FinanceKit availability and the
`com.apple.developer.financekit` entitlement. This app supports iOS 18 or later;
eligible accounts and regions are determined by FinanceKit at runtime. The
foreground path does not require the separate background-delivery entitlement.
The background-delivery extension is `@available(iOS 26.0, *)` and uses its own
App ID. FinanceKit is assigned to both App IDs. Signing and physical-device
delivery have not been verified.

A capture the server has accepted but not yet imported is reported as
`FinanceKitSyncError.importPending`, distinct from `invalidReceipt`. The pending
capture and the FinanceKit checkpoint are deliberately retained, so the next
pass resumes the receipt poll rather than re-collecting. The foreground poll
stops after about thirty seconds, because a spinner is not the place to wait out
an import that resumes by itself.

## iOS background execution and storage

The iOS 26 background-delivery extension subscribes to account, balance, and
transaction changes hourly. The frequency is a system request, not a freshness
promise. Every wake checks the reviewed destination, the current Apple grant
and that Wallet still shares all selected accounts. The uploader rechecks
permission before each batch and receipt request, including retained batches.
Private servers require a verified StoreKit entitlement. Both demo and private
requests pass through `BackendAccessGate` and `SubscriptionHTTPDataTransport`.

App and extension share only:

- a revocable publisher token in a device-only shared Keychain access group;
- configuration, Apple history tokens, and unacknowledged immutable batch bytes
  in an App Group file protected until first device unlock;
- a persistent App Group revocation marker written synchronously on logout and
  checked before credential access and every upload; and
- a cross-process file lock preventing the app and extension from advancing the
  same stream concurrently.

The file is excluded from backup and removed after acknowledgment or explicit
disconnect. Direct extension requests use an ephemeral URL session with no cache,
cookies, or redirects. A network failure leaves the checkpoint and exact outbox
unchanged for a later FinanceKit delivery. Returning from the extension callback
does not imply an upload succeeded.

## Activation gates

Before exposing enrollment UI or installing a production publisher
configuration:

1. merge the revised backend provider, inbox worker, conflict API, schemas,
   fixtures, and OpenAPI document, then update the pinned Sure revision;
2. implement the foreground capability, enrollment, mapping, replacement,
   repair, receipt, conflict-resolution, and disconnect clients against that
   exact contract;
3. verify scoped credential revocation and same-origin redirect rejection on a
   disposable HTTPS instance;
4. exercise more than 500 records, lost/repeated/reordered chunks, pending to
   booked, rejected/corrected/deleted records, stale balances, invalid tokens,
   authorization removal, entitlement expiry, disconnect/reconnect, device
   replacement, transfers, and concurrent family operations; and
5. test locked-device delivery, extension termination, offline recovery, and
   a no-app-open import on an eligible physical iPhone.

The current slice implements the App Group/Keychain boundary, StoreKit and
transport gates, exact outbox/receipt state machine, chunking, checkpoint
custody, history collector, source fidelity, lifecycle suspension, cleanup, and
the foreground trigger. It intentionally has no default publisher configuration
until those activation gates are met. This change also adds the iOS 26
background-delivery extension target. The FinanceKit capability is assigned to
both the app and extension App IDs. The target's signing, archive, and detached
physical-device delivery have not been verified; its iOS 26.0 deployment target
does not constrain the foreground path. The extension adds a trigger and
nothing else: `didReceiveData(for:)` calls the same `FinanceKitSyncRunner`.

## Experimental control plane

With `FINANCEKIT_ENABLED`, Accounts exposes enrollment, selected-account mapping,
activation, **Sync now**, health, conflict repair, renewal and disconnect. New
uploads require access to the destination. Stop works independently. The server's
accepted and imported timestamps are separate. The client keeps the Apple history
checkpoint and durable capture until Sure reports the final batch `applied`.
The server quarantines a replacement device's ambiguous transaction identities
as `replacement_identity` conflicts for review.

Remote publishing remains a device-only preview. The app and extension check
the same build status as Developer settings. Debug builds and verified
non-production installs (including TestFlight) can publish. Production and
unverified builds keep Stop and local access, with publishing disabled. Keep
this restriction until signing, physical-device delivery, Sure preview access
and explicit family-data consent have been verified.


### Wallet retry during setup

A temporary sync failure during setup can leave the other imported records available.
“Retry Wallet sync” uses the existing consent and selected accounts.
Setup records the selected account IDs and the verified session ID when the person agrees to share.
Fresh enrollment uses current balances for those IDs only.
If an account disappears or the session changes, setup blocks the upload.
Before logout or credential replacement, the app blocks new enrollments and cancels the current one.
It waits for enrollment to stop before it changes the credentials.
If the replacement fails, the original session keeps its consent. A new session requires new consent.
The app compares the saved consent owner with the current connection ID at launch.
An old device flag or a publisher without that match cannot grant consent.
On a mismatch, the app blocks background delivery and skips publisher health requests.
If rollback fails before publisher installation, the app saves the connection ID and original server URL in the disconnect queue.
A successful enrollment cleanup removes that target. Session replacement retains unresolved targets for the next disconnect attempt.
Enrollment reuses the configured publisher. The sync service still owns the checkpoint and pending batches.
Setup uses the upload result to distinguish a busy publisher from a batch that Sure still needs to import.
A successful health read alone cannot complete the Wallet row.
A later successful sync for that publisher completes the pending row, even if setup stays open.
The publisher processes any retained capture first. Repair and session changes invalidate the previous result.
Setup hides retry during consent withdrawal or when the publisher needs repair.

### Retrying disconnection after logout

Local revocation and credential removal happen before the remote disconnect. The
publisher state is replaced atomically with only pending connection IDs and their
original server URLs; consent, account mappings, checkpoint tokens, and queued
financial payloads are removed. Failed or interrupted disconnects remain retryable
by the lifecycle's next disconnect attempt, including after relaunch. Only a
successful remote response removes a target. The deferred DELETE is bound to its
original server at the transport boundary, including authorization-recovery retries.
New enrollment and repair preserve older cleanup targets without re-enabling them.
Retry still requires valid user authentication and backend access; no credentials
are retained to perform cleanup while signed out.
