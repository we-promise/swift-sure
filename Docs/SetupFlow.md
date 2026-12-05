# Setup flow

The plan for replacing first run, the paywall sheet and the sign-in sheet with
one continuous full-screen setup. Agreed with Jason on 2026-12-05.

## Screens

Every path:
1. Welcome: artwork, one headline, one button. The only screen with the lake.
2. Choose: My Sure server, Apple Wallet only (tagged "Soon"), Just looking.

My Sure server:
3. Subscribe: the paywall. Skipped for subscribers.
4. Server address: one field; checks the server answers before moving on.
5. Sign in: email and password, or Apple, Google or passkey. A 2FA code is
   its own screen.
6. Apple Wallet: one step. Allowing Wallet here means syncing it to the
   server. "Not now" skips. Skipped where the phone has no Wallet accounts.
7. Notifications: a guided step to allow alerts for urgent insights.
8. Importing: live progress for accounts, transactions, budgets and Wallet,
   with real counts.
9. Ready: what was imported, then "Open Sure".

Just looking: Choose, Importing (sample data), Ready.
Wallet only, once unlocked: Choose, Apple Wallet, Importing, Ready.

Sign-in from More or Plan reuses screens 3 to 9. Errors show on the screen
where they happen, with a retry.

## Look

- The sky is not on every screen (Jason, 2026-12-05). Use it for the moments:
  Importing and Ready, and at most one more. Forms (server address, sign in,
  2FA) and the permission steps sit on plain night so the sky stays special.
- Welcome keeps the lake. The sky screens sit on `SetupCanvas`: a `SureSky`,
  a slowly drifting grainy field of Sure greens drawn with Metal. Four skies
  (`forest`, `mint`, `lagoon`, `dusk`) so steps differ; `mint` is for good
  news. It holds still under Reduce Motion and Low Power Mode, and is a still
  gradient on macOS or without Metal. No repeated photo.
- The sky's shader is Paper Shaders' Mesh Gradient (Apache-2.0), ported to
  Metal for Mailussi and reused; the credit is in `SureSkyRenderer` and
  `Docs/ThirdPartyNotices.md`.
- Little text: one headline per screen. No entrance animations; movement only
  where it reports progress.
- Sure green (`FirstRunPalette.bright`) for the main button and for what is
  done.

## TestFlight

No paywall bypass. TestFlight purchases are free in Apple's sandbox, and App
Review also runs in the sandbox, so a bypass would hide the paywall from the
reviewer. Planned: one line on the paywall in TestFlight builds saying nobody
is charged.

## State

Done:
- `App/Features/Setup`: `SetupCanvas`, `SetupImportItem`, `SetupImportRow`,
  `SetupImportView`, `SureSky`, `SureSkyRenderer`, `SureSkyView`. This is a sample of the look, shown with fixed data in
  the UI host scenarios `setup-import`, `setup-import-done` and
  `setup-sky-forest|mint|lagoon|dusk`. It is not
  wired into the app. On a phone: More, Settings, Diagnostics, "Preview setup
  screen" plays it with made-up numbers.

Left:
- Jason to approve the look from the sample.
- The flow itself (a store with the steps above), then screens 1 to 7 and 9
  in the new look, then real import progress, then routing sign-in from More
  and Plan through it, then removing the old first-run cover and sign-in
  sheet.

Next step: build the flow store and the Choose and Server address screens.
