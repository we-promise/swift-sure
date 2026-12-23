# Architecture

## Where the data comes from

The app has three data paths. This document covers the first.

| Path | What it is | Document |
| --- | --- | --- |
| Sure server | Accounts, transactions, budgets, insights and chat read from a connected Sure server and cached on the device. | This one |
| Wallet on the device | Wallet accounts and transactions read through FinanceKit and kept in the local ledger. Free, and independent of any Sure session. | [LocalLedger.md](LocalLedger.md) |
| Wallet to Sure | The device publisher that uploads Wallet records to a connected Sure server, with separate consent. | [FinanceKitSyncArchitecture.md](FinanceKitSyncArchitecture.md) |

## Sure server data

For a connected session, Sure is the system of record. The client presents
server resources and maintains a private local cache. The client waits for
Sure to confirm each financial write. See the
[contract baseline](SureContractBaseline.md) for the supported operations
and [insight acknowledgment](InsightAcknowledgment.md) for dismissals.

The only on-device aggregation is the separately labeled Wallet local preview,
available before the first Sure connection and after explicit logout.
Authorized local accounts remain visible alongside Sure accounts regardless of
connection state. Wallet records reach Sure as source transactions;
aggregation stays on the server.

SureKit gives the app and the Wallet publisher one timestamp decoder.
It uses `Date.ISO8601FormatStyle` for UTC timestamps with whole seconds or
three fractional digits. It keeps the original millisecond precision.
Other forms, such as time zone offsets, use `ISO8601DateFormatter`.
Calendar dates still use `LocalDate`.

## Sessions and access

`SureConnection` owns connection-screen drafts and user intents. It uses the
`ConnectionAuthenticating` seam. `AuthenticationCoordinator` owns bounded,
cancellable attempts; `CommittedConnection` owns verified identity transitions,
credential replacement, rollback, and logout. API-key, OAuth, and mobile SSO
adapters keep their distinct wire contracts while sharing commit and cleanup.
Refresh rotation retains the persisted connection ID. A fresh login gets a new
ID, even for another user on the same server. Legacy sessions derive the previous
cache namespace once, then persist it through subsequent rotations.

When the server address changes, `SureConnection` cancels pending authentication and clears sign-in and account drafts.
Equivalent HTTPS addresses keep the drafts. Invalid edits clear them.
Different UTF-8 encodings of the same visible path can select different servers, so the app clears drafts when the encoded path changes.
The saved session stays intact until another connection succeeds or the person logs out.
Setup counts a sign-in only when the session generation changes and the verified server matches the submitted address.
Cancellation can restore connected status without a new sign-in.
Before credential replacement or logout, `ApplicationConnectionLifecycle` stops Wallet enrollment and waits for any rollback.
The app stores the connection ID that owns Wallet consent. A new session cannot reuse that consent after an interrupted replacement.
A device flag without an owner cannot authorize sharing.

Every backend request passes the final `BackendAccessGate` transport check.
`CachedFinanceRepository` applies offline-read policy above endpoint clients.
Candidate verification always uses the live gated path, never cached reads.
Entitlement loss preserves credentials and downloaded records.

## One cache

`ServerReadCache` is an actor with protected atomic writes, schema versioning,
per-entry fetch dates, and a shared limit of 256 entries / 64 MiB. Oldest-written
entries are evicted first. Complete account, balance-sheet, budget, insight,
summary, transaction-window, and remote-conversation reads use this store.
Transaction keys include the account and both inclusive dates; partial pagination
never becomes a complete cached window. A small latest-window reference allows
older downloads to reopen with their actual coverage dates when the rolling
window has advanced; it never claims the new requested window is complete.
Bank connection sync times are read live and never cached (see
[SureContractBaseline.md](SureContractBaseline.md)). Successful empty reads replace deleted
server records. Disk-write failure does not discard a successful live response.

The cache keeps file names, sizes and write order in memory for eviction.
It reads the directory again after a restart, an external directory change
or a failed write. Replacing a file moves it to the newest position.
Logout clears this list along with the files.

Cache namespaces bind normalized server URL and committed connection ID. Logout
increments an invalidation generation before erasure, preventing late writes from
recreating old data. Cleanup failures remain actionable while the session stays
signed out. Legacy Overview snapshots migrate asynchronously; their unrecorded
transaction coverage is usable only as a display preview, never as proof that a
requested window is complete. Old response archives are removed on logout or a
committed connection change.

A confirmed transaction or tag write revises every affected window in
the same connection, including a window whose last row disappeared. Version
2 entries record the account and date range inside the protected file. Older
entries without coverage can remove a row or edit it in place, but cannot
infer new membership. Reconciliation preserves the fetch date. The cache
actor also edits the downloaded chat list and transcript together on rename,
and drops the transcript on deletion. Creating a chat or sending a message
invalidates the incomplete list and affected transcript until a complete read.

A read that crosses a confirmed write cannot save its earlier answer. An open
transaction list follows confirmed changes in order, including while loading
or returning to its previous contents after cancellation. A late chat list or
selection cannot restore an old name or reopen a deleted conversation.
Rejected writes leave the downloads unchanged.

Only connectivity failure or entitlement suspension permits cached fallback.
Authentication, scope, malformed-response, validation, and server errors remain
distinct. Each resource exposes typed failure, source, and fetch date. A partial
refresh does not make other resources appear newly fetched.

The app reports freshness once. `FinanceDataStore.syncStatus` combines the
reads that supply the visible data into one `SyncStatus`. `SyncStatusAccessory`
shows a capsule above the tab bar on Home, Activity, Plan and More.

When Home restores a balance, the capsule shows “Net worth downloaded” and
the age of the balance sheet. A server balance or an unavailable balance
clears this label. Sync failures take priority. The capsule reports offline
access, partial updates, paused sync or a sign-in request. Retry refreshes
the finance data and reloads every open transaction list.

## Financial state

`FinanceResource` owns one resource's value and loading/failure/freshness state.
`FinanceSyncCoordinator` coalesces screen refreshes while allowing independent
publication. A confirmed write during a refresh reserves one more pass after
the active pass finishes. Multiple writes before that pass share it. A session
reset cancels both passes. `ReportingPeriodStore` owns Gregorian month selection.
`FinanceDataStore` exposes a screen projection rather than deriving financial
reporting rules. Overview requests seven days of recent transactions; account
screens request 31 days. Browsing historical summaries does not expand those
windows.

Activity sorts transaction positions by date and uses UUID order for ties.
It copies each transaction into the result once. Downloaded transaction
detail retains the exact entry magnitude separately from its displayed
minor units, along with any split-parent and transfer restrictions. The
editor compares the draft with the opening record and sends only changes.

`cash_flow` reuses IncomeStatement's user/account scope, exclusions, and
FX behavior. Amounts remain Decimal, including sub-minor-unit FX precision. The
server's as-of date determines chart completeness and comparisons. The client
only formats and folds chart points for presentation.

The Bills screen requests transaction history only for active monthly bills.
If an edit returns the first active monthly bill, the store fetches missing
history and keeps the saved edit even if the history request fails.
The store reuses a completed history request even when it returned no payments.

`BillSchedule` sorts payment amounts once and searches the allowed range for each bill.
It counts days directly between each pair of dates and reuses the result.
This preserves the payment window when a clock change shifts local noon.
The nearest eligible payment wins.
The lowest UUID breaks a tie. Each payment can cover only one bill.

## Other session boundaries

`TransactionEditingStore` shares one category request across visible
transaction groups. A failed request allows a retry. Logout and committed
connection changes cancel the request and clear the categories and merchants.
Each editor owns its submitted create and reference in memory. An uncertain
result offers Retry with the exact submitted data or a return to Activity.
A transport cancellation while the editor is still active can follow a
successful insert. It leaves the same choice as a lost reply. Cancelled
caller tasks and a replaced session do not reopen the editor.
Closing the editor discards the retry. A session change invalidates the
submission, including a late response.

Push cleanup includes connection identity, not just host. A Keychain installation
secret is unique per server and survives logout. Its backend digest proves device
continuity when registration changes users. Transfers create a new row ID, so
old delivery jobs and delayed deletes cannot target the replacement. Legacy
registrations without a proof must first be enrolled or removed by their original
owner; a token alone never authorizes transfer.

Watch snapshots carry a persisted installation stream and increasing revision.
Logout clears the Watch even if its previous snapshot has a future timestamp.
The local Assistant receives explicit source, freshness, and incomplete-window
context and never claims to have queried Sure. Server chat polling uses bounded
backoff.

## Composition and tests

Application-owned connection, finance, device, and analytics assemblies construct
concrete services. Features consume service seams. The unit-test app host does
not instantiate production services. A separate UI test executable renders
production views with memory-only fixtures and checks source boundaries, retry,
and accessibility descriptions on iPhone and iPad. CI runs those tests, the app
and Watch suites/builds, and a focused SwiftLint correctness gate.

## Merchant artwork

Merchant `logo_url` is optional decoration. DTOs preserve absolute HTTPS URLs
without embedded credentials or fragments, but that is not permission to fetch.
`MerchantLogoLoader` requires the committed connection and accepts only its exact
scheme, host, port and `/api/v1/merchants/{UUID}/logo` route below the configured
base path. Third-party/provider/Brandfetch URLs are rejected before any transport
call: the app must not disclose a person's IP address or merchants to an artwork
host. No website or merchant-name lookup is performed.

Every admitted request uses the committed API-key/Bearer authorizer and the
subscription-gated transport. The session is checked again before accepting the
response. The ephemeral URLSession has no credential store or cookies and halts
all redirects, including same-origin redirects. The loader accepts only successful
image responses up to 5 MiB; it does not refresh credentials on image failure.

Rows and detail use `MerchantLogoTile` with the original category `SureSymbol`
and tint while loading, on failure (including 401/403), or without eligible artwork.
Wallet rows never request merchant artwork. Decorative images do not change the
accessible transaction name or amount.

`MerchantLogoAssembly` owns a 10 MiB memory-only HTTP cache and a separate bounded
`MerchantLogoImageCache` of decoded 128-pixel thumbnails (10 MiB, at most 256 URLs).
ImageIO parsing and eager thumbnail decoding run on a separate actor. Cache access
and SwiftUI image construction stay on the main actor; cancellation and connection
generation are checked again after decoding before insertion.
Rows consult the decoded cache synchronously when they reappear, so scrolling does
not clear an already loaded logo back to its fallback. The checksum-versioned URL
is the cache key. Logout and connection changes cancel the old URLSession, clear
both caches, and advance the rendered generation. The decoded cache rejects a
late completion across reset so it cannot repopulate artwork from the old session.
Neither cache is persisted. No production loader is installed in test hosts;
UI fixtures supply local artwork and the same decoded-cache boundary.
