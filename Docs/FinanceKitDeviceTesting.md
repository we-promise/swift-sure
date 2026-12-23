# FinanceKit device testing

## Build and install

Generate the project, open `Sure.xcodeproj`, select the **Sure** scheme and your
physical iPhone, and select your development team for Sure, Sure Watch, and the
FinanceKit background extension. Run from Xcode. Do not commit the generated
project or local signing settings.

```sh
xcodegen generate --spec Project.json
xcodebuild -project Sure.xcodeproj -scheme Sure -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/Sure-device \
  DEVELOPMENT_TEAM='<your-team-id>' -allowProvisioningUpdates build
```

The FinanceKit capability is assigned to both the app and extension App IDs. Each
provisioning profile must carry its target's FinanceKit entitlement; the app and
extension also need their shared App Group and Keychain groups. A successful
unsigned build alone does not validate provisioning or signing. Xcode can refresh
stale profiles when the capabilities are enabled for the App IDs. Check
`NSFinancialDataUsageDescription` in the generated app plist as well.

Use an eligible iPhone on iOS 18 or later with authorized Wallet accounts. The
app checks FinanceKit availability at runtime. Local Wallet preview remains free;
remote sync additionally requires an authenticated Sure connection, preview
access on the test server, and explicit family-data consent. A private server
also requires a verified subscription.
Use a disposable test family with the protocol-2 backend described in
[the contract baseline](SureContractBaseline.md); the pinned main revision alone
does not include these experimental endpoints.

## Review and withdraw on a signed device

1. Use a disposable family and two synthetic accounts. In both Setup and
   More → Accounts → Wallet sync, check the full server address, account names,
   balances, merchant and transaction disclosure, family visibility, providers
   and background schedule. Check with VoiceOver and large text.
2. Start with Apple access already granted. Check that no account is selected.
   Cancel and verify no enrollment or mapping. Repeat with one account selected.
   Verify only that account reaches the server, including after an iOS 26 or
   later background wake and after another account becomes available.
3. From Accounts, stop while offline, during enrollment, after access expires
   and after disabling Wallet permission. Confirm that no further capture or
   upload starts. Relaunch and restore access. Retry any pending disconnect.
   Confirm prior server records remain and a new selection requires fresh review.
4. Upgrade a pre-review publisher with a pending capture. Ensure it stays paused,
   including on a background wake before opening the app. Stop and review again.
5. Verify TestFlight can enter the review. On a production or unverified build,
   verify that a previously configured publisher stays paused and Stop still works.
6. Use only an offline recording transport for demo tests. With and without paid
   access, check that the review warns about other demo visitors, Cancel sends
   nothing, and confirmation targets only the displayed address. Replace the
   connection or revoke one selected account during a pending capture. Verify
   no batch leaves after the change. Never send personal data to the public demo.

Keep publishing in preview until these checks and the background delivery checks
below pass with signing and provisioning for both targets.

## Retry during setup

1. Use the test server and an eligible iPhone with an active subscription.
2. Grant Wallet access and consent to share the selected accounts.
3. Interrupt the connection during the first Wallet upload.
4. Restore the connection after the Wallet row reports a temporary failure.
5. Tap “Retry Wallet sync”.
6. Make sure that the server receives one copy of each record.
7. Make sure that the other rows keep their results throughout the retry.
8. Repeat with a busy publisher. Make sure that setup offers another try after the publisher releases the lock.
9. Delay the import receipt. Make sure that setup shows a pending Wallet row and keeps “Open Sure” available.
10. Let Sure finish the import. Return to setup after the foreground sync interval.
11. Make sure that the next successful sync completes the Wallet row without a manual retry.
12. After a failed enrollment, add another Wallet account before retrying.
13. Make sure that Sure receives only the accounts from the original selection.
14. Delay enrollment during a retry. Open Home and switch to another test family on the same server.
15. Make sure that the second family receives no account details or consent from the first family.
16. Repeat the switch. Stop the app after it saves the new credentials and before it clears the previous publisher.
17. Relaunch the app. Make sure that the new family needs fresh consent.
18. During a pending import, have the test server request repair.
19. Make sure that setup directs the person to Accounts and hides the retry button.

## Device checks

1. On a fresh install, verify that local Wallet preview works without a Sure
   subscription or login. No financial records should upload.
2. Connect to the test server with an active subscription. Grant local Wallet
   access and review the destination. Share selected accounts. Confirm accessible
   progress and that repeated taps do not create extra connections.
3. Tap **Sync now**. Verify that Sure receives the selected accounts and source
   records. Check the separate accepted and imported timestamps against Sure.
4. Relaunch the app. It should recover the existing publisher and health rather
   than offer duplicate enrollment. Foreground activation should sync after
   entitlement refresh, with a one-minute debounce.
5. Exercise a server repair-required response and a local invalid-history-token
   outcome. Both must show **Repair required** until successful repair.
6. Interrupt connectivity during mapping, activation, upload, and receipt
   polling. Failed enrollment should attempt remote cleanup; accepted captures
   should remain pending until imported, without advancing the checkpoint early.
7. Log out while online and offline. Local publisher credentials, checkpoints,
   and pending captures must clear; no subsequent receipt request may use the
   old credential. Reopen the app and explicitly reconnect Wallet to access the
   free local preview again.
8. Let entitlement access lapse, then restore it. Downloaded records remain;
   connectivity suspends and resumes according to the verified entitlement.
9. With signing and provisioning configured for both App IDs, test background
   delivery on a physical iOS 26 device. Verify that recognized callbacks
   trigger the existing sync path and that an unknown-only callback does not
   start a full-history collection.

Simulator tests do not establish signing, provisioning, signed archives, or
physical-device delivery. Those checks require actual Wallet and server
interaction and are not claimed by simulator tests. Unattended sync remains
unverified until the prerequisites are met.

## Generated configuration checks

CI generates the Xcode project, builds the extension target unsigned for the
iOS Simulator, and checks the generated extension bundle identifier, release
version, and extension point. It also compares the App Group and Keychain group
declarations for the app and extension. These checks validate generated
configuration, not Apple entitlement approval or signing.

The app and extension entitlement inputs are
`App/iOS.entitlements` and
`FinanceKitBackground/FinanceKitBackground.entitlements`. Keep their shared
App Group and Keychain access group aligned with `Project.json` and the generated
extension configuration.

Background delivery must not be described as active without successful
provisioning, signing, and physical-device checks. A simulator build or unit test
is not evidence of unattended or locked-device delivery.

<!-- Parent: FinanceKitSyncArchitecture.md -->
