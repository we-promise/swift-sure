# Versions, CI and TestFlight

## Version numbers

The app, the Watch app and the FinanceKit background extension share one
monthly release version: `MARKETING_VERSION` in `Project.json`, written
`YYYY.M`. Change all three targets together when a new month's release starts.

Build numbers are separate. CI raises them for further uploads within a
release.

Generated Info.plists, Bitrig upload metadata and CI all read the configured
version. Never rewrite `CFBundleShortVersionString` in a build phase: the
upload request and the bundle must agree.
`Scripts/app_version.rb` checks that the three targets match and hands
the version to CI, where `SURE_APP_VERSION` must equal it.

## Continuous integration

The `Bitrig Native` workflow (`.github/workflows/bitrig-native.yml`) runs on
pull requests that touch the app, and on pushes to `main`. Test and unsigned
build jobs on GitHub-hosted runners pin Xcode 26.2.

| Job | What it does |
| --- | --- |
| Unit tests | Tests the CI scripts, runs SwiftLint, generates the project, checks the generated FinanceKit extension configuration, then runs the `Sure` scheme's tests on an iOS simulator. |
| Isolated view and accessibility tests | Runs the `Sure UI Host` scheme: production views on in-memory fixtures; exports screenshot attachments as the 14-day `ui-screenshots` artifact. |
| Watch unit tests | Runs the `Sure Watch` scheme's tests on a paired Watch simulator. |
| Build | Unsigned builds for iPhone and iPad, and Apple Watch. |

The UI job allows 45 minutes for setup, compilation, tests and screenshot export.
If cancellation interrupts Xcode before it writes `SureUI.xcresult/Info.plist`, the job skips the export.

The UI host’s `assistant-history` scenario opens on a new chat; saved chats
are reached through **Chats**. The `more` scenario covers **More → Accounts**,
separately from Home’s financial-summary checks. Keyboard coverage retains
two conversation turns, swipe-to-dismiss and preservation of an unsent draft.

When a source directory, target or test target is added, add it to the
workflow's path filters and jobs.

### Runner selection

On `main` pushes, manual runs on `main`, and release tag pushes, a hosted
job dispatches a short readiness probe to `poppi`. If the probe passes
within 45 seconds, the macOS jobs use `poppi`. A busy or offline runner, an
SDK mismatch, or a failed probe sends the jobs to GitHub instead. A fresh
probe runs before the TestFlight upload. Pull-request jobs use GitHub-hosted
runners.

Give the Apple Silicon runner the custom label `poppi`, alongside its
default `self-hosted`, `macOS`, and `ARM64` labels. Install Xcode 27.2 or a
later Xcode 27 release at `/Applications/Xcode.app` with compatible iPhone
and Watch simulators. Watch tests reuse an available pair when one exists.
The probe logs the SDK versions and uses the workflow's built-in GitHub
token. Runner choice is made before a job is queued, so a laptop that goes
offline afterward can leave jobs waiting until it comes back online.

## TestFlight

Pushing a tag whose name starts with `v` runs the same tests and builds. Once
they pass, CI archives the iOS app and uploads it to App Store Connect. CI
picks a build number above the latest uploaded build for the current
marketing version, so manual uploads and workflow reruns cannot reuse a
number. Pushes to `main` never deploy.

The TestFlight job uses the installed Xcode 27.2 or later 27.x release on
`poppi`. The hosted job pins Xcode 27.2 on GitHub's `xcode-27` runner.
[GitHub runner software inventory][runner]

[runner]: https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md#xcode

The workflow needs these GitHub Actions secrets:

| Secret | Holds |
| --- | --- |
| `APPLE_DISTRIBUTION_CERTIFICATE_BASE64` | The Apple Distribution `.p12` certificate and private key, base64-encoded. |
| `APPLE_DISTRIBUTION_CERTIFICATE_PASSWORD` | The password for that `.p12`. |
| `APPLE_TEAM_ID` | The Apple Developer team ID. |
| `APP_STORE_CONNECT_ISSUER_ID` | The App Store Connect API issuer ID. |
| `APP_STORE_CONNECT_KEY_ID` | The App Store Connect API key ID. |
| `APP_STORE_CONNECT_PRIVATE_KEY_BASE64` | The App Store Connect API `.p8` private key, base64-encoded. |

The API key must be able to manage signing assets and upload builds for bundle
ID `am.sure.insights`. The distribution identity is imported into a keychain
that exists only on the runner. The workflow uses the API key to find or create
App Store provisioning profiles for the app, the Watch app and the FinanceKit
extension with that certificate, and the archive and export use those
profiles. The deployment job removes the temporary keychain and private key
files and restores the runner account's keychain search list.

Two optional secrets turn on telemetry in the archive:
`SURE_POSTHOG_PROJECT_TOKEN` ([Analytics.md](Analytics.md)) and
`SURE_SENTRY_DSN` with `SENTRY_AUTH_TOKEN` ([Diagnostics.md](Diagnostics.md)).

## App Store listing and subscriptions

`appStoreConnect/` holds the App Store listing and the Sure Sync subscription
products, synced with Bitrig. It is metadata, not app code. See
[PurchaseAccessPlan.md](PurchaseAccessPlan.md) for the products and what is
still unverified before release.
