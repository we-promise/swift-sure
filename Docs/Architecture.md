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
server resources and maintains a private local cache. Server financial data is
read-only in the client. The writes it makes are authentication and token
lifecycle, push subscriptions, insight acknowledgment
([InsightAcknowledgment.md](InsightAcknowledgment.md)) and the Wallet
publisher's uploads.

The only on-device aggregation is the separately labeled Wallet local preview,
available before the first Sure connection and after explicit logout.
Authorized local accounts remain visible alongside Sure accounts regardless of
connection state. Wallet records reach Sure as source transactions;
aggregation stays on the server.

## Sessions and access

`SureConnection` owns connection-screen drafts and user intents. It uses the
`ConnectionAuthenticating` seam. `AuthenticationCoordinator` owns bounded,
cancellable attempts; `CommittedConnection` owns verified identity transitions,
credential replacement, rollback, and logout. API-key, OAuth, and mobile SSO
adapters keep their distinct wire contracts while sharing commit and cleanup.
Refresh rotation retains the persisted connection ID. A fresh login gets a new
ID, even for another user on the same server. Legacy sessions derive the previous
cache namespace once, then persist it through subsequent rotations.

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

Cache namespaces bind normalized server URL and committed connection ID. Logout
increments an invalidation generation before erasure, preventing late writes from
recreating old data. Cleanup failures remain actionable while the session stays
signed out. Legacy Overview snapshots migrate asynchronously; their unrecorded
transaction coverage is usable only as a display preview, never as proof that a
requested window is complete. Old response archives are removed on logout or a
committed connection change.

Only connectivity failure or entitlement suspension permits cached fallback.
Authentication, scope, malformed-response, validation, and server errors remain
distinct. Each resource exposes typed failure, source, and fetch date. A partial
refresh does not make other resources appear newly fetched.

Screens do not report freshness themselves. `FinanceDataStore.syncStatus`
folds the resources that hold data into one `SyncStatus` (current, offline,
behind, paused, sign-in needed, with the age of the oldest shown data), and
`SyncStatusAccessory` shows it once as a capsule above the tab bar on Home,
Activity, Plan and More. Retry there refreshes the finance data and reloads
every open transaction list.

## Financial state

`FinanceResource` owns one resource's value and loading/failure/freshness state.
`FinanceSyncCoordinator` coalesces screen refreshes while allowing independent
publication. `ReportingPeriodStore` owns Gregorian month selection.
`FinanceDataStore` exposes a screen projection rather than deriving financial
reporting rules. Overview requests seven days of recent transactions; account
screens request 31 days. Browsing historical summaries does not expand those
windows.

`cash_flow` reuses IncomeStatement's user/account scope, exclusions, and
FX behavior. Amounts remain Decimal, including sub-minor-unit FX precision. The
server's as-of date determines chart completeness and comparisons. The client
only formats and folds chart points for presentation.

## Other session boundaries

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

Merchant `logo_url` is optional decoration, decoded as a string and admitted only
as an absolute HTTPS URL without URL credentials or a fragment. No name lookup is
performed. Transaction mappings and downloaded snapshots preserve the URL; Wallet
rows do not load it. Rows and detail use the same decorative `MerchantLogoTile`,
with a letter while loading, on failure (including 401/403), or without a usable URL.
Uploaded logos use a stable checksum-versioned API URL. The image loader uses the
committed session's API-key/Bearer authorizer only for the configured scheme, host,
and port and exact `/api/v1/merchants/{UUID}/logo` path below the configured base
path. It checks the session again before accepting the response. It does not refresh
credentials on an image failure; normal API reads handle OAuth renewal. Authenticated
image redirects are rejected, even to the same origin. Third-party requests and all
their redirects are anonymous, including redirects back to Sure.

Artwork is thumbnail-decoded to 128 pixels and does not change the accessible
transaction name. `MerchantLogoAssembly` supplies an ephemeral URLSession with no
credential store, cookies or referrer, and a 10 MiB memory-only HTTP cache obeying
server cache headers. Connection preparation and logout cancel the old session and
clear its cache; connection-generation changes also discard rendered images.
The loader validates each anonymous redirect, bounds redirect chains, checks image
MIME types and rejects bodies larger than 5 MiB after receipt. All image requests
still pass the subscription gate: as with export files, free-demo access does not
permit another host. Those images retain the letter fallback when the gate refuses
them. No production loader is installed by default in previews or test hosts.
