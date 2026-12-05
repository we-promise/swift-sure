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
  2FA) and the permission steps sit on the plain ground so the sky stays special.
  Everything after Welcome follows the device's appearance: night with white
  ink in dark mode, pale mint with near-black ink in light mode
  (`SetupPalette`, and each `SureSky`'s `lightColors`). Welcome is a dark
  photo and stays dark.
- Welcome keeps the lake. The sky screens sit on `SetupCanvas`: a `SureSky`,
  a slowly drifting grainy field of Sure greens drawn with Metal. Four skies
  (`forest`, `mint`, `lagoon`, `dusk`) so steps differ; `mint` is for good
  news. It holds still under Reduce Motion and Low Power Mode, and is a still
  gradient on macOS or without Metal. No repeated photo.
- The chooser is where the sky comes in: the lake fades to the `forest` sky
  as the choice slides in.
- One green: every sky colour, and `FirstRunPalette.bright` for buttons and
  ticks, comes from the logo (leaf green 0x60A944, mint 0xD1FADF). No
  emerald or teal.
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

Done (2026-12-05), iPhone and iPad only:
- First run and setup share one full-screen cover in `ContentView`. Choosing
  on the chooser starts a `SetupStore` for that path; "Open Sure" brings the
  cover down. Closing the first setup step goes back to the chooser.
- Signing in from More, Plan, Chat or a server row starts the same setup
  (`ConnectionPresentationModifier.startSetup`).
- Screens: Subscribe (the paywall on the `dusk` sky), Server address (checked
  with `ServerProbe`), Sign in, Code, Apple Wallet, Alerts, Importing and
  Ready (`SetupImportView`, with real counts from the stores).
- Sign-in offers the single sign-on providers the server itself lists
  (`GET /api/v1/auth/sso_providers`, read by `ServerProbe` when the address
  is checked), under the server's own labels. No Apple or Google button
  unless the server has them. A server too old to list them shows none;
  passkey and API key are always there.
- Importing counts transactions from the server's own total (one small
  request), not the week the app loads; if that total cannot be read the row
  shows a tick without a number. The budgets row counts this month's budget
  categories and says so.
- After the Wallet step comes a check (`SetupWalletCheckStep`): the accounts
  Sure can read, by name, or why it did not connect with another go. The
  Wallet step itself says when iOS will not ask again (already allowed) or
  when access is off in Settings.
- After setup, `WalletAccessCheck` remembers that Wallet worked and Home
  shows `WalletAccessNotice` if access is later turned off, every account
  is unshared, Wallet cannot be read, or sync to the server stops. The app
  can only notice this while it is open; iOS sends no signal.
- Allowing Wallet in setup is the consent for syncing it to the server; the
  step's text says what is shared and with whom.
- UI host scenarios `setup-step-subscribe|server|sign-in|code|wallet|alerts`,
  `setup-import`, `setup-import-done`, `setup-sky-*`. `SetupStoreTests`.

- First run is recorded as complete only at "Open Sure" (or leaving for the
  API key screen), so quitting part-way starts it again on the next launch.

Left:
- Quitting after signing in but before the end does not come back to the
  Wallet and Alerts steps: a signed-in launch goes straight to the app.
- The Mac still signs in through the old `SignInView` sheet, and the UI host's
  sign-in tests still cover that sheet. Remove it once the Mac has setup.
- An account that must finish SSO onboarding still sees the old
  `SSOOnboardingHandoffView` inside setup.
- No UI tests drive the new screens yet. Setup's text is English only.
- Not tried with a real purchase, a real server sign-in, 2FA or real Wallet
  data: the simulator cannot buy, so setup past the paywall was checked with
  fixed data only.
- TestFlight "you won't be charged" line: waiting on Jason.

## Added 2026-12-05

- **Import plays from zero.** `SetupImportView` runs a performance over the
  real import: each row waits its turn, spins until its records are in,
  counts up with light taps, lands with a tick, then the screen turns to
  "You’re all set." with a success tap. Under Reduce Motion numbers appear
  without counting.
- **Setup survives the app closing.** `SetupResume` stores the path while
  setup is open. iOS closes the app when Wallet access is changed in
  Settings; the next launch reopens setup (a signed-in server path lands on
  the Wallet step). Reset onboarding clears it.
- **Wallet artwork** is drawn in `SetupWalletArtwork` to look like Wallet's
  cards. Apple's card art and logo are not used.
- **Buttons scroll with the step.** A step's buttons, and the paywall's
  purchase button, are the last thing in the scroll, pushed to the bottom
  when there is room. On a short screen (iPhone Duo), over the keyboard or
  at large text they follow the content instead of floating over it.
- **Reopened setup catches up.** `SetupView` reads the subscription and the
  session once when it appears, because a setup reopened at launch is made
  before either has loaded.
- **A failed demo or Wallet import can go back** to the choice.
- **Tab titles** sit in the top bar beside the actions on a narrow iPhone
  (`titleInPage("…")`), and in the page on wide screens (`PageTitle`).
- Known: `AssistantHistoryUITests` has failed since Chat became a list on
  2026-12-04; it still expects a suggestion on the first screen.
