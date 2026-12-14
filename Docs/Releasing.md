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
pull requests that touch the app, and on pushes to `main`. Its test and
unsigned build jobs pin Xcode 26.2.

| Job | What it does |
| --- | --- |
| Unit tests | Tests the CI scripts, runs SwiftLint, generates the project, checks the generated FinanceKit extension configuration, then runs the `Sure` scheme's tests on an iOS simulator. |
| Isolated view and accessibility tests | Runs the `Sure UI Host` scheme: production views on in-memory fixtures; exports screenshot attachments as the 14-day `ui-screenshots` artifact. |
| Watch unit tests | Runs the `Sure Watch` scheme's tests on a paired Watch simulator. |
| Build | Unsigned builds for iPhone and iPad, and Apple Watch. |

The UI host’s `assistant-history` scenario opens on a new chat; saved chats
are reached through **Chats**. The `more` scenario covers **More → Accounts**,
separately from Home’s financial-summary checks. Keyboard coverage retains
two conversation turns, swipe-to-dismiss and preservation of an unsent draft.

When a source directory, target or test target is added, add it to the
workflow's path filters and jobs.

## Tuist Build Insights

Build timings go to the private [Sure Builds dashboard](https://tuist.dev/Sure/swift-sure/builds).
`Project.json` still defines the app and XcodeGen generates the project.
Tuist uploads the Xcode activity log for server-side processing.
[Tuist’s Build Insights guide](https://tuist.dev/en/docs/guides/features/build-insights/xcode)

To opt in locally, install Tuist (`brew install --cask tuist`) and run
`tuist auth login` if needed. Run these commands from the repository root.

```sh
xcodegen generate --spec Project.json
pwd -P > .tuist-build-insights
```

The `Sure` and `Sure Watch` schemes report successful local Debug builds. The ignored
file points Tuist at the checkout so Bitrig can discard its temporary project
while Tuist waits for the completed log. Builds with local PostHog or Sentry
keys skip reporting. Remove the file to turn reporting off.

CI reports the unsigned Debug build matrix for `main` in
`we-promise/swift-sure`. The workflow uses GitHub Actions OIDC. To activate
it, install the Tuist GitHub App for the Sure account and link
`we-promise/swift-sure` to the `Sure/swift-sure` Tuist project. Pull request
checks and TestFlight archives use their regular build commands.
[Tuist’s GitHub integration guide](https://tuist.dev/en/docs/guides/integrations/gitforge/github)

## TestFlight

Pushing a tag whose name starts with `v` runs the same tests and builds. Once
they pass, CI archives the iOS app and uploads it to App Store Connect. CI
picks a build number above the latest uploaded build for the current
marketing version, so manual uploads and workflow reruns cannot reuse a
number. Pushes to `main` never deploy.

The TestFlight job pins Xcode 27.2 on GitHub's `xcode-27` runner, using the
iOS and watchOS 27.2 SDKs. [GitHub runner software inventory][runner]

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
profiles. The deployment job removes the keychain and the private key files.

Two optional secrets turn on telemetry in the archive:
`SURE_POSTHOG_PROJECT_TOKEN` ([Analytics.md](Analytics.md)) and
`SURE_SENTRY_DSN` with `SENTRY_AUTH_TOKEN` ([Diagnostics.md](Diagnostics.md)).

## App Store listing and subscriptions

`appStoreConnect/` holds the App Store listing and the Sure Sync subscription
products, synced with Bitrig. It is metadata, not app code. See
[PurchaseAccessPlan.md](PurchaseAccessPlan.md) for the products and what is
still unverified before release.
