# iOS usage analytics

The iPhone and iPad app uses PostHog iOS 3.59.3 for explicit usage events.
Watch does not initialize PostHog. The rules agents must keep are in
`AGENTS.md` under "Usage analytics"; the App Privacy label is worked out in
[PostHogAppPrivacy.md](PostHogAppPrivacy.md).

## The switch

Analytics is on by default. It is turned off under **More → Settings →
Privacy → Usage analytics**. This device keeps the choice across launches,
server changes, logout and account deletion. Removing account data resets
the active anonymous identity. It leaves the crash report choice independent.
The switch stays available when Sure sync is subscription-gated.

Opting out stops collection and shuts down the SDK. It does not delete events
PostHog already received or recall requests already in flight.

## What is sent

- `app_opened`, once per process launch.
- PostHog's standard `$screen` event for screen views. The only app-defined
  property is `$screen_name`, one of `overview` (Home), `activity`, `budget`
  (Plan), `assistant` (Chat), `more`, `connection_settings`, `sign_in` or
  `onboarding`.
- `financekit_sync_started`, `financekit_sync_succeeded` and
  `financekit_sync_failed` for Wallet syncs the app starts. Each carries only
  its event name. A pass that finds no changes counts as a success. A deferred
  or cancelled pass can leave a start without a terminal event.
- `server_check_succeeded` and `server_check_failed` when setup asks an
  address for a Sure server. A failure carries only a fixed `failure`
  category (`ServerCheckFailure`).
- `sign_in_succeeded` and `sign_in_failed`. Each carries a fixed `method`
  and `server` (`demo` or `own`); a failure also carries a fixed `failure`
  category (`SignInFailure`). Together with the server check they show where
  people stop between the server step and a working connection.

PostHog adds standard app, device and session metadata and an anonymous ID.

No Sure IDs, server addresses, financial values, account or transaction
details, credentials or conversation text are passed to analytics. The app
does not call `identify`; identity resets after logout and after a committed
connection change. Automatic lifecycle, screen and interaction capture,
swizzling, session replay, surveys and feature-flag preloading are disabled.

## Sure server API usage

The shared Swift API transport sends `X-Sure-Client: swift_mobile` with OAuth
and API-key requests. When server feedback is enabled, Sure can record a
successful authenticated API v1 response as `api_served_daily` with
`client = swift_mobile`, once per server installation, client category, and
UTC day. Each server controls this reporting through its own feedback settings.
The in-app Usage analytics switch controls the iOS PostHog SDK.
[Sure server feedback documentation](https://github.com/we-promise/sure/blob/93e898af4389209e43e1292575c51345b957d740/docs/hosting/preview-feedback.md#L243-L263)

## Where the token comes from

The project token is never committed.

| Build | Source |
| --- | --- |
| Local iOS Debug | `Config/Debug.local.xcconfig` (ignored). Copy `Config/Debug.local.example.xcconfig` and fill in the two values. |
| Bitrig TestFlight archive | `Config/Release.local.xcconfig` (ignored). Copy `Config/Release.local.example.xcconfig`. The Debug file does not affect a Release archive. |
| GitHub TestFlight job | The `SURE_POSTHOG_PROJECT_TOKEN` repository secret, passed to `xcodebuild archive`. |
| Pull-request and simulator CI | None. The token stays empty. |

**A missing token is a no-op, not an error.** Analytics reports as unavailable
and the build still succeeds; the GitHub archive step logs a warning. Use a
public client ingestion token (`phc_…`), never a personal API key. Test hosts
never initialize the SDK.

`SURE_POSTHOG_HOST` stays committed in `Project.json` because an ingestion
endpoint is public infrastructure, not a credential. It points at PostHog US.
A self-hosted distribution can point it at its own HTTPS ingestion host, set
its own token secret, or leave the token unset to ship without analytics.

A `phc_` token is a public client key that ships inside the app bundle, so the
secret limits casual scraping of this public repository; it is not
confidentiality. A token committed before this arrangement is still in git
history and in released builds. Resetting it under PostHog's **Project
settings → Danger zone → Reset project API key** is what invalidates it, and
it silences installed builds that still carry the old one.

## Checking a build

Debug builds show the configured PostHog token and Sentry DSN under **More →
Settings → Developer → Build keys**. That section is absent from Release
builds, TestFlight included.

After a Bitrig upload, install the TestFlight build and open **More →
Settings → Privacy**. Neither switch should say "Not set up in this build". If one does, check that `Config/Release.local.xcconfig`
exists in the checkout Bitrig archived, then make a new build: changing the
file cannot repair a build that is already uploaded.

Review the published privacy policy and the App Store privacy disclosures
before distributing a release.

Reference: https://posthog.com/docs/libraries/ios
