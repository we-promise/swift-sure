# Setup flow

One continuous full-screen setup, from the first choice to "Open Sure". On
iPhone and iPad it replaces the paywall sheet and the sign-in sheet. Agreed
with Jason on 2026-12-05. The first two screens are first run
([FirstRun.md](FirstRun.md)); the code is in `App/Features/Setup`.

## Screens

Every path:

1. Welcome: artwork, one headline, one button. The only screen with the lake.
2. Choose: Apple Wallet only (tagged "Soon"), My Sure server, Try the demo.

My Sure server:

3. The subscription offer shows both prices in one row when they fit.
   Subscribers skip this step.
4. Server address: one field. `ServerProbe` checks the server answers before
   moving on. It waits 30 seconds and tries once more after a timeout or a
   refused connection: the first HTTPS request to a new Tailscale name waits
   while its certificate is issued, which has taken over 30 seconds. A
   failure says why (no such name, timed out, certificate, server error) and
   offers "Share details" (`ConnectionTroubleshooting.details`): the app
   version, the system, what the check and the last sign-in came to, and the
   kind of address, never the address itself. Settings › Developer shows the
   same details. Connect and the keyboard’s Continue key add HTTPS to an address
   without a scheme. The field hides the HTTPS prefix. When editing ends,
   the app keeps the full address that the probe received.
   Only an exact byte match counts as unchanged text.
   A redirect loop on the provider listing leaves the
   answer to the home page, and the last HTTP status a try saw is kept
   through the fallback and the retry. A check that ends after the address
   was edited or setup was closed is dropped, neither shown nor recorded.
5. Sign in with an email address and password.
   The form sits above “Sign in” and “More options” at the bottom.
   “More options” opens one sheet for single sign-on, passkeys, API keys, and account creation.
   The heading shows the validated address without the HTTPS prefix.
   It keeps the port and base path. VoiceOver identifies the server address.
   A different server, port, or base path clears the password, API key, account details, and verification code.
   The eye button reveals or hides the password.
   The app hides the password when it goes inactive or the person opens “More options”.
   “Verification code” has its own screen. "Create an account"
   opens a step for a new account on the server (`SignUpView`). A single
   sign-on the server does not recognise opens `SSOOnboardingHandoffView`
   here: make a new account, or sign in once to link the existing one.
6. Apple Wallet asks for permission to read on this device, then offers a
   separate sharing review. “Not now” and “Continue without sharing” both
   leave Wallet out of the server import. Unavailable devices skip the step.
7. “Stay informed” asks for permission to send notifications.
8. Importing: live progress for accounts, transactions, budgets and Wallet,
   with real counts. Importing and Ready scroll when the rows and buttons
   need more space than the screen provides.
9. Ready shows the import totals. On success, “Open Sure” appears
   320 milliseconds after the ring starts to settle. Reduce Motion skips that pause.

“Try the demo” loads sample data and opens Home when the import succeeds.
This skips Wallet and grants no sharing approval. If someone later chooses
to upload from the connected app, the review names the public demo and says
that other visitors may see the data.

Wallet only, once unlocked: Choose, Apple Wallet, Importing, Ready.

Signing in from More, Plan, Chat or a server row starts the same setup at
screen 3 (`ConnectionPresentationModifier.startSetup`). Errors show on the
screen where they happen, with a retry.

## Look

The rules agents must keep are in `AGENTS.md` under "Look". The reasoning:

- **The sky is for the moments** (Jason, 2026-12-05): the paywall, Importing
  and Ready. Forms (server address, sign in, code) and the permission steps sit
  on the plain ground, so the sky stays special.
- Welcome keeps the dark lake photo. Later steps use the device appearance.
  In dark mode, `SetupPalette` uses white text on charcoal. Choices, fields, plans,
  and account lists use lighter panels to stand out against the background.
  Light mode uses near-black text on pale mint. Each `SureSky` defines
  separate colors for both modes.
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
- First run ends when setup opens Home. API key entry stays in setup.
- **Setup survives the app closing.** `SetupResume` stores the path while setup
  is open. iOS closes the app when Wallet access is changed in Settings; the
  next launch reopens setup, and a signed-in server path lands on the Wallet
  step. Log Out clears it.
- Reopened setup reads the session at startup and when subscription access returns.
  During sign-in, only a new verified session for the selected server advances setup.
  Back and Cancel stop the attempt from advancing setup, even during the first refresh.
  If the person changes servers and returns to the same address, they must sign in again.
  Canceling a replacement before it commits leaves the previous session intact.
- **Sign-in offers what the server offers.** The single sign-on providers come
  from the server itself (`GET /api/v1/auth/sso_providers`, read by
  `ServerProbe` when the address is checked), under the server's own labels.
  There is no Apple or Google button unless the server has one. A server too
  old to list them shows none. Each provider gets a named button
  at the top of “More options”. The list scrolls when the buttons need more space.
- **Wallet access and server sharing are separate decisions.** An existing
  Apple grant still leads to the review. If Wallet is off, setup links to Settings.
  The review names the destination, shows each account unchecked, and explains
  family visibility, provider processing and iOS scheduling. Only “Share selected
  accounts” approves that selection. At import, setup rechecks the connection,
  permission and selected IDs. A change of server or account scope needs review.
- In Accounts, Stop remains available even if access expires. See
  [Wallet sharing and withdrawal](FinanceKitSyncArchitecture.md#sharing-and-withdrawal).
- The last row waits for the import to finish. A local Wallet count cannot confirm an upload.
  After a temporary Wallet failure, “Retry Wallet sync” retries only Wallet and refreshes the account list.
  The button stays disabled during a retry. A repair or a missing subscription needs separate action.
  Setup keeps the original import results and reports a failed refresh under Accounts.
  A busy publisher allows another try. An accepted batch still awaiting import shows a pending row.
  If the server requests repair, the row directs the person to Accounts instead of reporting a pending import.
  A later successful sync for the same connection updates the row while setup stays open.
  Both states keep “Open Sure” available without the success message or tap.
- **Importing counts what is really there.** Transactions come from the
  server's own total (one small request), not the week the app loads. If that
  total cannot be read the row shows a tick without a number. The budgets row
  counts this month's budget categories and says so.
- **Importing plays from zero.** `SetupImportView` runs a performance over the
  real import: each row waits its turn, spins until its records are in, counts
  up with light taps and lands with a tick.
  While a row waits for data, the animation reads its status directly from the setup store.
  Only a complete import gets a success tap. A partial import keeps the successful rows and identifies
  the failure. The Sure logo stays in place. If any part fails, the ring turns red
  and VoiceOver reports “Incomplete.” Under Reduce Motion numbers appear without counting.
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

## Rendering

The app and UI host share `OnboardingCover`. The sky blends from the choices
into the offer. Form steps slide across a single background.
The address, sign-in, and code forms center their fields above the main button.
Welcome starts Metal pipeline preparation off the main actor.
The sky uses one pixel per point. Text and controls retain native
resolution. Import and Ready share one Metal surface.

## Tests

The UI host scenario `smoke` runs the server and demo paths with in-memory
services. It hides the Wallet-only choice for design review. The app keeps
the Soon row. The preview menu resets the flow and selects SSO providers.
The host never needs a live account or a purchase.

### Smoke test with sample data

The [Duo screenshots](Images/setup-duo.jpg) show the welcome screen, sign-in, and a failed Wallet sync before and after the update.
The bottom row shows the offline preview in dark mode.

The [Duo walkthrough](Images/setup-walkthrough.jpg) shows each step from Welcome to Home with sample data.
Compare the [iPhone SE and Pro Max layouts](Images/setup-phones.jpg) and [both iPad orientations](Images/setup-ipad.jpg).

1. Choose “My Sure server” and select a plan.
2. Keep the sample address and sign in with the prefilled fields.
3. Verify the code, review Wallet, select Apple Card, share the selection, and allow alerts.
4. Open Sure and select “Replay welcome”.
5. Open “Preview options” and select “Preview a Wallet sync failure”.
6. Tap “Retry Wallet sync”. Make sure that the successful rows stay visible.

To test a server change, return to the address step and edit the hostname.
Make sure that both the password and the API key fields start empty.
Use “Reset sample fields” in the preview menu to restore the example server and credentials.
The preview simulates purchases, authentication, Wallet, and notifications.

`SetupStoreTests` covers the paths. The UI host has the scenarios
`setup-step-subscribe`, `-server`, `-sign-in`, `-code`, `-wallet`, `-alerts`,
`setup-import`, `setup-import-done` and `setup-sky-*`.

The `setup-sign-in-light` and `setup-sign-in-dark` scenarios check
accessibility and verify that Next on the email keyboard moves input to the
password field in setup.

The UI tests use a 360-point viewport for `setup-import-short` and
`setup-import-done-wallet-failed-short`. They scroll to the action during
import and after a Wallet failure.
The `setup-import-failed` scenario covers the accessible status and retry button when nothing loads.
The `setup-import-wallet-pending` test covers pending imports and access to Home.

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
