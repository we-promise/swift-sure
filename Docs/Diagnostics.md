# iOS diagnostics

The iPhone and iPad app uses the Sentry Cocoa SDK 9.29.2 for crash reports and
a fixed set of app diagnostics. Watch does not initialize Sentry. The
rules agents must keep are in `AGENTS.md` under "Diagnostics"; the App Privacy
label is worked out in [SentryAppPrivacy.md](SentryAppPrivacy.md).

## The switch

Diagnostics is on by default. It is turned off under **More → Settings →
Privacy → Crash reports**. This device keeps the choice across launches,
server changes, logout and account deletion, independently of usage analytics.
A failed cleanup and its retry also preserve the choice.

Opting out stops collection, flushes what is queued and uninstalls the crash
handler. It does not delete events Sentry already received.

## What is sent

- Crash reports.
- Two log records: `app.launched`, once per process launch, and
  `cleanup.failed`, whose only attribute is a fixed `operation` naming the
  local cleanup step that failed after a Sure session ended
  (`offline_responses`, `wallet_publisher_disconnect`,
  `wallet_background_delivery` or `app_data_reset`).
- `transactions.load_failed`, when a transaction history load reaches the
  "Couldn't load transactions" state. Its tags and grouping fingerprint hold
  only a fixed source (`sure` or `wallet`), scope (`account`,
  `recent_activity` or `all_activity`) and failure category. A cancelled
  request, or one recovered with downloaded transactions, creates no issue.
- `budgets.load_failed`, on a failed budget read, with a fixed failure
  category and whether downloaded data remains available.
- `wallet.sync_failed`, on a Wallet sync failure, with fixed operation and
  failure categories. A rejected batch may also carry a known protocol
  rejection, validation field and validation rule. Pending imports, lock
  contention and cancelled work are not failures.
- `server.check_failed`, when no Sure server answers at the address given in
  setup. It carries a fixed failure (`invalid_address`, `subscription`,
  `offline`, `host_not_found`, `cannot_connect`, `timed_out`, `certificate`,
  `server_error`, `sign_in_gateway`, `moved_address` or `unknown`), the number
  of tries and the last HTTP status. `sign_in_gateway` and `moved_address`
  mean something in front of Sure answered instead of it
  ([ReverseProxies.md](ReverseProxies.md)); the gateway's or the new
  address's host is never sent.
  A check the person cancels creates no issue.
- `sign_in.failed`, when a sign-in does not go through, with a fixed method
  (`password`, `passkey`, `provider`, `api_key`, `sign_up`, `link_account` or
  `create_account`), a fixed failure (`SignInFailure`) and the HTTP status
  when Sure sent one. `permission` means the credentials were accepted
  but lack access, such as an API key without the read scope. A request for
  a two-factor code is not a failure; a code Sure turns down is
  (`second_factor_rejected`). A sign-in that succeeds is recorded once it is
  saved, before the analytics identity is reset for the new connection.
- A server check that ends after the address was edited or setup was closed
  is dropped: it is neither shown nor recorded.

Sentry adds app, device and OS metadata and an installation-scoped identifier.

No Sure IDs, server addresses, financial values, account or transaction
details, credentials or conversation text are passed to diagnostics.

## What is switched off, and why

Every automatic collector is off, because Sentry's defaults would capture data
this app must not send:

- Network tracking, network breadcrumbs and failed-request capture would
  record self-hosted Sure server addresses.
- Screenshots, view-hierarchy capture and session replay would record account
  balances.
- Swizzling, automatic breadcrumbs, user-interaction tracing and performance
  tracing are not needed for this vocabulary.
- Release-health session tracking, watchdog-termination tracking and app-hang
  tracking are off, and `sendDefaultPii` is false.

A `beforeSendLog` hook drops any log outside the two messages above, and
`beforeSend` clears the user, request, breadcrumb and server-name fields from
issue events, crashes included.

## Where the DSN comes from

The DSN is never committed.

| Build | Source |
| --- | --- |
| Local iOS Debug | `Config/Debug.local.xcconfig` (ignored). |
| Bitrig TestFlight archive | `Config/Release.local.xcconfig` (ignored). |
| GitHub TestFlight job | The `SURE_SENTRY_DSN` repository secret, passed on the `xcodebuild archive` command line. |
| Pull-request and simulator CI | None. The DSN stays empty. |

In an xcconfig file write the DSN as `https:/$()/KEY@HOST/PROJECT_ID`. The
`$()` stops xcconfig from reading the URL's double slash as a comment, and
expands to `https://` in the app.

**A missing DSN is a no-op, not an error.** Diagnostics reports as
unavailable, the SDK never initializes and the build still succeeds; the
GitHub archive step logs a warning. The same goes for a DSN that is not HTTPS,
lacks its public key, carries the deprecated DSN secret, or carries a query or
fragment: all are rejected. Test hosts never initialize the SDK.

Use the project's public client DSN, never an auth token or an internal
integration key. A DSN ships inside the app bundle, so keeping it in a secret
limits casual scraping of this public repository; it is not confidentiality.
If it is abused, rotate it in Sentry and use that project's inbound filters
and rate limits. A fork or self-hosted distribution can set its own
`SURE_SENTRY_DSN` secret, pass the build setting to `xcodebuild`, or leave it
unset to ship without diagnostics.

Publish the App Privacy label ([SentryAppPrivacy.md](SentryAppPrivacy.md))
before enabling a release DSN.

## Symbols

A DSN enables reports. It does not symbolicate crash frames; that needs the
matching dSYM uploaded with an auth token that stays out of the app build.

**GitHub TestFlight.** The workflow uploads the Release archive's dSYMs before
exporting to App Store Connect. When `SURE_SENTRY_DSN` is set, also set a
`SENTRY_AUTH_TOKEN` repository secret with access to the `chancen` /
`swift-sure` Sentry project and CI symbol-upload permission. The workflow uses
Sentry's DE endpoint. A fork can set the `SENTRY_URL`, `SENTRY_ORG` and
`SENTRY_PROJECT` repository variables instead. A DSN without an upload token,
an archive without dSYMs, or any other failure in the symbol step raises a
GitHub Actions warning and the TestFlight upload carries on; that build may
lack symbolication in Sentry. With no DSN the symbol step is skipped.

**Bitrig TestFlight.** Bitrig uploads do not run that step. Save the matching
archive's dSYMs and upload them with `sentry-cli debug-files upload`.

**Debug build on a physical device.** The generated `Sure` scheme has a
post-build action, `Scripts/upload_local_sentry_symbols.sh`.

1. `brew install getsentry/tools/sentry-cli`
2. Provide a token through `SENTRY_AUTH_TOKEN` in the build environment, or an
   ignored `.sentryclirc` in the project root containing `[auth]` and, on the
   next line, `token=<your token>`.

The action looks for `sentry-cli` on the build's `PATH` first, then checks
the usual Homebrew directories. It uses the DE endpoint and
`chancen` / `swift-sure` unless `SENTRY_URL`,
`SENTRY_ORG` and `SENTRY_PROJECT` say otherwise. Without the CLI or a token the
build still runs and still reports, but frames may stay unsymbolicated.

A Debug build that contains `Sure.debug.dylib` needs that image's DWARF inside
`Sure.app.dSYM`; the action checks for it before uploading. Rebuild and run
after setting uploads up, then check that a new Sentry event's image UUID
matches the uploaded dSYM. A new build has a new UUID and cannot symbolicate an
event from an older build.

Reference: https://docs.sentry.io/platforms/apple/guides/ios/
