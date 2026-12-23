# Sure contract baseline

## Supported upstream revision

This integration targets the merged Sure `main` revision shipped as
[`v2026.12.8-alpha`](https://github.com/we-promise/sure/releases/tag/v2026.12.8-alpha).
Backend PR #6267 merged on 2026-12-08; the release tag points to that exact commit.

- Commit: `aef866856b85be1e7047756d18484c5f57b9edbd`
- Upstream commit time: 2026-12-08T23:22:22Z
- Commit subject: `Expose merchant logo URLs in transaction and merchant APIs (#6267)`

Permalinks for the contract sources used by this baseline:

- [OpenAPI](https://github.com/we-promise/sure/blob/aef866856b85be1e7047756d18484c5f57b9edbd/docs/api/openapi.yaml)
- [Client architecture](https://github.com/we-promise/sure/blob/aef866856b85be1e7047756d18484c5f57b9edbd/docs/clients.md)
- [Transaction API](https://github.com/we-promise/sure/blob/aef866856b85be1e7047756d18484c5f57b9edbd/docs/api/transactions.md)
- [Balance-sheet controller](https://github.com/we-promise/sure/blob/aef866856b85be1e7047756d18484c5f57b9edbd/app/controllers/api/v1/balance_sheet_controller.rb)
- [Chat API](https://github.com/we-promise/sure/blob/aef866856b85be1e7047756d18484c5f57b9edbd/docs/api/chats.md)
- [AI architecture](https://github.com/we-promise/sure/blob/aef866856b85be1e7047756d18484c5f57b9edbd/docs/hosting/ai.md)

This is a deliberate compatibility pin, not a claim that Sure has a versioned
API. Backward compatibility with older self-hosted revisions is not required
yet. The app should nevertheless tolerate additive optional response fields.

The pin includes `GET /api/v1/cash_flow` and optional installation-proof
push registration. [Cash flow contract](https://github.com/we-promise/sure/blob/d4d97b8feee229c64331cc9daa3cf75c7b8a1b6b/docs/api/openapi.yaml).
Existing account, transaction, budget, balance-sheet, chat, and auth fixtures
remain additive-compatible; new summary fixtures and push-request tests cover
these operations. The merge preserves all existing GET contracts, shared schemas,
and push-registration contracts from the previously tested revision; its other
OpenAPI changes affect trade mutations, which this client does not use. This pin
is deliberate, not an older-server fallback.

The month read asks for `include=sankey` (`CashFlowSankey`, added by Sure
#3558) and draws Home's Cash flow card from it. The client reads the
`net_by_category` graph only, including the `invested` node Sure #3952 adds
for families that keep investing out of spending. It never sends `view`,
`group_by` or a date range. A graph that is missing, has a kind or basis the
client does not know, breaks its own balance, or disagrees with the month's
net savings is dropped on its own: the month's income, spending and
comparison still load, and the card says the flow is not available. Graph
income and spending are netted by category and may differ from the month's
gross totals; only net savings must agree.

## Current client policy

- Sure remains the system of record for financial data and calculations.
- The client may use every write the pinned OpenAPI document offers (product
  decision, 2026-12-05). Each area's section below says which operations it
  sends and which it leaves out. Records the document gives no write for
  (accounts, budgets, rules, transfers, holdings) stay read-only.
  Authentication/session and APNs subscription lifecycle operations may
  write infrastructure state.
- Keep endpoint clients independent of credential storage and mutable UI state.
  They receive one immutable request context from the active session.
- Prefer documented typed endpoints. Insight loading uses
  `/api/v1/insights` instead of prompting chat to return tool JSON.
- Handle collection pagination explicitly when the endpoint supports it.
- Treat preview-feature 403 responses separately from invalid credentials.
- Keep wire DTOs, financial domain types, and SwiftUI presentation types
  separate.
- Require HTTPS for configured Sure servers. Debug builds may use plain HTTP
  only for loopback development hosts such as `localhost` and `127.0.0.1`.

## Transaction writes and bills

All of this is in the pinned OpenAPI document.

- A create pairs the exact amount with the selected account’s ISO currency.
  Without `currency`, the pinned server defaults to the family currency.
  If the reply uses another currency, show the saved amount and both codes
  before closing. The write has succeeded, so there is no second Save.
- A transaction is written with a positive `amount` and a `nature` of
  `income` or `expense`. The server sets the sign. A PATCH sends only changed
  fields. Changing direction alone sends `nature` without an amount. A new
  amount includes its direction so income stays income.
- Clearing a note sends `notes: ""`. Moving a transaction sends `category_id`
  alone. The pinned controller drops a null category, so a saved category
  cannot be cleared in this editor. Only the response updates the screen.
- An annotation can leave financial fields out entirely. For split parents
  the editor locks date, amount and direction. A transfer locks amount and
  direction. The collection does not identify split children. Sure rejects
  edits to them with 422 and the client leaves the previous record intact.
- Create answers 201, or 200 when the server already has it. Delete answers
  200 with a message; 204 is accepted too.
- Categories for the picker come from `GET /api/v1/categories`, every page.
- Bills come from `GET /api/v1/recurring_transactions`, every page. `status`
  is one of `suggested`, `active`, `paused`, `inactive`, `ended`; an unknown
  status fails the read. `bill_type` is optional and an unknown one is shown
  as a plain repeating payment. An empty `recurrence_rules` means monthly on
  `expected_day_of_month`.
- The recurring transaction's optional `merchant` retains its ID and name
  even when `name` is also present. Bill matching excludes paired transfers
  and all four transfer kinds in the pinned `Transaction::TRANSFER_KINDS`
  (`funds_movement`, `cc_payment`, `loan_payment`, `investment_contribution`).
  A kind can be present without a linked transfer. Only the link controls
  the editor's amount restriction. A split parent's children carry its value.
- A bill entered by hand is posted `active` and `manual`, with a positive
  `amount`, its account, and both `last_occurrence_date` and
  `next_expected_date`, which the server requires: the next time its day
  comes round and the time before. Create answers 201.
- A 403 on a write means the credential can only read (an API key without
  the `read_write` scope). The app says so instead of "not available".
- Inline sanitized fixtures in `LedgerWritesAPIClientTests` cover these.

## Bank connection sync times

- Accounts shows when each bank feed last synced, from `GET
  /api/v1/provider_connections` (read scope). The response is one unpaginated
  `data` array.
- Sure syncs a connection as a whole. `accounts.linked_account_ids` lists the
  accounts it feeds that the caller can see (we-promise/sure#6209, PR #6348),
  and Accounts dates each of those with the connection's sync time
  (`BankConnectionAccounts`). IDs not in the account list are ignored. A
  connection with `pending_account_setup` dates nothing. When several
  connections list one account, the latest `sync.last_synced_at` wins.
  Nothing is matched by name, so an account no connection lists (one entered
  by hand) shows no time.
- Compatibility exception: the pinned revision predates the field, so it is
  decoded as optional. A server without it lists the connections as before
  and dates no account. Make it required when the pin moves past #6348.
  `linked_count` stays connection-wide and can exceed the IDs listed.
  `AccountDetail.updated_at` changes on any edit, so it is not a sync time.
- `sync.last_synced_at` is when the last sync finished. `requires_update`
  means the bank needs signing in again, which the app cannot do; it
  outranks `sync.syncing`. A `latest.status` of `failed` or `stale` is a
  failed sync. A connection with `scheduled_for_deletion` is left out.
- Read live, never cached: a downloaded copy could show a failed bank as
  fine. A 403 or 404 hides the section and the times on accounts.
- Fixtures: `provider-connections-success` (with IDs, mirroring PR #6348),
  `-without-account-ids` (the pinned shape), `-empty`, `-malformed` and
  `-malformed-account-ids`.

## Password second-factor authentication

The pinned `Api::V1::AuthController#login` responds with HTTP 401 and
`mfa_required: true` when an authenticator code is missing or rejected. The client
keeps the uncommitted login in memory, prompts for the code, and retries the same
`POST /api/v1/auth/login` with `otp_code` alongside the password and device fields.
It never commits credentials on the challenge response. Codes are cleared after
rejection, cancellation, success, or a change of login identity and are never
persisted or reported to telemetry. Passkey browser authentication remains a
separate system-managed flow. Inline sanitized fixtures in `MobileSSOTests`
and the connection state tests cover this contract at the pinned revision.

## Pinned compatibility extensions

The pinned transaction response template emits `amount_cents` and
`signed_amount_cents` as integer minor-unit fields. They are not yet listed in
the generated OpenAPI `Transaction` schema. The typed client relies on these
fields for signed display units. The pinned serializer also sends
`amount_decimal`, the exact fixed-point amount in the entry’s sign convention.
Editing uses its magnitude, preserving up to four decimal places even when
the displayed amount was rounded. Older downloads can omit it. An unchanged
amount is always omitted from PATCH. Inline fixtures in
`LedgerWritesAPIClientTests` exercise this distinction across a cache reload.

The pinned chat show operation paginates messages in ascending order. Its Pagy
9 integration reports a legacy `per_page` value that does not match the
effective page size, so the client follows the returned `page` and
`total_pages` fields rather than recalculating the last page from `per_page`.

The documented `/api/v1/budget_categories` collection omits
`actual_spending`, while the existing budget UI requires that value. The typed
client therefore paginates budgets, deliberately selects the single current
budget, paginates its category summaries, and hydrates each summary through
`/api/v1/budget_categories/{id}`. Integer minor-unit fields from those detail
responses are the lossless source for category spending and limits.

Sure serializes `Money#amount` through Rails `BigDecimal`, which may use
exponent-form decimal strings. The client accepts that lossless representation
and validates it against Sure's pinned currency registry, including BTC, DOGE,
USDC, GBX, GGP, IMP, and JEP rather than relying on Apple's platform registry,
which omits those Sure-supported codes.

Authoritative balance-sheet totals may contain sub-minor-unit precision after
Sure applies exchange rates. Those totals remain `Decimal` through the domain
and are rounded only for display; native account, transaction, and budget values
continue to use the server's integer minor units.

The FinanceKit control plane and batch protocol use a scoped supplemental pin:
[PR #3633's merge, `355648ce5d67b5b68fff5723ca5298467047e72e`](https://github.com/we-promise/sure/commit/355648ce5d67b5b68fff5723ca5298467047e72e).
The general API baseline above remains unchanged. The FinanceKit fixtures
(`Tests/SureTests/Infrastructure/API/Fixtures/financekit-*.json`) represent
protocol 2. Activation returns a plain `publisher_credential` string beside the
configuration; receipts distinguish acceptance from import and bind the full
publisher/stream/batch identity.

Publisher authentication and renewal were checked against this revision's
[OpenAPI](https://github.com/we-promise/sure/blob/355648ce5d67b5b68fff5723ca5298467047e72e/docs/api/openapi.yaml),
[batch controller](https://github.com/we-promise/sure/blob/355648ce5d67b5b68fff5723ca5298467047e72e/app/controllers/api/v1/financekit/batches_controller.rb),
and [publisher model](https://github.com/we-promise/sure/blob/355648ce5d67b5b68fff5723ca5298467047e72e/app/models/financekit_item.rb):

- Batch upload and receipt lookup use `Authorization: Bearer <publisher_credential>`,
  independently of user OAuth/API-key authorization.
- Invalid publisher credentials return HTTP 401 with
  `{"error":"publisher_unauthorized"}` (the corresponding sanitized fixture).
- Credential renewal immediately replaces the server's credential digest without
  changing generation, stream, sequence, or predecessor digest. Repair changes
  generation and stream and resets sequence continuity.
- The client locks rotation and credential installation against uploads, preserves
  pending batches on renewal, and retries a rejected foreground pass only once
  after renewing the publisher credential. Other failures do not trigger rotation.

These are offline contract checks, not proof of any particular deployment's
configuration. Adoption of the broader merged server revision still requires the
normal baseline review.

## Transaction product behavior

Transaction history uses rolling windows. Wallet transactions remain read-only.

- Account selection shows transactions belonging to that account from the
  rolling last 31 days.
- Overview Recent activity opens transactions across accounts from the rolling
  last 7 days.

Date windows must be calculated through an injected calendar/clock so boundary
behavior is deterministic and testable. The typed transaction mapping must
retain the account identifier needed for account filtering.

## Authentication baseline

Passkey sign-in follows Sure's documented public-client OAuth flow: dynamic
client registration, Authorization Code with PKCE, a validated loopback
callback, code exchange, and best-effort revocation. OAuth refresh uses
`POST /oauth/token` with the cached client ID and rotated refresh token. Refresh
is single-flight, retries the rejected request at most once, and never applies
to API-key sessions.

The selected authorization kind, canonical server URL, and credential material
are one atomic device-Keychain record. A host-bound API-key backup may sync
through iCloud Keychain, but it does not override an active device session.
Legacy credentials that were stored separately from the server URL migrate
unverified and are never sent until the user explicitly confirms the host and
the app verifies or replaces them. OAuth tokens and API keys are redacted from
errors and diagnostics.

This client uses Sure's mobile email/password device-token flow
(`POST /api/v1/auth/login` and `POST /api/v1/auth/signup`) and the pinned mobile
SSO handoff for the initial Google and Apple providers: `google_oauth2` and
`apple` respectively. The server redirects through
`sureapp://oauth/callback`; existing identities return a single-use code for
`POST /api/v1/auth/sso_exchange`, while unknown identities return a short-lived
linking code that the onboarding flow spends on `POST /api/v1/auth/sso_link` or
`POST /api/v1/auth/sso_create_account` (see "Account and sign-in" below). The
provider route opens in the
system browser, matching Sure's upstream mobile client, and the app resumes the
pending authentication when iOS delivers that callback. Mobile refreshes use
`POST /api/v1/auth/refresh` with the stable per-install device identifier.

The pinned server does not publish enabled SSO providers. Until a discovery
operation is added, administrators must configure the two provider names above;
the client treats an unavailable provider as a safe, user-visible sign-in error.

## Financial presentation invariants

The typed read-only foundation has no remaining legacy financial parser or
binary floating-point presentation bridge:

- Accounts, transactions, balance-sheet values, and budget categories retain
  integer minor units and Sure currency codes through feature state and formatting.
- Overview net worth comes from the documented `/api/v1/balance_sheet`
  operation. Native account balances are never summed as a substitute.
- Period income and spending use the server's cash-flow result in family
  currency, including Sure's exchange-rate rules.

`Double` conversions are confined to Swift Charts geometry and axis ticks.
Account charts require one reporting currency; each spending comparison
uses one currency from its explicitly labeled source. Local Wallet spending is
calculated separately on-device and is never combined with Sure data. Monetary summaries remain lossless Decimal
values. The spending comparison uses the cash-flow API; see
[its integration status](SpendingComparison.md).

## Updating the pin

Adopt a newer Sure `main` revision deliberately:

1. Record the new full commit SHA and timestamp here.
2. Review relevant OpenAPI, client, transaction, chat, authentication, insight,
   and preview-feature changes between the two pins.
3. Update sanitized response fixtures and their provenance notes.
4. Update typed DTOs, endpoints, and compatibility policy together.
5. Run contract tests plus iOS and Watch builds before committing.

Do not silently move this pin as part of unrelated feature work.

Batch validation diagnostics also follow the pinned
[`Financekit::Payload` validator](https://github.com/we-promise/sure/blob/355648ce5d67b5b68fff5723ca5298467047e72e/app/models/financekit/payload.rb).
The `financekit-batch-invalid-payload.json` fixture represents its HTTP 422
`{"error":"invalid_payload"}` response. The publisher persists only a closed set
of known validation codes, fences automatic retries, and retains the original
outbox and checkpoint until explicit repair starts a new stream. Unknown response
text is neither persisted nor displayed. These diagnostics do not identify the
specific field when upstream returns the generic `invalid_payload` code.

The client can locally inspect the retained rejected batch for common event
violations, without retrying or modifying it. The synthetic
`financekit-booked-missing-posted-at.json` fixture demonstrates a booked record
whose optional FinanceKit posting date is absent: the current Swift mapping
omits `posted_at`, while the pinned validator requires it for `booked`. Diagnostics
identify an event index, field, and rule only. They also check text limits using
Unicode code points (Ruby string semantics), supported statuses, capture-relative
dates, and duplicate identities. This inspection is partial and does not replace
server validation; lack of a local finding is not a claim that the payload is valid.
Do not substitute transaction dates for missing posting dates, reclassify booked
records, or drop financial records to make this contract mismatch disappear.

Wallet consent is now a persisted client preference, with existing configured
publishers migrated from their already-recorded consent. Withdrawing consent stops
local delivery before remote disconnection. A failed disconnection retains a
revoked configuration for retry, and the off choice survives relaunch. The pinned
`DELETE /api/v1/financekit/connections/{id}` operation explicitly retains imported
history. Upstream `main` was also checked for this change and still exposes no
FinanceKit-specific transaction deletion option. The confirmation dialog therefore
explains that deletion is unavailable rather than deleting accounts, resetting a family, or guessing
at a transaction filter. Supporting that choice requires a documented server
operation scoped to Wallet-ingested records.


Wallet account presentation uses the pinned FinanceKit connection detail operation
(`GET /api/v1/financekit/connections/{id}`, every page). Its mapping `source_id`
and nullable `account_id` link on-device Wallet accounts to canonical Sure accounts;
account names and balances are never used as identity. Only a mapping to an account
actually present in the validated account collection suppresses a local card.
Source identity is retained in the existing authenticated account cache, survives
stopping uploads, and is cleared with that cache on logout. The client labels these
canonical cards “Apple Wallet” and uses the Wallet icon; the generic account API
currently omits FinanceKit institution provenance. This is a client presentation
label, not a mutation of server institution data or the source's institution name.

Sure's pinned `Financekit::Mapping.balance` stores CreditCard debit balances as
positive debt and credit balances as negative overpayments. The upload keeps this
contract unchanged. `FinanceAccount.balance` retains the server value; account
cards render liabilities with their sign inverted exactly once in Decimal, so debt
appears negative and overpayments positive, matching the local Wallet convention.
Assets preserve their signed balance (including overdrafts). Older cached cards
infer liability presentation from their existing account kind until refreshed.
Net worth still comes exclusively from Sure's balance-sheet endpoint.

### OAuth registration name

Dynamic registration uses `Insights for Apple`. This name is accepted by the
pinned registration contract and avoids the reserved `Sure` word rejected by
[upstream registration hardening](https://github.com/we-promise/sure/commit/ba4086fd6be26c28b8c7f618a7d9a0b6c3fc5fde). The registration payload,
redirect URI, scopes, and PKCE flow remain those of the pinned contract. Cached
client IDs remain valid and are not discarded. The OAuth HTTP client tests assert
the registration name and sanitize recognized protocol failures without exposing
server descriptions.

### Insight acknowledgment extension

The read contracts above remain pinned. User-requested acknowledgment adds
`PATCH /api/v1/insights/{id}/acknowledge`, added to Sure in
[we-promise/sure#4782](https://github.com/we-promise/sure/pull/4782) and merged
on 2026-11-07, after the general pin above. A server without it rejects the
write and the insight stays. See [dismissing an insight](InsightAcknowledgment.md).
A `204` commits the dismissal; rejected or unsupported writes never become local
successes. Existing `active`/`read` insight-list fixtures remain unchanged.

## Investments

Holdings, trades, securities and security prices follow the copy of Sure's
OpenAPI document that this work was given on 2026-12-05. Whether the general
pin above already has `GET /api/v1/securities` and `GET
/api/v1/security_prices` was not checked. On a server without them the
security's facts are absent and its price history says it failed; the
holdings and trades still show.

- Every list is read across every page, 100 at a time, and none of it is
  taken unless the pages add up to the promised total.
- Holdings come from `GET /api/v1/holdings` with `start_date` 31 days back,
  and `account_id` for one account. Each holding carries a `date`, so each
  account keeps only its latest day. An account whose last holding is older
  than 31 days shows none.
- A holding's `price` is documented as formatted text, and `amount` and
  `avg_cost` are strings of the same kind. The app shows all three as sent
  and never calculates with them, so it shows no totals: the API gives none.
  `qty` is read as an exact decimal and a `qty` that is not one fails the
  read.
- Trades come from `GET /api/v1/trades` with `start_date` 365 days back. A
  trade's `price` and `amount` are shown as sent. `security` and `category`
  may be null.
- A new trade posts `trade` with `account_id`, `date`, `type` (`buy` or
  `sell`), `qty`, `price`, and either `security_id` or `ticker`. `qty` is
  positive; `type` carries the direction. The app does not send `fee`,
  `currency`, `manual_ticker`, `amount`, or the other trade types. Create
  answers 201 with the transaction schema, not the trade schema, so the
  list is read again.
- An edit patches `date` and `notes`, and `type`, `qty` and `price` together
  only when one of them changed. Update answers 200 with the trade. Delete
  answers 200 with a message.
- The trade schema has no field for buy or sell. The app reads it from
  `investment_activity_label` when that says "Buy" or "Sell", otherwise from
  the sign of `qty`, taking shares sold to be negative. That sign is not in
  the OpenAPI document and was not checked against a server; it only chooses
  what a row says and what the edit form opens on.
- A security's `kind` is `standard` or `cash`; an unknown kind fails the
  read. Prices come from `GET /api/v1/security_prices` with `security_id`
  and `start_date` 90 days back. `price_amount` is the exact decimal and the
  only price the chart uses; a price for another security fails the read.
  Prices in a currency other than the latest price's are left out.
- All of it is read live, never cached. A 403 on a write means the
  credential can only read.
- Inline sanitized fixtures in `InvestmentsAPIClientTests` cover these.

## Bill edits, rules and the budget overview

Checked against the OpenAPI document on 2026-12-05. All three are live reads
and writes through `CachedFinanceRepository`: nothing here is cached, and
nothing is shown ahead of the server's answer.

- **Bill edit.** `PATCH /api/v1/recurring_transactions/{id}` documents six
  fields: `status` (already used to track and stop tracking),
  `expected_day_of_month`, `next_expected_date`, `payment_url`, `autopay` and
  `notes`. It does not take the name, amount, currency or account, so the
  editor shows those without offering them for change. Only changed fields are
  sent. A new day is sent with the `next_expected_date` that follows from it.
  Emptied notes are sent as `null`; an emptied link as an empty string, which
  is how the description says to clear it. The `200` answer is the bill and
  replaces the one on screen.
- **Bill delete.** `DELETE /api/v1/recurring_transactions/{id}` answers `200`
  with a message. `403` is a credential without write scope and `404` a bill
  that is already gone; both are reported and the list is left as it was.
- **Rules.** `GET /api/v1/rules`, `GET /api/v1/rules/{id}` and
  `GET /api/v1/rule_runs` (optionally with `rule_id`) are read on every page
  at `per_page=100`. These collections carry their page block under `meta`
  (`current_page`, `total_pages`, `total_count`, `per_page`), not under
  `pagination`; an empty collection may report zero pages or one.
  `condition_type`, `operator` and `action_type` are plain strings in the
  description with no list of values, so the client keeps them as written and
  the wording for the kinds it knows is a presentation courtesy. An unknown
  kind is shown with underscores as spaces. An unknown run `status` or
  `execution_type` is kept as written too. Missing required fields, a negative
  count or a run for a rule other than the one asked for fail the read. The
  description has no rule writes and the app makes none. `GET /api/v1/rule_runs/{id}` is not used: the list carries the
  same record.
- **Names for rules.** A rule stores a category, merchant or tag by ID. The
  names come from `GET /api/v1/categories` (paginated),
  `GET /api/v1/merchants` and `GET /api/v1/tags` (both plain arrays). Any of
  the three that cannot be read is left out and the rule is worded without
  that name; this is the one deliberate degraded read here, and
  `RulesAPIClientTests` covers it.
- **Budget overview.** The Plan tab already reads each category through
  `/api/v1/budget_categories/{id}` (see above). What it lacked is on
  `GET /api/v1/budgets/{id}`: `expected_income_cents`, `actual_income_cents`,
  `budgeted_spending_cents`, `actual_spending_cents` and
  `available_to_allocate_cents`. None is required by the description, so each
  is optional and a missing one is left off the card, not shown as zero.
  Values keep the server's sign; a negative amount left to allocate is worded
  as categories having been given more than the budget. `rolled_over_amount`
  and `available_to_spend` on a budget category are not shown: they would
  change the cached budget record for a detail the category rows do not need.
  The description has no budget writes and the app adds none.

## Account values and sync status

Read from the OpenAPI document as of 2026-12-05. Everything here is read and
written live, never cached.

- Balance history is `GET /api/v1/balances` with `account_id`, `currency`
  (the account's own), `start_date` and `end_date`, every page. A point is
  `balance_cents` on its `date`. A record for another account, another
  currency or a day outside the window fails the read. Sure holds debt as a
  positive balance; the app turns it once for display.
- Recorded values are `GET /api/v1/valuations` with `account_id`, every
  page. `Valuation.amount` is documented only as a string and has no
  minor-unit field. A bare number is read exactly; anything else is shown
  as Sure wrote it and is never parsed, because its separators depend on
  the currency. An edit of such a value starts from an empty amount.
- A value is recorded with `POST /api/v1/valuations` (`valuation.account_id`,
  `amount`, `date`, and `notes` when there is one). 201 and 200 are both
  success. `upsert` only changes the status code and is not sent.
- A value is corrected with `PATCH /api/v1/valuations/:id`. Sure wants
  `amount` and `date` together, so both are always sent, with `notes` (empty
  to clear it). There is no documented way to delete a valuation.
- `GET /api/v1/accounts/:id` returns the same `AccountDetail` as the list,
  so the app does not call it.
- Sync status is `GET /api/v1/syncs/latest` (`data` is null before the first
  sync) and the first page of `GET /api/v1/syncs` at `per_page=100`, whose
  pagination is under `meta`. The history only grows, so later pages are not
  walked; the screen says when Sure has more. The document does not state
  the list's order: the app sorts the page by `created_at`. A status outside
  `pending`, `syncing`, `completed`, `failed`, `stale` fails the read. Syncs
  with a `parent_id` are left out of the list when their parents are on it.
- The OpenAPI document has no operation that starts a sync, so the app has
  no "sync now". Sure's code does route `POST /api/v1/sync`
  (`Api::V1::SyncController#create`, write scope, 202): it syncs the whole
  family, applies every active rule and auto-matches transfers. It is not in
  the document, cannot target one connection, and is not used (issue #57).
- Inline sanitized fixtures in `AccountValuesAPIClientTests` cover these.
## Account and sign-in

These follow the OpenAPI document at the pinned revision. Contract tests with
inline, made-up fixtures are in `MobileAccountCreationTests` and
`UserAccountAPIClientTests`; state tests are in `SureConnectionTests` and
`AccountManagementStoreTests`. None of them reaches a server.

- **Sign up.** `POST /api/v1/auth/signup` sends `user` (`email`, `password`,
  and `first_name` / `last_name` when given), the full `device` object and
  `invite_code` when given. `201` returns the same tokens as a login and is
  committed the same way: one Keychain record with the server URL and the
  mobile-device token source. The client checks the documented password rule
  (eight characters, mixed case, a number, a symbol) before sending. `422`
  shows up to three of the server's own validation sentences; `403` says an
  invite code is needed. Sign-up is gated like every other way in.
- **Linking a single sign-on.** `POST /api/v1/auth/sso_link` sends
  `linking_code`, `email` and `password`. `400` is an expired hand-off, `401`
  a rejected email or password, `403` an identity an administrator removed.
  The request has no field for an authenticator code, so a `401` with
  `mfa_required` cannot be answered: the client says so and commits nothing.
- **A new account from single sign-on.** `POST /api/v1/auth/sso_create_account`
  sends `linking_code` and any names, and is offered only when the callback
  said `allow_account_creation=true`. `400` and `401` are an expired
  hand-off, `403` means creation is off, `422` carries `errors`.
- A failed link or creation keeps the hand-off open for another try; any other
  sign-in, or going back, drops it. Neither request carries device details:
  the linking code was issued to the provider route, which already sent this
  install's device identifier, and the tokens refresh with it. The callback's
  `has_pending_invitation` is parsed and not used; the contract does not say
  what follows from it.
- **AI.** `PATCH /api/v1/auth/enable_ai` has no body and returns
  `user.ai_enabled`, which is what Settings shows. The contract has no read of
  this setting on its own and no way to turn it off, so the row starts as
  "Turn on AI" and the app keeps no copy of the answer.
- **Reset.** `DELETE /api/v1/users/reset` is not used: wiping the
  household is left to Sure on the web (product decision, 2026-12-08).
- **Delete.** `DELETE /api/v1/users/me` is confirmed only by `200` with a
  `message`. The app then runs the Log Out path: session, credentials and
  downloaded server data go; the local ledger and Wallet stay. `422` leaves
  everything as it was.
- These account calls go through `GatedAccountManagementClient` and the
  gated transport. They are never cached, queued or retried.
## Tags, merchants, new categories and transfers

All of this is in the pinned OpenAPI document. Inline sanitized fixtures in
`TransactionEnrichmentAPIClientTests` cover it.

- Tags come from `GET /api/v1/tags`, one unpaginated array. `POST
  /api/v1/tags` answers 201, `PATCH /api/v1/tags/:id` 200 and `DELETE` 204.
  The client sends a name only; the server picks the colour and keeps it on
  a rename.
- A transaction's tags are set with `tag_ids` on `POST` and `PATCH
  /api/v1/transactions`. Left out, the tags stay; `[]` clears them. The
  editor sends `tag_ids` and `merchant_id` only when the person changed them,
  so an edit of a downloaded transaction never drops what it did not show.
- Merchants come from `GET /api/v1/merchants`, one unpaginated array. `POST
  /api/v1/merchants` is a multipart CSV import, not a way to add one, so the
  client does not use it. `merchant_id` is documented as a UUID with no way
  to clear it, so the client sets a merchant and never sends `null`.
- `POST /api/v1/categories` answers 201. The client sends `name` alone:
  colour, icon and parent are left to the server. A 422 is shown as a name
  the server did not accept.
- `GET /api/v1/transfers` and `GET /api/v1/rejected_transfers` are read on
  every page. `status` is `pending` or `confirmed`; an unknown one fails the
  read. An unknown `transfer_type` is shown as a plain transfer. Money comes
  from `amount_cents` (never negative on a transfer, signed on each side).
  The fee fields are strings with no minor-unit form and are not shown. The document has
  no write for either, so the screen is read only.
- These are read live, never cached, like transactions and bills.
## Imports, exports and family settings

Read from the OpenAPI document at the pinned revision. All calls are live:
none is cached.

| Operation | Use |
| --- | --- |
| `GET /api/v1/imports` | The list, every page (`per_page=100`). Its page block says `current_page`, not `page`. |
| `GET /api/v1/imports/{id}` | Status and row counts. `configuration` and `verification` are not read. |
| `GET /api/v1/imports/{id}/rows` | Rows with their errors, one page of 100 at a time. `mappings` is not read. |
| `POST /api/v1/imports/preflight` | Checks a file. `200` with `valid`, counts, `headers`, `errors`, `warnings`. |
| `POST /api/v1/imports` | Uploads a CSV with `publish: "true"`. `201`. |
| `POST /api/v1/import_sessions` | Opens a `SureImport` session with `client_session_id` and `expected_chunks`. `201`. |
| `POST /api/v1/import_sessions/{id}/chunks` | One part: `sequence` (from 1), `client_chunk_id`, `raw_file_content`. `201`. |
| `POST /api/v1/import_sessions/{id}/publish` | Starts processing. `202`. |
| `GET /api/v1/import_sessions/{id}` | Polled until `complete` or `failed`. |
| `GET /api/v1/family_exports`, `/{id}` | The list (every page) and one export's status. |
| `POST /api/v1/family_exports` | Queues an export. No body. `202`. |
| `GET /api/v1/family_exports/{id}/download` | `302` to the file. `409` means not ready. |
| `GET /api/v1/family_settings` | Read-only. Its `date_format` is the first date format offered for a CSV. |

- Every body is JSON, with the file as text in `raw_file_content`. The
  contract documents multipart beside it for sessions and preflight, but
  names no file field for `POST /api/v1/imports`, so a binary file (a PDF
  statement) cannot be sent and is not offered.
- The app starts `TransactionImport` and `SureImport` only. The other kinds
  are listed and shown. Trade columns, `rows_to_skip`, `entity_type` and
  the `amount_type_*` fields are not sent.
- A CSV is at most 10 MB; so is one part of a Sure export. The app cuts
  parts at 8 MB, on line breaks, in file order: Sure requires that earlier
  dependencies carry lower sequence numbers.
- Idempotency: one `client_session_id` per picked file, and
  `client_chunk_id` is that identifier with the sequence. Sending again
  reopens the same session and skips the sequences Sure already lists.
- There is no call to publish, revert or delete an existing import. A
  `422` or `500` from `POST /api/v1/imports` can leave an unpublished
  upload behind (`import_id` in the error); the app reloads the list and
  points to Sure on the web. The error's `import_id` is not read.
- The download's redirect is not followed with credentials. The app reads
  `Location`, requires HTTPS (or the server's own origin), and fetches the
  file with no `Authorization` or `X-Api-Key` header, still through the
  access gate. On the free demo host a file kept on another host is
  therefore refused by the gate.
- An unknown import, session or export `status` is a decoding failure, not
  a guess.


## Merchant logos

The released revision above adds nullable `logo_url` to `Merchant` (nested in transaction
index/show/write responses) and `MerchantDetail` (merchant index/show/import).
Uploaded logos use `GET /api/v1/merchants/{id}/logo`, serving the 128-pixel
WebP variant with normal API read authentication and merchant visibility checks.
The URL has a blob-checksum version query and does not expire. Responses are
privately cached and vary by API authorization. The backend can also return
provider/Brandfetch URLs, but the Apple client never fetches them: only the
committed server's authenticated logo route is eligible. Missing or inaccessible
logos are `null`.
No website or merchant-name lookup is performed by the client.

Both DTOs decode an optional string. Missing/null logos and unusable URL strings
produce the existing category-symbol fallback; a wrong JSON type still fails contract
decoding. Mapping carries admitted HTTPS URLs through `TransactionRecord`,
`TransactionDetail`, `TransactionMerchant`, and downloaded snapshots. Wallet does
not supply artwork. Transport/cache/privacy behavior is in `Architecture.md`.

`transactions-page-1.json`, `TransactionEnrichmentAPIClientTests`, and
`MerchantLogoLoaderTests` cover the new field, authenticated image delivery and rejection of third-party URLs before transport.
Fixtures use the released checksum-versioned route; external URL decoding remains
covered without implying that those URLs may be fetched.
