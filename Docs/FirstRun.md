# First run

On a fresh iPhone install with no configured Sure connection, the app opens
full screen before the tabs. It keeps the "Lake + chart" look from the Claude
Design handoff (`First Run.html`): a calm lake photo with a tilted stack of
glossy chart cards. It has two steps.

1. **Intro.** One headline ("See where your money went this month."), one
   button ("See my spending") and a footnote. Nothing is asked for here.
2. **Where's your money?** Three rows, always in this order. A back button
   returns to the intro.

| Row | Costs | What it opens |
| --- | --- | --- |
| Apple Wallet | Free | The system FinanceKit sheet, through `AppleCardConnectionStore.connect()`. Granting access closes first run on Overview, where the local Wallet spending comparison is the reveal. |
| My Sure server | Subscription | Closes first run and opens sign-in. Without an entitlement, sign-in shows the subscription screen first; with one, it asks for the server. |
| Just looking | Free | Closes first run and opens sign-in on `https://demo.sure.am` with the demo account filled in. |

Details that are easy to get wrong:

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
- Completion is stored as `sureFirstRunCompleted` when a choice finishes, so
  first run appears once. Closing the subscription or sign-in screen afterwards
  leaves the person in the app, not back in first run.

`FirstRunStore` owns the step, the three outcomes and the Wallet request.
`ContentView.routeAfterFirstRun()` turns an outcome into a destination once the
cover has dismissed.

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

The bundled `FirstRunBackdrop` is [Moraine Lake, photographed by Gorgo](https://commons.wikimedia.org/wiki/File:Moraine_Lake_17092005.jpg)
and released into the public domain by its author. The original 2048 × 1536
photo is cropped to fill the screen, with a gradient behind the copy and a
heavier shade behind the choices.

## Not yet implemented

- A Wallet "importing" screen between granting access and Home.
- A paywall inside first run. The server row hands off to the existing
  sign-in sheet, which shows the subscription screen.
- Analytics for which row is chosen.

## Wallet without a Sure server is held back

Apple Wallet on its own, with no Sure server, is not ready for everyone. Until
it is, the "Apple Wallet only" row in first run reads "Coming soon", says
"Without a Sure server." and cannot be chosen. The server row
says "Includes Apple Wallet sync.", so nobody reads "Coming soon" as "no
Wallet at all". Likewise
the Wallet row in Accounts is held back while no Sure server is
connected. Wallet beside a connected Sure server is never held back, and
Wallet access someone already gave keeps working.

`WalletOnlyAccess` holds the switch. It is off by default and "Reset
onboarding" turns it off again. To open it for testing:

- tap the "Coming soon" row in first run five times;
- More → Settings → Diagnostics → "Wallet without a Sure server";
- or launch with `-sureWalletOnlyEarlyAccess YES`.

To release the mode, make `WalletOnlyAccess.isOpen` return true and remove the
switch.
