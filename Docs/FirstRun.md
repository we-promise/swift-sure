# First run

On a fresh iPhone or iPad install with no configured Sure connection, the app
opens full screen before the tabs. The first two screens introduce Sure and
let the person choose a setup path
([SetupFlow.md](SetupFlow.md)). Both share one full-screen cover in
`ContentView`.

1. **Intro.** A calm lake photo with a tilted stack of glossy chart cards, one
   headline ("See where your money went this month."), one button ("Get started").
2. The “Get started” heading and three choices sit near the bottom.
   The back button returns to the intro. The choices always follow this order.

| Row | Tag | What it starts |
| --- | --- | --- |
| Apple Wallet only | Free, or "Soon" while held back | The system FinanceKit sheet, through `AppleCardConnectionStore.connect()`. Granting access starts setup's Wallet path. |
| My Sure server | The price, a free trial, or "Included" | Subscribe, enter the address, sign in, optionally read Wallet and review which accounts to share, choose alerts, and import. |
| Try the demo | None | Setup's free demo path on `https://demo.sure.am` with sample data. It grants no Wallet or file upload permission. |

Details that are easy to get wrong:

- **Wallet without a Sure server is held back.** See the last section. The row
  is tagged "Soon" and cannot be chosen unless `WalletOnlyAccess` is open.
- **Declining Wallet** ("Don't Share") keeps the person on the choices. The
  Wallet row then says it was not shared and can be allowed in Settings; the
  other two rows stay open.
- **No Wallet accounts on the device** (`walletAvailable` is false): the Wallet
  row is greyed out, tagged "Not available", and says what to add in Wallet.
- **The server row never hard-codes a price.** `FirstRunServerOffer` is
  resolved from `SubscriptionAccessStore` each time the row is drawn: the
  monthly plan's App Store display price, the free trial only while this Apple
  Account can still use it, "Included" when a subscription is already active,
  and "Needs a subscription" until plans load.
- **The demo needs no entitlement.** Authentication and reads still go through
  `BackendAccessGate`, which limits free backend traffic to the canonical HTTPS
  demo host.
- **First run is complete only when setup ends.** `sureFirstRunCompleted` is
  stored when setup opens Home. If the person quits during setup, the app
  resumes setup on the next launch. Closing the first setup step returns to
  the choices.

`FirstRunStore` owns the step, the three outcomes and the Wallet request.
`ContentView.beginSetup(after:)` turns an outcome into a `SetupStore` for that
path.

## Copy

All copy is in `App/Resources/FirstRun.xcstrings` (English and Spanish) and is
resolved by `FirstRunCopy`, which also builds the three rows. There is one copy
direction; the earlier A/B/C variants and their `-sureFirstRunVariant` launch
argument were removed with the swipeable pitches.

## Replaying it

Launch arguments, in the scheme's **Arguments Passed On Launch**:

```text
-sureFirstRunAlwaysShow YES       # show even after completion or sign-in
-sureFirstRunRegion UK            # US, UK or other
```

Debug builds also show a slider button in the top corner that switches region
in place.

## Regions

`FirstRunRegion` resolves from the device locale (US, UK, other) and selects a
`FirstRunMarket`: the Wallet sources named on the Wallet row, the products
listed when Wallet is unavailable, and the showcase artwork
(`FirstRunShowcase`). Every region currently returns the same US content. To
localize a market, add a `FirstRunMarket` for it in
`FirstRunMarket.market(for:)`.

## Artwork and backdrop

The intro's chart cards (this month's spending against last month's, and the
three largest categories) are drawn natively from `FirstRunShowcase` sample
figures, the equivalent of marketing screenshots. They are labeled as an
illustration for VoiceOver and never shown as account data.

The icon spells Sure, so it stands alone above the headline.
The intro reserves space for the cards from the first frame.
The spending card starts to appear after 450 milliseconds. The curve and
comparison follow at 750 milliseconds. The three categories start to appear
at 1.2, 1.4 and 1.6 seconds. A light tap marks the
card and a softer tap marks each category on supported devices.
With Reduce Motion, the intro shows all the cards immediately without
motion or taps.

On short displays, the cards leave more sky above them. As the iPhone Duo
folds or unfolds, the visible cards scale to fit the remaining space.
The calculation excludes the empty margins around the tilted cards.
The illustration uses a fixed text size. If larger text needs more room, the page scrolls.

The bundled `FirstRunBackdrop` is [Moraine Lake, photographed by Gorgo](https://commons.wikimedia.org/wiki/File:Moraine_Lake_17092005.jpg)
and released into the public domain by its author. The original 2048 × 1536
photo is cropped to fill the screen, with a gradient behind the copy and a
heavier shade behind the choices.

## Not yet implemented

- Analytics for which row is chosen.
- A localized market: every region still shows the US content.

## Wallet without a Sure server is held back

Apple Wallet on its own, with no Sure server, is not ready for everyone. Until
it is, the "Apple Wallet only" row in first run is tagged "Soon", says
"Without a Sure server." and cannot be chosen. The server row says
"See Apple Wallet alongside Sure." Local accounts can appear alongside the
server's accounts. Uploading them remains a separate prerelease preview.
The Wallet row in Accounts is held back while no Sure server is
connected. Wallet beside a connected Sure server is never held back, and
Wallet access someone already gave keeps working.

`WalletOnlyAccess` holds the switch. It is off by default and Log Out
turns it off again. To open it for testing:

- tap the "Soon" row in first run five times;
- More → Settings → Developer → "Wallet without a Sure server" (Debug and
  TestFlight builds only);
- or launch with `-sureWalletOnlyEarlyAccess YES`.

To release the mode, make `WalletOnlyAccess.isOpen` return true and remove the
switch.
