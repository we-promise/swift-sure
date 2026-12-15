# Sure Apple client: repository guidelines

## Purpose and scope

This repository is the native Apple client for Sure. These instructions apply
to the entire repository unless a more specific `AGENTS.md` exists below a
directory.

Optimize for correctness, privacy, accessibility, and compatibility with
self-hosted Sure instances. Prefer small, reviewable changes over speculative
abstractions. Do not mirror the Rails implementation merely for symmetry; this
client should follow Sure's public contracts and domain language while using
idiomatic Swift and SwiftUI architecture.

## Product

- The app has two modes, and both must keep working. With a Sure server it is
  the mobile front end for that server. Without one it is a basic finance app
  for the accounts Apple Wallet shares. Someone who starts without a server
  must be able to add one later.
- Wallet on the device is free. Connecting to a Sure server other than the
  public demo needs the subscription. The demo is free.
- Wallet without a Sure server is held back until it is ready:
  `WalletOnlyAccess` is off by default and first run tags the row "Soon"
  (`Docs/FirstRun.md`). Do not release it, and do not put it behind the
  paywall, without a product decision.
- On a Sure server the client may use every write Sure's API documents
  (product decision, 2026-12-05): transactions with their tags, merchant and
  category, new categories, tags, bills, trades, recorded account values,
  imports and exports, turning AI on, and deleting the account. Sure's
  household reset is left to its web app (decided 2026-12-08).
  What the API does not offer stays read-only: accounts themselves, budgets,
  rules, transfers and holdings. Do not work around a missing operation. The
  other authorized writes are authentication and token lifecycle, push
  subscriptions, insight acknowledgment, and the Wallet publisher's uploads.
- A write goes to the server first and the screen follows its answer. Nothing
  is changed on screen ahead of the server, and nothing is queued for later.
  Apple Wallet's transactions are Wallet's own and cannot be edited.
- Explicit user acknowledgment of an AI insight uses the documented insight
  acknowledgment API, preserves family/account visibility, and updates the
  downloaded feed only after server success. The UI may hide a pending
  dismissal immediately, restoring the row when the request fails.
- Records the person owns on the device (categories, notes, transactions and
  accounts entered by hand) are planned for the local ledger and not built.
  See `Docs/LocalLedger.md` before starting on them.
- Tapping an account opens that account's transactions from the rolling last
  31 days. Home's Recent activity opens transactions from the rolling last 7
  days across accounts.

## Sources of truth

- `Project.json` is the source of truth for targets, platforms, settings,
  entitlements, generated plists, and source membership. Do not commit a
  generated `.xcodeproj` or a generated `Info.plist`.
- Sure's generated
  [OpenAPI document](https://github.com/we-promise/sure/blob/main/docs/api/openapi.yaml)
  is the primary server API contract.
- Sure's [client architecture overview](https://github.com/we-promise/sure/blob/main/docs/clients.md),
  [transaction API guide](https://github.com/we-promise/sure/blob/main/docs/api/transactions.md),
  and [chat API guide](https://github.com/we-promise/sure/blob/main/docs/api/chats.md)
  supplement the generated contract where authentication or workflow behavior
  is not fully represented in OpenAPI.
- Sure's [LLM guides](https://github.com/we-promise/sure/tree/main/docs/llm-guides),
  [AI architecture guide](https://github.com/we-promise/sure/blob/main/docs/hosting/ai.md),
  and [upstream repository guidance](https://github.com/we-promise/sure/blob/main/AGENTS.md)
  provide domain and feature context.
- During the developer/TestFlight phase, the supported upstream revision is
  pinned in `Docs/SureContractBaseline.md`. Target that revision rather than
  carrying speculative compatibility for older self-hosted instances. Update
  the pin, fixtures, and affected contract tests together when adopting a newer
  `main`. Never infer compatibility from the demo server alone.
- For a connected session, Sure is the system of record for financial data.
  The client may derive presentation summaries, but it must not invent server
  data or reimplement a server-owned workflow when a documented API exists.

## Documents

`Docs/README.md` lists every document. Read the one for the area before
changing it, and update it in the same change:

| Working on | Read |
| --- | --- |
| Server data, caching, sessions | `Docs/Architecture.md` |
| An endpoint or a fixture | `Docs/SureContractBaseline.md` |
| Receipt capture and matching | `Docs/Architecture.md` |
| The on-device store | `Docs/LocalLedger.md` |
| Wallet upload to Sure | `Docs/FinanceKitSyncArchitecture.md`, `Docs/FinanceKitDeviceTesting.md` |
| First run and setup | `Docs/FirstRun.md`, `Docs/SetupFlow.md` |
| The paywall and entitlements | `Docs/PurchaseAccessPlan.md` |
| PostHog or Sentry | `Docs/Analytics.md`, `Docs/Diagnostics.md` and their App Privacy worksheets |
| Versions, CI, TestFlight | `Docs/Releasing.md` |

## Project layout

```text
App/                  The iPhone and iPad app
  Application/        App entry points, composition root, platform delegates
  Domain/             UI-independent financial types and rules
  Features/           Screens and their state, one folder per feature
  Infrastructure/     API, authentication, persistence, local ledger, FinanceKit,
                      purchases, notifications, devices
  DesignSystem/       Reusable SwiftUI styling and controls
  Resources/          Fonts and string catalogs
Shared/               Cross-target value types only
Watch/                Watch app UI and watch-specific infrastructure
FinanceKitBackground/ The iOS 26 extension that syncs Wallet while the app is closed
Packages/SureKit/     Local Swift package shared by the app and the extension
Tests/SureTests/      Unit and contract tests mirroring production areas
Tests/SureWatchTests/ Watch-owned state tests
Tests/SureUITestHost/ The app that renders production views on in-memory fixtures
Tests/SureUITests/    UI tests that drive that host
Scripts/              Version, build-number and symbol-upload scripts, with their tests
Config/               Build settings; `*.local.xcconfig` files are ignored by git
Docs/                 How the app works and how to ship it
appStoreConnect/      App Store listing and subscription products, not app code
```

- Each tab has a feature folder of the same name: `Features/Home`,
  `Features/Activity`, `Features/Plan`, `Features/Chat`, `Features/More`.
  Type names inside still use the older words (`OverviewView`,
  `TransactionsView`, `AssistantStore`), and so do the fixed analytics screen
  names. Do not rename those as a side effect.
- `Packages/SureKit` holds what the app and the extension both need: the
  backend access gate and gated transport (`Access/`), the Wallet publisher's
  types and rules (`Sync/`) and its upload machinery (`Publishing/`). Both
  targets link it; the extension compiles nothing from `App/`.
- Code moves into `SureKit` only when the extension needs it too. What goes
  there must be extension-safe, must not import SwiftUI, and is `public` only
  where another module uses it. A struct that another module constructs needs
  an explicit `public init`. The package defines `FINANCEKIT_ENABLED` for iOS
  itself, in `Package.swift`; target build settings do not reach it.
- A file that uses a `SureKit` type says `import SureKit`. Tests of package
  code stay in `Tests/SureTests` and import it the same way.

Add subfolders only when they clarify ownership. Do not create generic dumping
grounds named `Helpers`, `Managers`, or `Utils`. Do not combine unrelated file
moves with behavior changes; migrate one feature or boundary at a time.

Prefer one primary type per Swift file. Small private supporting types that only
serve that primary type may remain beside it. File names should match their
primary type, and framework type names must not be reused for app types.

## Dependency direction

- `Application` is the composition root. It may construct concrete
  infrastructure and supply it to features.
- Features may depend on domain types and narrow service protocols. They must
  not depend directly on Keychain, `UserDefaults`, `URLSession`, notification
  centers, or WatchConnectivity.
- Infrastructure implements those service protocols. Infrastructure must not
  import feature views.
- Domain code must not import SwiftUI, Security, UserNotifications,
  WatchConnectivity, or other presentation/platform frameworks.
- Feature-to-feature reuse goes through an explicitly shared domain/service
  abstraction, not another feature's view model.
- `Shared/` is for code genuinely required by both app and watch targets; it is
  not a general-purpose common folder.

Use dependency injection at nondeterministic or side-effecting boundaries.
Construct production dependencies at the app root and pass them through
initializers or SwiftUI's environment. Tests must be able to substitute API,
credential, preferences, clock, identifier, notification, and device-sync
implementations.

Do not add new global service singletons. When touching legacy `.shared`,
`URLSession.shared`, `UserDefaults.standard`, or static service access, move the
touched dependency toward an injected boundary when that can be done without a
wide unrelated rewrite. Do not create a protocol for every concrete value type;
protocols are for meaningful seams and alternate implementations.

## API and authentication

- Check the current upstream OpenAPI operation and schema before adding or
  changing an endpoint. Record any intentional compatibility workaround in code
  and cover it with a test fixture.
- Separate transport concerns from endpoint concerns. The transport owns URL
  construction, headers, status validation, decoding, timeouts, and cancellation;
  small domain clients own accounts, transactions, budgets, chats, insights,
  push subscriptions, and authentication operations.
- Use typed `Codable` request/response DTOs that reflect the documented wire
  schema. Map DTOs into domain models explicitly.
- Do not introduce new `[String: Any]` payload parsing, recursive key searches,
  random identifiers for missing required server IDs, or silent `compactMap`
  drops of malformed required records.
- Keep endpoint paths, HTTP methods, query items, headers, and status handling
  strongly typed. Build URLs with `URLComponents`; do not concatenate unescaped
  user input into paths or queries.
- Support both documented request authorization modes behind an injected
  authorizer: OAuth bearer tokens and `X-Api-Key`. Endpoint clients must not
  choose credentials by reading mutable UI state.
- Handle pagination explicitly. Do not treat the first page or the server's
  default page size as a complete collection.
- Distinguish authentication failure, authorization/scope failure, preview
  feature gating, validation failure, transport failure, decoding failure, and
  server failure. In particular, do not collapse every HTTP 403 into “bad
  credentials.”
- API keys and OAuth tokens belong in Keychain and must never be logged, placed
  in `UserDefaults`, committed in fixtures, or exposed in user-facing diagnostics.
- Refresh-token rotation must replace the access and refresh credentials
  atomically, with at most one refresh in flight. Persist a stable per-install
  device identifier when the documented mobile authentication flow requires it.
- Redact authorization headers, credentials, raw authentication payloads, and
  financial/PII response bodies from all diagnostics.
- Treat the configured server as untrusted input. Validate its URL and do not
  weaken TLS behavior silently. Any development-only exception must be explicit
  and unavailable in release builds.
- Sure traffic follows a redirect only on the origin it asked
  (`SureRedirectPolicy`); export downloads alone use their own sessions. An
  answer from something in front of Sure (a redirect away, a login page, a
  proxy's 407) is an `InterceptedAnswer`, checked before a 401 starts a token
  refresh, and reported as a sign-in gateway or a moved address. See
  `Docs/ReverseProxies.md`.
- Preserve cancellation. Do not implement polling with blocking sleeps, and
  bound retry attempts with testable policy.

## Subscription boundary

- Use StoreKit 2 directly; do not introduce RevenueCat or another billing service.
- All Sure backend traffic, including future Wallet uploads and authentication,
  must use the injected `BackendAccessGate` and gated transport. The canonical
  HTTPS `demo.sure.am` host is free; other hosts require StoreKit access. Place
  offline-read and entitlement policy in the session repository; keep transport
  enforcement as the final network boundary. Hide credential entry for other
  hosts until an active trial, paid, or Family Sharing entitlement is verified.
- Cancellation of renewal does not immediately revoke access. Honor Apple's
  verified entitlement end date and warn when sync will stop.
- Local FinanceKit accounts and transactions, including eligible Apple Card and
  Apple Cash data, require no current or previous subscription, trial, or Sure
  login. Preserve this path on fresh installs and for users who never subscribe.
- Wallet and on-device Assistant functionality remain free. Entitlement loss
  suspends connectivity without logging out or deleting downloaded records.
- Use the versioned asynchronous server-read cache for authenticated resources.
  Cache only complete validated reads, with exact transaction-window keys and
  per-resource freshness. Subscription state never changes cache identity.
- Offline authenticated responses and transaction windows are private, scoped to
  the committed server/credential identity, and cleared on explicit logout.
  Never use offline responses to verify credentials or complete authentication.
  Preserve the stable connection ID across OAuth rotation; issue a new ID only
  when a newly verified connection commits.
- See `Docs/PurchaseAccessPlan.md` for product configuration and deferred hosted
  subscription inclusion. No hosted-login exception is currently authorized.

## Financial-domain correctness

- New monetary domain code must preserve currency and use integer minor units
  or `Decimal`; do not add new financial calculations based on binary
  floating-point `Double`.
- Preserve the server's signed values and classification semantics at the DTO
  boundary. Normalize a sign exactly once in a documented domain mapping.
- Use the server's balance-sheet result for cross-currency net worth. Do not
  recreate authoritative FX conversion from account payloads in the client.
- Centralize date decoding, calendar/time-zone assumptions, and currency
  formatting. Tests must cover month boundaries, negative values, zero, large
  values, and currencies with non-two-decimal minor units when relevant.
- Keep display concerns such as SF Symbols, colors, and localized labels out of
  API DTOs and domain entities. Map them in the feature or design-system layer.
- LLM output is never a source of financial truth. Numbers shown as account,
  transaction, budget, or insight data must originate from typed Sure data or
  be clearly labeled as a local estimate.

## Assistant and privacy boundaries

- Keep on-device Foundation Models responses and Sure server chat as explicit,
  separately testable destinations. UI copy must make the destination and data
  handling understandable.
- Never claim that the local assistant contacted Sure. Never send locally held
  financial context to a remote destination without an explicit user action and
  the intended authenticated route.
- Sure's conversational assistant and background AI pipelines are separate
  upstream systems. Do not infer one system's availability from the other.
- Prefer documented typed endpoints for structured data such as insights. Do
  not scrape prose or prompt the chat assistant to emulate an API when a
  first-class operation is available.

## Usage analytics

- iOS usage analytics uses PostHog and is enabled by default with a persisted
  in-app opt-out. Watch must not initialize the SDK.
- Keep the SDK behind injected analytics protocols. Use the closed usage-event
  vocabulary; never attach financial data, Sure identifiers, server URLs,
  credentials, chat content, or free-form error messages.
- Preserve anonymous identity, reset it after logout or a committed connection
  change, and keep automatic capture, session replay, and person profiles off.
- A missing or invalid project token/HTTPS ingestion host disables analytics.
  Test hosts and offline tests must not initialize the live SDK.
- The project token is never committed. GitHub TestFlight archives receive it
  from the `SURE_POSTHOG_PROJECT_TOKEN` repository secret; local Bitrig
  TestFlight archives may read the ignored `Config/Release.local.xcconfig`.
  An unset token is a no-op that still builds. `SURE_POSTHOG_HOST` stays in
  `Project.json`, as an ingestion endpoint is not a credential.
- What is sent, and how to check a build, is in `Docs/Analytics.md`. Keep it
  and `Docs/PostHogAppPrivacy.md` in step with the event vocabulary.

## Diagnostics

- iOS crash and diagnostics reporting uses Sentry and is enabled by default with
  a persisted in-app opt-out. Watch must not initialize the SDK.
- Keep the SDK behind the injected diagnostics protocols. Emit only the closed
  `DiagnosticRecord` vocabulary; never route an error description, a server
  response, or a caller-supplied string to a diagnostics destination.
- Every Sentry collector that can capture a request URL, the screen, the view
  tree, or PII stays disabled, and crash events are stripped of user, request,
  breadcrumb, and server-name fields. Adding a collector back is a privacy
  decision, not a configuration tweak.
- A missing or invalid DSN disables diagnostics. A DSN must be HTTPS, must carry
  a public key, and must not carry the deprecated DSN secret. Test hosts and
  offline tests must not initialize the live SDK.
- A user-visible transaction history load failure creates a Sentry issue only
  after cancellation and downloaded-data fallback are ruled out. It may carry
  fixed source, scope, and failure-category tags, but no account identity,
  server URL, raw error text, or financial data.
- Failed budget reads and Wallet sync errors create Sentry issues with fixed
  failure and operation categories. Budget issues indicate whether downloaded
  data remains available. Wallet batch rejections may include only a recognized
  protocol code, validation field, and validation rule; never include the raw
  server code, event index, account identity, or financial data. Pending imports,
  lock contention, and cancelled work are not failures.
- The DSN is never committed. Local Debug builds read the ignored
  `Config/Debug.local.xcconfig`; local Bitrig TestFlight archives may read the
  ignored `Config/Release.local.xcconfig`; the GitHub TestFlight job reads the
  `SURE_SENTRY_DSN` repository secret. An unset DSN is a no-op that still
  builds.
- Symbol uploads use an auth token that is separate from the DSN. Never embed
  the upload token in the app build. A Debug build with `Sure.debug.dylib`
  must upload that image inside `Sure.app.dSYM`.
- Publish the App Privacy label (`Docs/SentryAppPrivacy.md`) before enabling
  the release DSN.
- What is sent, what is switched off and how symbols are uploaded is in
  `Docs/Diagnostics.md`. Keep it in step with the `DiagnosticRecord`
  vocabulary.

## State, concurrency, and persistence

- Use `@Observable` for app-owned observable models. Put UI-facing mutable
  models on `@MainActor`; keep networking and parsing off the main actor.
- Views render state and send user intents. Networking, persistence, mapping,
  aggregation, and workflow decisions belong outside view bodies.
- Maintain one source of truth for connection and finance state. Avoid hidden
  cross-feature mutation and bidirectional singleton calls.
- Model loading, empty, unavailable, and failure states explicitly. Do not turn
  an unexpected error into an empty collection unless the product deliberately
  defines that degraded behavior and a test covers it.
- Inject time and identifier generation where behavior depends on them. Avoid
  `Date.now` and random UUID fallback inside testable domain workflows.
- Store secrets in Keychain. Store small non-secret preferences in a dedicated
  preferences abstraction. `@AppStorage` is view-only; non-view code reads
  preferences through the injected abstraction or `UserDefaults` adapter.
- Platform delegate callbacks should hand events to an injected application
  service rather than contain feature workflows.

## Look

- `SureTheme` holds the app's colours, Manrope type and measurements. Screens
  are moving to it one at a time. Accounts, transactions, Activity, Chat,
  More, Home and Plan have moved; sign-in, the paywall and settings have not.
  New and reworked screens use `SureTheme` fonts and colours,
  `screenBackground()`, and rows in a `rowGroup()` with `RowRule`,
  `LetterTile`, `NameAmount` and `DisclosureChevron`, not `sureCard()` or
  system text styles.
- A card is a `cardSurface()`. A group of rows or a card that needs a name gets
  a `SectionHeading` above it. Figures inside a card are `FigureRow`s, a
  headline amount is `MoneyText`, and an amount against a limit is a `PaceBar`.
- States are quiet: `LoadingLines` while loading, `Notice` for what failed
  with nothing to show, one line of muted text for nothing to show, and `SureServerRow`
  where a Sure server is missing. No `ContentUnavailableView` on these screens.
- A tab that is empty without a Sure server sells the server instead of
  showing a row. Plan does this with `PlanSetupView`: first run's lake, a
  sample of the tab on a `FirstRunGlossCard`, one headline, one white button
  to set the server up and the price from `FirstRunServerOffer`. Nothing
  else. It stays dark in both appearances.
- The subscription screen is the same family: `lakeBackground(isDimmed:)`,
  one headline that says what is unlocked (connecting your own Sure
  server), one line that the subscription funds this free, open-source app,
  at most three one-line benefits, `SubscriptionPlanRow`s only
  when there is more than one plan, and the purchase button pinned to the
  bottom with the price and the legal links under it. `SubscriptionCopy`
  writes the price line. On the paywall the purchase button is the only green: ticks, the
  selected plan and its badge are ink, and the sky behind is nearly plain.
  Buying and having bought are the one place a button
  is Sure green: `FirstRunBrandButtonStyle` and `FirstRunPalette.bright`.
- Setup (`App/Features/Setup`, see `Docs/SetupFlow.md`) is one full-screen
  flow on iPhone and iPad. A plain step is a `SetupStepScaffold`: one
  headline, one line, its controls, a solid-ink `SetupPrimaryButton` pinned to
  the bottom and at most one `SetupQuietButton` under it. The moving
  `SureSky` is for the paywall, Importing and Ready only; every other step is
  the plain ground. No entrance animations on the text or controls; steps slide. A
  step's artwork may move (the Wallet cards deal in and drift), and holds
  still under Reduce Motion. Setup follows the
  device's appearance: use `SetupPalette` (`ink`, `ground`), never `.white`
  or `.black`, and give every new sky `lightColors`.
- Privacy mode ("Hide amounts": the eye in Home's toolbar, and Settings ›
  Appearance) blurs every amount, as Sure's web app does. `MoneyText`,
  `NameAmount`'s amount and `FigureRow` blur on their own; any other text
  or chart axis that shows money takes `.amountPrivacy()`. A `FigureRow`
  that is not money (a date, a name, a count) passes `isAmount: false`, and
  a detail screen's facts are `FigureFact`s that say which are amounts.
  Sure's prose that can carry figures (insights) is `PrivateProse`, which
  blurs only the words with digits. It
  changes only what is drawn: VoiceOver still reads the amounts.
- Colour belongs on data, not on buttons and bars. Surfaces are flat with one
  large corner radius. Red is kept for what is over or wrong.
- `SureTheme.canvas`, `ink`, `highlight` and `sureCard()` belong to the earlier
  look. Do not use them in new code; remove them when the last screen has moved.

## Navigation

- Five tabs, in `AppSection` order: Home, Activity, Plan, Chat, More. Home
  holds the money you have, Activity every transaction, Plan what is coming
  (the budget for now), Chat the assistant.
- A screen without a tab goes in `MoreView` as a `DestinationRow`, grouped
  under a `MoreSection`. Accounts and Bills are reached from More. Home has no Accounts row; it opens
  Accounts only from the Wallet notice.
- A chat stays with whoever answered first: Sure when a server is connected
  (the person can pick the device instead before the first message), the
  device otherwise.
- A screen at the top of a tab names itself with `PageTitle("…")` in the page
  and `titleInPage("…")` on the screen, and leaves the navigation title empty.
  On a narrow iPhone the title sits in the top bar beside the actions; on a
  wide screen (iPhone Duo, iPad) it stays in the page. A pushed screen does not own a
  `NavigationStack`.
- A screen's actions (search, filter, new, refresh) are `.toolbar` items with
  `.primaryAction` placement, labelled with a title and an SF Symbol and left
  unstyled. The system then places them: the top bar on an iPhone, the side
  strip on an iPhone Duo. Never draw them in the
  page header. Buttons that belong to a piece of content (a retry, a month
  stepper, Send) stay with that content.
- Search is `searchButton(text:prompt:)`: a toolbar button that opens a field
  above the content. Do not use `.searchable` directly; its bar is always on
  screen and it pulls the other actions out of the Duo's side strip.
- Tab icons are our own, not SF Symbols: `TabHome`, `TabActivity`,
  `TabPlan`, `TabChat`, `TabMore` in the asset catalog. Solid, heavy shapes
  with round corners and one straight cut, after the wordmark. Drawn on a
  24 grid, template images, so the bar tints them.
- Icons in rows and tiles go through `SureSymbol("system.name")`. It
  draws our art (`Icons` in the asset catalog, same style as the tabs)
  when we have it and the system symbol when we do not, so models keep
  system names. To add one: an SVG on a 24 grid, a template imageset, and a
  line in `SureSymbol.assets`. Chevrons, ticks, search, refresh, warnings,
  the Apple logo and passkey marks stay system symbols.
- Confirm a destructive action with `ConfirmSheet`, never the system's
  `confirmationDialog` or `alert`. A sheet that asks for text follows the
  same shape (`AssistantRenameSheet`): `SheetButtonStyle` buttons and
  `sheetHeight` so it is as tall as its words.
- A chat is renamed and deleted from its card in the list: the "…" button
  or a long press. Sure chats go through `PATCH` and `DELETE
  /api/v1/chats/:id`; on-device chats through `LocalAssistantHistory`.
- Chat is the one screen with the wordmark's green on a control:
  `SureTheme.chat` for what the person says and for Send, `chatReply` for
  replies. A reply on its way is a small three-dot bubble.
- Chat opens on a chat, not on the list: a new one, or the open one if it
  was used in the last ten minutes (`AssistantStore.resumeWindow`, checked
  each time the tab or the app comes forward). "Chats" in the top bar is
  the list; picking one comes back with it open. The tab bar stays.
  The list is cards, not rows: one card a chat, grouped by the day it was
  last used, with both sources in one timeline and a tag for where each
  lives. No dividers or chevrons.
- Settings has one way in, the row in More, which pushes it like any other
  screen (`\.settingsServices`). No gear on the tab screens; sign-in's gear
  alone shows it in a sheet with Done. Settings is drawn in the app's look
  (`MoreSection`, `DestinationRow`), not a `Form`. It is a short list of
  categories, each a pushed `SettingsPage`: under Sure, Server (a status
  card, the address, and the API key in its own section, closed until asked
  for), Subscription and Account; under App, Appearance (Hide amounts, app
  icon), Privacy (the usage analytics and crash report switches) and
  Developer; then Log Out. Log Out erases what the app saved, so first run
  starts again from its first screen; there is no separate reset.
  Developer holds early-access switches, the shareable connection details
  (`ConnectionTroubleshooting`) and, in Debug, the build keys. It shows only in Debug and
  TestFlight builds (`PrereleaseBuild`, `\.showsDeveloperSettings`); never
  put a tester tool anywhere else. Wallet sync is in Accounts, with the
  accounts it sends.
- Content that is on its way is a ghost: `LoadingLines` (`.lines` for a
  card, `.rows` for a list), which carries `shimmer()`. No spinners in the
  page.
- How fresh the data is gets said once, for the whole app: the sync capsule
  above the tab bar (`SyncStatusAccessory`, from
  `FinanceDataStore.syncStatus`). It shows only when Sure is offline, a
  refresh failed, sync is paused or sign-in is needed, and opens
  `SyncStatusSheet` when tapped. Screens carry no "Updated …",
  "Downloaded …" or "couldn’t be refreshed" text of their own; a `Notice`
  in the page is only for a read that failed with nothing to show.
- A transaction row opens `TransactionDetailView`. Lists of transactions are
  `TransactionRows`, which makes each row a link; do not place a bare
  `TransactionRow` in a list. What the detail screen can say comes from
  `FinanceTransaction.detail`, filled by each source's mapper.
- Transactions are changed through `TransactionEditingStore`, which is in the
  environment only while a Sure server is connected. New is a toolbar button
  on a Sure list, Edit one on the detail screen; both open
  `TransactionEditorView`. The Category row on the detail screen and a long
  press on a row move a transaction to another category. After a write the
  store hands a `TransactionChange` to every open list
  (`TransactionHistoryStoreFactory.apply`), which follows in place instead of
  loading again, so a pushed screen stays up.
- The Receipts screen lives in More under Money. Activity offers Scan receipt and
  Import receipt under Add alongside New transaction when available.
  Keep the five tabs. The Activity review row and the More badge count
  receipts with suggestions. The inbox filters are All, Review, Unmatched
  and Filed. Receipt originals
  belong to the device. Only a person can confirm a local link to a Sure
  expense. This version keeps receipts local and leaves Wallet records alone.
  Open on launch in Settings offers the five tabs and Camera. Home is the default.
  The Scan Receipt shortcut opens the scanner independently of that choice.
  Keep first run, setup, and sign-in ahead of the scanner. See the
  [receipt inbox](Docs/Architecture.md#receipt-inbox).
- Accounts lists Sure's bank connections with when each last synced
  (`BankConnectionsSection`), and an account row shows its connection's sync
  time when Sure lists the account under that connection
  (`linked_account_ids`, `BankConnectionAccounts`). Never match an account
  to a connection by name; a server that does not send the IDs shows no
  time on accounts.
- Bills (`App/Features/Bills`) are Sure's recurring transactions. A bill is
  paid when `BillSchedule` finds its payment among this month's
  transactions, not when Sure says so: Sure's own record can lag the bank
  feed. A bill Sure has not spotted is added with New, in
  `BillEditorView`. Suggested payments are tracked from the Suggested screen; a tracked
  one is stopped from its detail screen, behind a `ConfirmSheet`.
- Investments (`App/Features/Investments`) is reached from More and exists
  only while a Sure server is connected (`\.investmentsStore`). It lists
  what each account holds on the latest day Sure has holdings for it, then
  the trades of the last year. "Open" beside an account's name shows that
  account alone (`InvestmentAccountView`), read with Sure's account filter.
- Sure sends a holding's and a trade's price and value as formatted text.
  Show them as they are: never parse them, and never add holdings up. Only
  share counts and `SecurityPrice.amount` are numbers.
- A holding opens `HoldingDetailView`: the security's facts and ninety days
  of its prices, in the currency of the latest price. A trade opens
  `TradeDetailView`, with Edit in the toolbar and Delete behind a
  `ConfirmSheet`. New and Edit are `TradeEditorView`; the app writes buys and
  sells only.
- A bill is edited and deleted from its detail screen: Edit in the top bar
  opens `BillEditorView` with the bill, Delete sits behind a `ConfirmSheet`.
  Sure's update takes the day, the next expected date, the status, autopay,
  the payment link and notes, but not the name, amount or account, so those
  three are shown but not offered for change. After
  either write `BillsStore` redraws its lists in place from the server's
  answer instead of loading again, so the pushed screen stays up.
- Rules (`App/Features/Rules`) is a row in More. It lists Sure's rules in
  plain words (`RuleWording`), each rule's runs on its detail screen, and
  every run under Run history. It is read-only: rules are made in Sure on
  the web. A condition or action kind `RuleWording` does not know is shown
  as Sure wrote it, never dropped.
- Home shows a Cash flow card (`CashFlowCard`) under the month summary,
  for the same month and with no stepper of its own: Sure's
  `include=sankey` graph drawn by `CashFlowChart`. Subcategories are drawn
  where the card is wide enough (iPad, a wide Duo) and left off where it is
  not; only when even that does not fit does it scroll sideways, in a strip
  that does not change tabs. It is explored in place: tapping a node lights
  its flows and says its amount and Sure's percentage under the chart; a
  category with subcategories opens into them (`SankeyPart`), with "All of
  the month" to go back. Each node is a button for VoiceOver. The expand
  button on the card opens `CashFlowExplorerView` full screen: 1× fits
  the screen, pinch, or VoiceOver's zoom, zooms (1–4×, laid out
  again at each size, not scaled) and subcategories appear once there is
  room, drag moves both ways, and tapping works the same. The chart runs
  under the Duo's side strip and the home indicator, kept clear of them
  by its margins, and what is picked shows in a card over it. Done (an
  ×) and Fit to screen are toolbar items: both in the side strip on a
  Duo; on an iPhone Done top left and Fit to screen top right. The bar is kept visible, so Done does
  not scroll away. Swift lays the graph out but never
  adds it up. A graph Sure sends that the client cannot read is left out,
  and the month's figures stay.
- Plan shows a Whole month card (`BudgetOverviewCard`) under the summary:
  income, the month's budget, all spending and what no category has been
  given, read live from `GET /api/v1/budgets/{id}`. When that read fails the
  card is left out; the budget itself has its own notice.
- A Sure account's transactions screen has a "Balance and values" toolbar
  button (`AccountValuesLink`, put on by `AccountsView`). It opens
  `AccountValuesView`: the balance day by day from `/api/v1/balances` in the
  account's own currency, and the values recorded for it, added with New
  value and corrected by tapping one (`AccountValuationEditorView`). Wallet
  accounts do not get the button. Sure has no call to delete a valuation.
- A liability's balance line is turned once, in `AccountValuesStore`, so
  debt reads below zero like the account's card. A valuation is shown as
  Sure wrote it and is entered as what is owed.
- Sync status is a row in More, shown only with a Sure server
  (`SyncStatusView`): the last sync, `BankConnectionsSection`, and the
  recent syncs. It is read-only and read live, with no "sync now". Sure's
  OpenAPI document has no call that starts a sync. Its code has `POST
  /api/v1/sync`, which syncs the whole family and runs every active rule;
  the app does not use it (issue #57).
- A new account is made from sign-in: "Create an account" opens
  `SignUpView`, a setup step. It checks Sure's password rule before sending.
- A single sign-on Sure does not recognise opens
  `SSOOnboardingHandoffView` in place of sign-in: make a new account when
  the server allows it, or sign in once to the existing one to link it.
- Settings has an Account page while a Sure server is connected
  (`AccountSettingsSection`, from `\.accountManagement`): turn on AI, and
  under "Danger zone" delete the account. Deleting stays in the app because
  sign-up is in it (App Review Guideline 5.1.1(v)). It sits behind a
  `ConfirmSheet` that says what is lost. Resetting the household's data is
  not offered; it is done in Sure on the web. Nothing changes until
  Sure answers, and a deleted account ends in the same sign-out as Log Out.
- Tags (`TagsView`, in More) are Sure's tags: added, renamed and deleted
  through `TagsStore`, the delete behind a `ConfirmSheet`. A rename or delete
  is passed to open lists as a `TagChange`
  (`TransactionHistoryStoreFactory.apply`), like a `TransactionChange`.
- A Sure transaction's Merchant and Tags rows on the detail screen open
  `TransactionMerchantSheet` and `TransactionTagsSheet`; the editor pushes
  the same pickers and sends what changed with Save. Sure takes new
  merchants only as a CSV file, so the app picks from the list and adds
  none, and it cannot clear a merchant. `TransactionDetail.merchantID` and
  `tagIDs` are what make these rows editable.
- "New category…" sits at the end of every category menu
  (`TransactionCategoryChoices`, the editor). A name is asked for with
  `NameEntrySheet`, which stays up until the server takes it.
- Transfers (`App/Features/Transfers`, in More) lists what Sure has matched
  and what was marked as not a transfer. Read only: Sure documents no write
  for them.
- Imports and Exports (`App/Features/Imports`, `App/Features/Exports`) are
  rows in More under "Your data", for a connected Sure server only. An
  import is a CSV of transactions or a Sure export (NDJSON), picked with the
  system file picker and read off the main actor. Sure checks the file
  first (preflight) and the screen shows its answer; changing a setting
  discards that answer. Nothing is imported until the person confirms in a
  `ConfirmSheet`. A Sure export goes up in ordered parts
  (`ImportChunker`, never splitting a line) under one session identifier,
  so sending again carries on instead of starting over.
- An export is asked for, watched with `TransferPollingPolicy` (bounded,
  injected sleep, stopped when the screen is left), then downloaded and
  handed to `ShareLink`. Sure answers the download with a redirect: the
  file is fetched from there without the credentials sent to Sure
  (`RedirectLocationHTTPDataTransport`). The file is the person's
  financial data: it waits in `TemporaryExportFileStore`, is never logged,
  and is removed when the screen is left, on another download and when the
  session changes.

## Wallet on the device

- Explicitly authorized FinanceKit accounts remain visible alongside Sure
  accounts, marked with the Apple Wallet icon and an on-device label.
- Local access is independent of Sure login, logout, connectivity, and
  subscription state. Check system authorization on launch and foreground, and
  remove revoked accounts.
- Wallet spending summaries remain a separate preview before the first
  successful Sure connection and after logout, never a
  connected/offline/suspended reporting fallback.
- Uploading Wallet records requires separate explicit sync consent. In setup,
  allowing Wallet on the server path is that consent, and the step says so.

## Local ledger

- The local ledger is the on-device store of financial records. It belongs to
  the device, not to a Sure session: logout, entitlement loss, and a server
  change must not erase or alter it. Keep its file outside the
  `am.sure.insights` directory that logout removes.
- Features read and write it through the `LocalLedger` protocol. Only
  `WalletLedgerImporter` writes Wallet records, and it saves each set of changes
  together with its checkpoint.
- Match Wallet records by Wallet's identifier and never delete by absence. A
  missing account, a narrower authorization, or an incomplete read removes
  nothing.
- Never mirror the ledger to CloudKit or send its contents anywhere without the
  explicit upload consent that Wallet sync already requires.
- A change to a stored property needs a new versioned schema and a migration
  stage, with a test that opens a store written by the previous version.
- See `Docs/LocalLedger.md` for the current scope and known limits.

## SwiftUI and platform support

- Support the deployment targets in `Project.json`: iOS 18 and watchOS 11.
  There is no Mac app. The background extension alone targets iOS 26.
  Hosted CI test and unsigned build jobs use Xcode 26.2, so do not use SDK 27
  APIs even when a newer Xcode is installed.
- Guard newer platform APIs with the appropriate availability checks and keep
  substantial platform-specific implementations in separate files rather than
  large conditional-compilation blocks.
- Use `NavigationStack`, semantic SwiftUI controls, SF Symbols, Dynamic Type,
  localized user-facing strings, and complete accessibility labels/hints.
- Reuse `DesignSystem` tokens/components before adding hard-coded colors,
  spacing, or duplicate control shapes. Promote a reusable component when a
  second real use appears, not in anticipation of one. A line of a form is
  a `FormRow` inside a `rowGroup()`, as in the transaction and bill forms.
- Use spring-based SwiftUI animation and `sensoryFeedback` where feedback adds
  meaning. Respect Reduce Motion and avoid animation as the only indication of
  state.
- Do not add `PreviewProvider` or `#Preview` declarations in this Bitrig project.
- Keep iPhone, iPad, and Watch behavior in mind. A successful iPhone build
  alone is not sufficient validation for shared app code.

## Testing

- Use Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`, and
  `#require`) for new unit, domain, state, and API contract tests. Use XCTest
  when required for UI automation or framework interoperability.
- Mirror production ownership under `Tests/SureTests/`, for example
  `Domain/`, `Features/`, and `Infrastructure/API/`. Name files after the type
  or behavior under test.
- A behavior change requires focused tests. A bug fix should add a regression
  test that fails for the original bug whenever practical.
- Tests must be deterministic, parallel-safe, and offline. They must not access
  a live Sure server, real Keychain items, shared user defaults, notification
  permission dialogs, or a physical watch.
- API operations require representative sanitized JSON fixtures for success,
  empty, documented error, and malformed-response paths. Add pagination and
  compatibility fixtures when the operation supports them. Note the upstream
  schema/version that a fixture represents.
- Exercise state transitions and outputs rather than private implementation
  details. Use small hand-written fakes at service boundaries; avoid a broad
  mocking framework unless the standard tools become demonstrably insufficient.
- Do not use arbitrary sleeps. Inject a clock or retry policy and await
  observable completion.
- Coverage is a diagnostic, not a target to game. Prioritize financial math,
  API mapping, auth transitions, persistence boundaries, assistant routing, and
  error recovery before snapshotting simple SwiftUI layout.

## Build and validation

Release versions come from `MARKETING_VERSION` in `Project.json` (`YYYY.M`).
Keep the app, the Watch app, and the FinanceKit extension aligned, and never
rewrite `CFBundleShortVersionString` during a build. Build numbers remain
independent. `Docs/Releasing.md` has the rest, with the CI jobs and TestFlight.

Generate the project after changing `Project.json` or source layout:

```sh
xcodegen generate --spec Project.json
```

Match CI's unsigned builds when validating outside Bitrig:

```sh
xcodebuild -project Sure.xcodeproj -scheme Sure -configuration Debug \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Sure.xcodeproj -scheme 'Sure Watch' -configuration Debug \
  -destination 'generic/platform=watchOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

Run the isolated `Sure UI Host` scheme for production-view state changes; its
in-memory fixtures must not initialize live services.

Run the `Sure` scheme test action on an available iOS simulator. Run the `Sure Watch` scheme test action on a paired Watch
simulator for Watch-owned state changes. A change is not complete when tests
were not run without clearly stating why.

When adding a source directory, target, or test target, update
`.github/workflows/bitrig-native.yml` path filters and jobs. CI must observe
changes under `App/**`, `Packages/**`, `FinanceKitBackground/**`, `Shared/**`,
`Watch/**`, `Tests/**`, and `Project.json`.

Validate in proportion to the change:

- Domain/API/state change: focused unit tests plus affected app builds.
- Shared type change: app and Watch builds plus relevant tests.
- SwiftUI change: affected platform build and simulator interaction, including
  an accessibility pass.
- Project configuration change: regenerate and build every affected target.

## Issues, branches and pull requests

`CONTRIBUTING.md` has the workflow. What it means for an agent:

- Work from an issue. If there is none, ask before writing code, or open one
  when asked to. A product decision belongs in the issue, not in code that
  presumes it.
- Branch from the latest `main` as `kind/issue-slug`. Never commit to `main`,
  and never push to a branch someone else opened unless asked to.
- One change per pull request, small enough to review in one sitting. When a
  task grows, stop and propose splitting it into issues instead of widening
  the pull request.
- Open pull requests as drafts, fill in the template, and link the issue
  with `Closes #`. A pull request that needs another names it ("Stacked on
  #92") and uses that branch as its base.
- Do not merge, approve your own work, or mark a draft ready unless asked.

## Change hygiene

- Keep commits small and cohesive. Separate mechanical moves/renames from logic
  changes so behavior remains reviewable.
- Preserve unrelated user changes and avoid broad formatting churn.
- Remove dead sample code, obsolete compatibility paths, and unused model fields
  when their removal is verified; do not leave competing production/sample data
  paths without an explicit purpose.
- Never commit secrets, personal financial data, generated projects, build
  output, local settings, or `.DS_Store` files.
- Comments should explain an invariant, compatibility constraint, privacy
  boundary, or non-obvious tradeoff—not restate the code.
- Update `README.md` and this file when build steps, supported platforms,
  architectural boundaries, or upstream contract policy changes. Keep each
  subject in one document under `Docs/` and link to it instead of restating
  it; add new documents to `Docs/README.md`.

## Incremental migration rule

The current code predates several of these boundaries. Apply the rules to new
code immediately and improve touched legacy seams incrementally. Do not launch a
repository-wide rewrite solely to conform to this document. Each migration step
must preserve user-visible behavior, add tests around the seam being changed,
and leave the project buildable.
