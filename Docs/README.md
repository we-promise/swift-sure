# Documentation

Start with the [README](../README.md) for what the app is and how to run it.
Rules for anyone changing the code, people and agents alike, are in
[AGENTS.md](../AGENTS.md). How a change goes from an issue to `main` is in
[CONTRIBUTING.md](../CONTRIBUTING.md).

## How the app works

| Document | What it covers |
| --- | --- |
| [Architecture.md](Architecture.md) | The three data paths, and how Sure server data is fetched, cached and kept apart per session. |
| [LocalLedger.md](LocalLedger.md) | The on-device store for Wallet records: what exists, its rules, known limits and what is not built. |
| [FinanceKitSyncArchitecture.md](FinanceKitSyncArchitecture.md) | The design for uploading Wallet records to Sure. Its "Activation gates" section was written before setup gained its Wallet step. |
| [SureContractBaseline.md](SureContractBaseline.md) | The Sure revision this client targets, the extensions pinned beside it, and how to move the pin. |

## Screens and flows

| Document | What it covers |
| --- | --- |
| [FirstRun.md](FirstRun.md) | The intro and "Where's your money?" choice, the launch arguments that replay them, and the switch holding back Wallet without a server. |
| [SetupFlow.md](SetupFlow.md) | The full-screen setup from that choice to "Open Sure": screens, look, behaviour, what is left. |
| [DuoLayouts.md](DuoLayouts.md) | Portrait and landscape screenshots of all five tabs with seed data. |
| [SpendingComparison.md](SpendingComparison.md) | The spending comparison card on Home, from Sure's `cash_flow` or from Wallet on the device. |
| [InsightAcknowledgment.md](InsightAcknowledgment.md) | Dismissing an AI insight, which is a write to Sure. |
| [ReverseProxies.md](ReverseProxies.md) | For self-hosters: running Sure behind a sign-in gateway such as Authelia, which paths the app needs, and how the app reports a gateway in the way. |

## Subscriptions

| Document | What it covers |
| --- | --- |
| [PurchaseAccessPlan.md](PurchaseAccessPlan.md) | What the subscription gates, the product decisions, and what is still unverified before release. Part plan, part dated log. |

## Telemetry and privacy

| Document | What it covers |
| --- | --- |
| [Analytics.md](Analytics.md) | PostHog: what is sent, the opt-out, where the token comes from. |
| [Diagnostics.md](Diagnostics.md) | Sentry: what is sent, what is switched off, the DSN and symbol uploads. |
| [PostHogAppPrivacy.md](PostHogAppPrivacy.md) | Worksheet for the App Privacy label entries PostHog needs. |
| [SentryAppPrivacy.md](SentryAppPrivacy.md) | Worksheet for the App Privacy label entries Sentry needs, and settings to confirm before a release DSN. |

## Building, testing and shipping

| Document | What it covers |
| --- | --- |
| [Releasing.md](Releasing.md) | Version numbers, the CI jobs, TestFlight uploads and the secrets they need. |
| [FinanceKitDeviceTesting.md](FinanceKitDeviceTesting.md) | Checklist for testing Wallet access and sync on a physical iPhone. |
| [API fixtures](../Tests/SureTests/Infrastructure/API/Fixtures/README.md) | Where the contract-test fixtures come from and what each covers. |
| [ThirdPartyNotices.md](ThirdPartyNotices.md) | Licence notices for code adapted from elsewhere. |

## Keeping these current

- One subject, one document. Link to it; do not restate it in the README or in
  `AGENTS.md`.
- Describe what the code does now. Put what is unbuilt or unverified under its
  own heading, with the date it was last checked.
- When a doc is added, renamed or removed, update this page.
