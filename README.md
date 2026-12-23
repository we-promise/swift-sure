![Your finances, in your pocket. A blazing fast Swift app for your self-hosted Sure server, on iPhone and iPad, with Apple Wallet sync. An iPhone shows the Plan tab and a folded iPhone Duo shows Home.](Docs/Images/banner.jpg)

# Sure for Apple platforms

A native Swift client for your self-hosted
[Sure](https://github.com/we-promise/sure) server, the open source personal
finance app. It runs on iPhone and iPad, with a companion Apple Watch
app, and talks straight to your server with no relay in between.

## Install

### TestFlight

**Coming soon.** The invite link will go here.

### Build it yourself

<details>
<summary>For developers: build and run from source</summary>

Requires Xcode 26.2 or later and
[XcodeGen](https://github.com/yonaskolb/XcodeGen). Hosted CI test and unsigned
build jobs use Xcode 26.2, so newer SDK APIs are off limits. Deployment targets
are iOS 18 and watchOS 11.

```sh
xcodegen generate --spec Project.json
open Sure.xcodeproj
```

Choose the `Sure` or `Sure Watch` scheme. The generated project and
Info.plists are not committed; run XcodeGen again after changing
`Project.json` or moving files.

Telemetry is off in a local build unless you supply your own keys: copy
`Config/Debug.local.example.xcconfig` to `Config/Debug.local.xcconfig`.

**Tests**

```sh
swiftlint lint --strict --quiet

# Unit and contract tests
xcodebuild -project Sure.xcodeproj -scheme Sure \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=NO test

# Production views on in-memory fixtures
xcodebuild -project Sure.xcodeproj -scheme 'Sure UI Host' \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=NO test
```

The `Sure Watch` scheme tests Watch state on a paired Watch simulator. All
tests are offline. Anything involving real Wallet data needs a physical
iPhone: [Docs/FinanceKitDeviceTesting.md](Docs/FinanceKitDeviceTesting.md).

CI, versions and TestFlight uploads are in
[Docs/Releasing.md](Docs/Releasing.md).

</details>

## What it does

Three ways to start, chosen on first run:

| Start with | Costs | What you get |
| --- | --- | --- |
| Your own Sure server | Subscription | Accounts, transactions, budgets, insights and chat from your server, plus Apple Wallet sync to it. |
| Apple Wallet only | Free | Apple Card, Apple Cash and other accounts Wallet shares, kept on the iPhone. Held back as "Soon" until it is ready. |
| Sure's live demo | Free | Sample data from `https://demo.sure.am`. |

Use sample data only on the public demo. Other people using it may see
anything you send. On any server, you review the destination before sharing
Wallet accounts or sending an import file. Even a file check sends the whole
file. Starting the import takes a separate confirmation.

Five tabs:

- **Home**: net worth, this month's income and spending, the spending
  comparison, AI insights and recent activity.
- **Activity**: transactions across your accounts, with search and filters.
- **Plan**: this month's budget.
- **Chat**: Sure's assistant when a server is connected, the on-device
  assistant otherwise.
- **More**: Accounts, Settings and every screen without a tab.

The Watch app shows insights sent from the phone.

## Price

Apple Wallet on the device, the demo and the on-device assistant are free.
Connecting to your own Sure server needs Sure Sync: $0.99 a month or $9.99 a
year in the US, with a one-week trial and Family Sharing.

## More detail

<details>
<summary>Signing in</summary>

Setup asks for the server address, checks it answers, then offers what that
server offers: a passkey (OAuth with PKCE, through Sure, with Face ID or Touch
ID), email and password with a two-factor code, or the server's own single
sign-on providers. A read/write API key is the fallback. The server address
and credentials are stored together in the Keychain.

</details>

<details>
<summary>How the subscription behaves</summary>

Sure Sync is a StoreKit 2 subscription with no billing server. It unlocks
connecting to any Sure server other than the demo.

Cancelling keeps access until Apple's entitlement end date. After that the app
stops talking to the server but keeps the sign-in and what it downloaded.
Details: [Docs/PurchaseAccessPlan.md](Docs/PurchaseAccessPlan.md).

</details>

<details>
<summary>Apple Wallet</summary>

Wallet accounts are read on the device through FinanceKit and need no
subscription and no Sure login. Their transactions are copied into a local
ledger that is not synced to iCloud and is not removed by logging out
([Docs/LocalLedger.md](Docs/LocalLedger.md)). Nothing leaves the device unless
you separately agree to sync Wallet to your Sure server.

Wallet sync to Sure is a prerelease feature. After you review and select
accounts, it runs when you tap **Sync now** and when the app becomes active.
To stop future uploads, use **Stop Wallet sync** in Accounts. Previously
sent data stays on the server.
Sync while the app is closed is built as an iOS 26 extension, but its
signing and delivery on a real device are not verified yet
([Docs/FinanceKitSyncArchitecture.md](Docs/FinanceKitSyncArchitecture.md)).

</details>

<details>
<summary>Privacy and telemetry</summary>

The iPhone and iPad app sends usage events to PostHog and crash reports to
Sentry, both on by default and both switched off under **More → Settings →
Privacy**. Neither receives financial data, server addresses, credentials or
chat text. Watch sends nothing. See
[Docs/Analytics.md](Docs/Analytics.md) and
[Docs/Diagnostics.md](Docs/Diagnostics.md).

</details>

<details>
<summary>What your Sure server needs</summary>

- A Sure revision at or after the one pinned in
  [Docs/SureContractBaseline.md](Docs/SureContractBaseline.md).
- **Preview Features** switched on for the Sure user, for AI insights.
- For insight push notifications, these environment variables on the Sure
  deployment:

  | Variable | Value |
  | --- | --- |
  | `APNS_KEY_ID` | The Apple push notification key ID |
  | `APNS_TEAM_ID` | The Apple Developer team ID |
  | `APNS_BUNDLE_ID` | `am.sure.insights` |
  | `APNS_PRIVATE_KEY_BASE64` | The APNs `.p8` private key, base64-encoded |

  Sure sends sandbox notifications to development and simulator builds and
  production notifications to TestFlight and App Store builds. Push needs a
  paid Apple Developer team.

</details>

<details>
<summary>Where things are in this repository</summary>

```text
App/
  Application/      Entry points and the composition root
  Domain/           Financial types and rules, no UI
  Features/         Screens and their state, one folder per feature
  Infrastructure/   API, authentication, persistence, FinanceKit, notifications
  DesignSystem/     Shared styling and controls
  Resources/        Fonts and string catalogs
Shared/               Value types compiled into both the app and the Watch app
Watch/                The Watch app
FinanceKitBackground/ The extension iOS runs to sync Wallet while the app is closed
Packages/SureKit/     Code the app and that extension share, as a local Swift package
Tests/                Unit, Watch and UI tests, and the UI test host app
Scripts/              Version, build-number and symbol-upload scripts used by CI and Xcode
Config/               Build settings; local overrides are ignored by git
Docs/                 How the app works and how to ship it
appStoreConnect/      App Store listing and subscription products
```

</details>

## Documentation

[Docs/README.md](Docs/README.md) lists every document. Rules for changing the
code are in [AGENTS.md](AGENTS.md), and how to propose a change is in
[CONTRIBUTING.md](CONTRIBUTING.md).
