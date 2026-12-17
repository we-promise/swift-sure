# Setup flow

One continuous full-screen setup, from the first choice to "Open Sure". On
iPhone and iPad it replaces the paywall sheet and the sign-in sheet. Agreed
with Jason on 2026-12-05. The first two screens are first run
([FirstRun.md](FirstRun.md)); the code is in `App/Features/Setup`.

## Screens

Every path:

1. Welcome: artwork, one headline, one button. The only screen with the lake.
2. Choose: My Sure server, Apple Wallet only (tagged "Soon"), Just looking.

My Sure server:

3. Subscribe: the paywall. Skipped for subscribers.
4. Server address: one field. `ServerProbe` checks the server answers before
   moving on. It waits 30 seconds and tries once more after a timeout or a
   refused connection: the first HTTPS request to a new Tailscale name waits
   while its certificate is issued, which has taken over 30 seconds. A
   failure says why (no such name, timed out, certificate, server error) and
   offers "Share details" (`ConnectionTroubleshooting.details`): the app
   version, the system, what the check and the last sign-in came to, and the
   kind of address, never the address itself. Settings › Developer shows the
   same details. Continue takes any address, so one without `https://` is
   told what is missing. A redirect loop on the provider listing leaves the
   answer to the home page, and the last HTTP status a try saw is kept
   through the fallback and the retry. A check that ends after the address
   was edited or setup was closed is dropped, neither shown nor recorded.
5. Sign in: email and password, a passkey, or the single sign-on providers the
   server lists. A two-factor code is its own screen. "Create an account"
   opens a step for a new account on the server (`SignUpView`). A single
   sign-on the server does not recognise opens `SSOOnboardingHandoffView`
   here: make a new account, or sign in once to link the existing one.
6. Apple Wallet: one step. Allowing Wallet here means syncing it to the
   server. "Not now" skips. Skipped where the phone has no Wallet accounts.
7. Alerts: a guided step to allow notifications for urgent insights.
8. Importing: live progress for accounts, transactions, budgets and Wallet,
   with real counts. Importing and Ready scroll when the rows and buttons
   need more space than the screen provides.
9. Ready: what was imported, then "Open Sure".

Just looking: Choose, demo sign-in (the public server and sample credentials
are already filled in), Continue, Importing (sample data), Ready. No sign-in
request is sent until Continue; no Wallet or alerts step is included.

Wallet only, once unlocked: Choose, Apple Wallet, Importing, Ready.

Signing in from More, Plan, Chat or a server row starts the same setup at
screen 3 (`ConnectionPresentationModifier.startSetup`). Errors show on the
screen where they happen, with a retry.

## Look

The rules agents must keep are in `AGENTS.md` under "Look". The reasoning:

- **The sky is for the moments** (Jason, 2026-12-05): the paywall, Importing
  and Ready. Forms (server address, sign in, code) and the permission steps sit
  on the plain ground, so the sky stays special.
- **Everything after Welcome follows the device's appearance**: night with
  white ink in dark mode, pale mint with near-black ink in light mode
  (`SetupPalette`, and each `SureSky`'s `lightColors`). Welcome is a dark photo
  and stays dark.
- **The sky** is `SetupCanvas`: a `SureSky`, a slowly drifting grainy field of
  Sure greens drawn with Metal. There are four (`forest`, `mint`, `lagoon`,
  `dusk`) so steps differ; `mint` is for good news. It holds still under Reduce
  Motion and Low Power Mode, and is a still gradient without Metal.
  No repeated photo.
- **The chooser is where the sky comes in**: the lake fades to the `forest` sky
  as the choice slides in.
- **One green.** Every sky colour, and `FirstRunPalette.bright` for the main
  button and for what is done, comes from the logo (leaf green 0x60A944, mint
  0xD1FADF). No emerald or teal.
- **Little text**: one headline per screen. No entrance animations; movement
  only where it reports progress.
- **Buttons scroll with the step.** A step's buttons, and the paywall's
  purchase button, are the last thing in the scroll, pushed to the bottom when
  there is room. On a short screen (iPhone Duo), over the keyboard or at large
  text they follow the content instead of floating over it.
- **Wallet artwork** is drawn in `SetupWalletArtwork` to look like Wallet's
  cards. Apple's card art and logo are not used.

The sky's shader is Paper Shaders' Mesh Gradient (Apache-2.0), ported to Metal
for Mailussi and reused. The credit is in `SureSkyRenderer` and
[ThirdPartyNotices.md](ThirdPartyNotices.md).

## How it behaves

- **One cover.** First run and setup share one full-screen cover in
  `ContentView`. Choosing on the chooser starts a `SetupStore` for that path;
  "Open Sure" brings the cover down. Closing the first setup step goes back to
  the chooser.
- **First run is complete only at "Open Sure"** (or on leaving for the API key
  screen), so quitting part-way starts it again on the next launch.
- **Setup survives the app closing.** `SetupResume` stores the path while setup
  is open. iOS closes the app when Wallet access is changed in Settings; the
  next launch reopens setup, and a signed-in server path lands on the Wallet
  step. Log Out clears it.
- **Reopened setup catches up.** `SetupView` reads the subscription and the
  session once when it appears, because a setup reopened at launch is made
  before either has loaded.
- **Sign-in offers what the server offers.** The single sign-on providers come
  from the server itself (`GET /api/v1/auth/sso_providers`, read by
  `ServerProbe` when the address is checked), under the server's own labels.
  There is no Apple or Google button unless the server has one. A server too
  old to list them shows none. Passkey and API key are always there.
- **Allowing Wallet in setup is the consent** for syncing it to the server.
  The step's text says what is shared and with whom. It also says when iOS will
  not ask again (already allowed) or when access is off in Settings.
- **Wallet is checked straight after.** `SetupWalletCheckStep` names the
  accounts Sure can read, or says why it did not connect and offers another go.
- **Importing counts what is really there.** Transactions come from the
  server's own total (one small request), not the week the app loads. If that
  total cannot be read the row shows a tick without a number. The budgets row
  counts this month's budget categories and says so.
- **Importing plays from zero.** `SetupImportView` runs a performance over the
  real import: each row waits its turn, spins until its records are in, counts
  up with light taps and lands with a tick. The screen then turns to "You're
  all set." with a success tap. Under Reduce Motion numbers appear without
  counting.
- **A failed demo or Wallet import can go back** to the choice.
- **Wallet is watched afterwards.** `WalletAccessCheck` remembers that Wallet
  worked. Home shows `WalletAccessNotice` if access is later turned off, every
  account is unshared, Wallet cannot be read, or sync to the server stops. The
  app can only notice this while it is open; iOS sends no signal.

## TestFlight

No paywall bypass. TestFlight purchases are free in Apple's sandbox, and App
Review also runs in the sandbox, so a bypass would hide the paywall from the
reviewer. Planned: one line on the paywall in TestFlight builds saying nobody
is charged. That line is waiting on Jason.

## Tests

`SetupStoreTests` covers the paths. The UI host has the scenarios
`setup-step-subscribe`, `-server`, `-sign-in`, `-code`, `-wallet`, `-alerts`,
`setup-import`, `setup-import-done` and `setup-sky-*`.

The `setup-sign-in-light` and `setup-sign-in-dark` scenarios check
accessibility and verify that Next on the email keyboard moves input to the
password field in setup.

The UI tests use a 360-point viewport for `setup-import-short` and
`setup-import-done-wallet-failed-short`. They scroll to the action during
import and after a Wallet failure.

## Left

- Quitting after signing in but before the end does not come back to the
  Wallet and Alerts steps: a signed-in launch goes straight to the app.
- The old `SignInView` sheet is no longer reached by the app. Move the
  remaining UI tests for the sheet to setup, then remove the sheet.
- An account that must finish SSO onboarding still sees the old
  `SSOOnboardingHandoffView` inside setup.
- Setup uses English text only.
- Not tried with a real purchase, a real server sign-in, a two-factor code or
  real Wallet data: the simulator cannot buy, so setup past the paywall was
  checked with fixed data only.
- `AssistantHistoryUITests` has failed since Chat became a list on 2026-12-04;
  it still expects a suggestion on the first screen.
