# Architecture

## Where the data comes from

The app reads server data, imports Wallet records, and stores local receipts.

| Path | What it is | Document |
| --- | --- | --- |
| Sure server | Accounts, transactions, budgets, insights and chat read from a connected Sure server and cached on the device. | This one |
| Wallet on the device | Wallet accounts and transactions read through FinanceKit and kept in the local ledger. Free, and independent of any Sure session. | [LocalLedger.md](LocalLedger.md) |
| Wallet to Sure | The device publisher that uploads Wallet records to a connected Sure server, with separate consent. | [FinanceKitSyncArchitecture.md](FinanceKitSyncArchitecture.md) |
| Receipts | The device keeps the original files and any local links. | [Receipt inbox](#receipt-inbox) |

## Launch screen

In More → Settings → App, select Open on launch.
Choose Home, Camera, Activity, Plan, Chat, or More.
Sure starts on Home by default. Camera opens the receipt scanner over Home.
Sure keeps the Camera choice for people who turned on Open camera on launch.

The choice takes effect on the next fresh launch.
When you return to an open app, Sure keeps your place.
First run, setup, and sign-in take priority.

## Receipt inbox

Open More → Money → Receipts. Use the camera to scan paper receipts.
Use Import receipt to choose an image or PDF from Photos or Files.
Activity offers both actions under Add. New transaction still requires a writable Sure account.

To start in the scanner, choose Camera as the [launch screen](#launch-screen).
You can also run Scan Receipt from Shortcuts or assign it to the Action Button.
The shortcut opens the scanner without changing the launch screen.

Each scan goes to the inbox. The confirmation shows the merchant and total when available.
Tap Scan another for a separate receipt.
Done and Cancel return to Home after launch or a shortcut.
If you start a scan from Activity or Receipts, Sure returns to that screen.
If the camera is unavailable, choose a photo or a file.

The scanner groups the pages of one scan into a single PDF.
Each receipt can contain up to ten pages and 10 MiB.
Sure rejects unreadable documents, locked PDFs, and exact duplicates.

The app keeps documents in Application Support under `am.sure.receipts/v1`.
Each folder contains an original and a small record of its capture time, format, and filing status.
The app protects both files with complete file protection.
The app keeps these documents across logout and server changes. Device backups can include them.
Hide amounts covers each receipt image and any suggested amounts.

More opens All. All and Filed show the most recently saved receipt first.
Review and Unmatched show the oldest first. Each filter keeps its own sort order while the screen stays open.
Use Search for the merchant, amount or date. Use the calendar for a year or month.
Search, date filters and sorting use the date you saved the receipt.
Amounts sort by their printed value without currency conversion.
Receipts with missing fields come last when you sort by those fields.

Sure compares open receipts with downloaded expenses when the app starts, after a capture and when downloaded transactions change.
Only receipts with suggestions count toward the badge on More.
The Activity row opens Review. Each receipt counts once, even if several charges match.
All shows Review for one suggestion and the match count for several.
Review shows the suggested account or the match count.
Unmatched shows how many days passed since you saved each receipt.
Filed shows the transaction date and account for a linked receipt.
If the transaction is unavailable, Filed shows Linked. If you filed the receipt without a transaction, Filed shows No link.

Sure keeps recognized text in memory while it compares expenses.
When you file a receipt or dismiss suggestions, the protected record can also keep the printed merchant and total.
Each field comes from the document itself. The record contains no copy of the bank transaction.
Vision reads the first and last pages on the device.
On supported devices, Apple Foundation Models can identify the merchant and total in that text.
For a long receipt, the model reads the start and end of the text.
Sure uses only fields that also appear in the text from Vision.
If the model cannot supply those fields, Sure uses the text from Vision alone.
A clear printed total takes priority over subtotals and individual prices.
The receipt detail shows which tools read the receipt.
If Vision finds no text, the original stays available for manual matching.

A suggestion requires the merchant and amount of a posted expense.
Review receipt shows the printed merchant and total when available.
Each transaction shows the amount from the account.
For one suggestion, tap Confirm match to link the receipt.
For several suggestions, select a transaction first.
Sure shows up to three charges closest to the date you saved the receipt.
That date controls the order only. Sure never selects one of several suggestions for you.

Use See all to compare every suggestion. Use Find another transaction to browse all downloaded expenses.
The list groups charges by transaction date. The account icon shows the account type when Sure knows it.
Filter by account or search by merchant, account, date or amount.
The receipt stays visible above the list. Choose a transaction to return to the receipt before you confirm the match.

The receipt menu offers dismissal, filing without a link, and deletion.
Dismiss suggestion moves the receipt to Unmatched. Sure asks before you dismiss several suggestions at once.
Sure remembers dismissed charges by their connection and transaction hashes. A different charge can still match.

Each link stores a hash of the connection and transaction identifiers on the device.
A new connection cannot reuse the link. Returning a receipt to the inbox removes its link.
Sure never uploads a receipt or changes a transaction through this feature. Wallet transactions remain read-only.

### Test a real receipt in Sure Preview

Run the Sure UI Host scheme with the launch arguments `-SURE_SCENARIO receipts-live`.
The preview uses the device camera and the same reader as Sure.
It saves new scans and imports under `preview.receipts/v1` in its own Application Support folder.
The preview keeps those files across launches. Device backups can include them.
The sample receipts reset on each launch. Only sample transactions can match.

To try a single match, scan a test receipt with Whole Foods and a total of $84.12.
To compare several charges, use Blue Bottle Coffee and $6.50.
Open More → Receipts and select the new receipt.
A receipt without a matching sample expense stays in Unmatched.

For automated UI tests, use the original `receipts-library` scenario.
It uses a simulated camera and keeps all receipts in memory.
The [sample screenshots](Images/receipts.png) show the inbox, the three closest matches and all 18 possible charges for one receipt.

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
publication. `ReportingPeriodStore` owns Gregorian month selection.
`FinanceDataStore` exposes a screen projection rather than deriving financial
reporting rules. Overview requests seven days of recent transactions; account
screens request 31 days. Browsing historical summaries does not expand those
windows.

Activity sorts transaction positions by date and uses UUID order for ties.
It copies each transaction into the result once.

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
