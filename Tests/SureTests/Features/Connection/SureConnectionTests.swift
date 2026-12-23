import Foundation
import Testing
@testable import Sure
import SureKit

@MainActor
@Suite("Sure connection")
struct SureConnectionTests {
  @Test(arguments: [
    ("sure.example", "https://sure.example"),
    ("sure.example:8443", "https://sure.example:8443"),
    ("https://sure.example:8443/base/", "https://sure.example:8443/base/"),
    ("sure.example/base", "https://sure.example/base"),
    ("http://sure.example:8080/", "http://sure.example:8080/"),
    ("192.0.2.1:8443", "https://192.0.2.1:8443")
  ])
  func endingServerEditingPreservesSubmittedAddress(input: String, expected: String) {
    let connection = makeHarness(context: nil).connection
    var changes = 0
    let field = SetupServerStep.addressField(connection) { changes += 1 }
    field.wrappedValue = input
    connection.serverURL = SetupServerStep.address(connection.serverURL)
    let edits = changes
    let displayed = field.wrappedValue
    field.wrappedValue = displayed
    #expect(connection.serverURL == expected)
    #expect(changes == edits)
    #expect(connection.canSignInWithPasskey == expected.hasPrefix("https://"))
  }

  @Test(arguments: ["", "https://"])
  func changingPathEncodingSelectsANewServer(prefix: String) {
    let connection = makeHarness(context: nil).connection
    connection.serverURL = "https://sure.example/caf\u{e9}"
    connection.password = "sample"
    connection.apiKey = "sample"
    var changes = 0
    let field = SetupServerStep.addressField(connection) { changes += 1 }

    field.wrappedValue = prefix + "sure.example/cafe\u{301}"
    #expect(changes == 1)
    #expect(connection.password.isEmpty)
    #expect(connection.apiKey.isEmpty)
    connection.serverURL = SetupServerStep.address(connection.serverURL)
    #expect(connection.serverWebsiteURL?.absoluteString == "https://sure.example/cafe%CC%81")
  }

  @Test("Password MFA prompts for a code and commits only after verification")
  func passwordSecondFactor() async throws {
    let mobile = MobileSSOAuthenticationFake(error: MobileSSOError.mfaRequired)
    let harness = makeHarness(context: nil, mobileSSO: mobile)
    harness.connection.email = "user@example.com"
    harness.connection.password = "test-password"
    await harness.connection.signInWithPassword()
    #expect(harness.connection.status == .requiresSecondFactor)
    #expect(harness.connection.requiresSecondFactor)
    #expect(!harness.connection.canSignInWithPassword)
    #expect(!harness.connection.isConfigured)
    #expect(harness.credentials.snapshot.oauthCredentials == nil)
    #expect(mobile.otpCodes.count == 1 && mobile.otpCodes[0] == nil)

    harness.connection.secondFactorCode = " 123456 "
    #expect(harness.connection.canSignInWithPassword)
    mobile.error = nil
    mobile.result = .authenticated(PasskeyOAuthTokens(accessToken: "access", refreshToken: "refresh"), deviceID: "device")
    await harness.connection.signInWithPassword()
    #expect(harness.connection.isConfigured)
    #expect(mobile.otpCodes.last == "123456")
    #expect(!harness.connection.requiresSecondFactor)
    #expect(harness.connection.secondFactorCode.isEmpty)
    #expect(harness.connection.password.isEmpty)
  }

  @Test("A rejected code can be retried and verification can be cancelled")
  func rejectedSecondFactor() async {
    let mobile = MobileSSOAuthenticationFake(error: MobileSSOError.mfaRequired)
    let connection = makeHarness(context: nil, mobileSSO: mobile).connection
    connection.email = "user@example.com"
    connection.password = "test-password"
    await connection.signInWithPassword()
    connection.secondFactorCode = "123456"
    connection.cancelAuthentication()
    #expect(connection.secondFactorCode.isEmpty)
    connection.secondFactorCode = "000000"
    await connection.signInWithPassword()
    #expect(connection.requiresSecondFactor)
    #expect(connection.secondFactorRejected)
    #expect(connection.secondFactorCode.isEmpty)
    #expect(!connection.isConfigured)
    connection.cancelSecondFactor()
    #expect(connection.status == .notConnected)
    #expect(!connection.requiresSecondFactor)
    #expect(connection.password.isEmpty)
    #expect(connection.secondFactorCode.isEmpty)
  }

  @Test("Changing login identity clears an outstanding code", arguments: ["server", "email", "password"])
  func secondFactorIdentityChange(_ field: String) async {
    let connection = makeHarness(context: nil,
      mobileSSO: MobileSSOAuthenticationFake(error: MobileSSOError.mfaRequired)).connection
    connection.email = "user@example.com"
    connection.password = "test-password"
    await connection.signInWithPassword()
    connection.secondFactorCode = "123456"
    switch field {
    case "server": connection.serverURL = "https://another.sure.example"
    case "email": connection.email = "other@example.com"
    default: connection.password = "another-password"
    }
    #expect(!connection.requiresSecondFactor)
    #expect(connection.secondFactorCode.isEmpty)
  }

  @Test("Changing servers discards drafts without touching the committed session", arguments: [
    "https://other.example", "https://sure.example:8443", "https://sure.example/subpath", "", "invalid"
  ])
  func serverChangeClearsDrafts(_ address: String) async throws {
    let context = try requestContext(server: "https://sure.example", authorization: .apiKey("old-key"))
    let harness = makeHarness(context: context, apiKey: "old-key", isAPIKeyVerified: true)
    let connection = harness.connection
    connection.email = "user@example.com"
    connection.password = "draft"
    connection.firstName = "Alex"
    connection.lastName = "Morgan"
    connection.inviteCode = "example"
    connection.secondFactorCode = "123456"
    #expect(connection.canConnectWithAPIKey)
    connection.serverURL = address
    #expect(connection.apiKey.isEmpty && connection.password.isEmpty)
    #expect(connection.email.isEmpty && connection.secondFactorCode.isEmpty)
    #expect(connection.firstName.isEmpty && connection.lastName.isEmpty && connection.inviteCode.isEmpty)
    #expect(!connection.canConnectWithAPIKey && !connection.canSignInWithPassword)
    #expect(harness.credentials.snapshot.apiKey == "old-key")
    #expect(try await harness.session.requestContext() == context)
  }

  @Test("An address edit during verification cannot restore the old key into the new draft")
  func serverChangeDuringVerification() async throws {
    let context = try requestContext(server: "https://old.example", authorization: .apiKey("old-key"))
    let lifecycle = ConnectionLifecycleSpy()
    lifecycle.suspendsConnectionPreparation = true
    let harness = makeHarness(context: context, apiKey: "old-key", isAPIKeyVerified: true, lifecycle: lifecycle)
    let connection = harness.connection
    connection.serverURL = "https://candidate.example"
    connection.apiKey = "candidate"
    let attempt = Task { await connection.connectWithAPIKey() }
    await lifecycle.waitUntilConnectionPreparationStarted()
    connection.serverURL = "https://other.example"
    lifecycle.resumeConnectionPreparation()
    await attempt.value
    #expect(connection.serverURL == "https://other.example")
    #expect(connection.status == .connected)
    #expect(connection.completedSignIns == 0)
    #expect(connection.apiKey.isEmpty)
    #expect(try await harness.session.requestContext() == context)
  }

  @Test("Leaving sign-in during the first refresh cannot advance setup or replace new drafts",
    arguments: ["switch", "return", "cancel"])
  func abandonedSignInAfterCommit(_ action: String) async throws {
    let harness = makeHarness(context: nil)
    let connection = harness.connection
    let original = connection.serverURL
    connection.apiKey = "submitted"
    harness.lifecycle.onDidConnect = { [weak connection] in
      guard let connection else { return }
      if action == "cancel" {
        connection.cancelAuthentication()
      } else {
        connection.serverURL = "https://other.example"
        if action == "return" { connection.serverURL = original }
      }
      connection.apiKey = "new-draft"
    }

    await connection.connectWithAPIKey()

    #expect(connection.status == .connected)
    #expect(try await harness.session.requestContext().baseURL.absoluteString == original)
    #expect(connection.serverURL == (action == "switch" ? "https://other.example" : original))
    #expect(connection.completedSignIns == 0)
    #expect(connection.apiKey == "new-draft")
  }

  @Test("A saved key belongs only to its own server at launch")
  func mismatchedStoredServer() {
    let harness = makeHarness(context: nil, apiKey: "old-key")
    let state = SureConnectionInitialState(serverURL: "https://other.example",
      credentials: harness.credentials.snapshot, isExplicitlySignedOut: false,
      requestContext: nil, initializationError: nil)
    let connection = SureConnection(initialState: state, authentication: harness.connection.authentication)
    #expect(connection.apiKey.isEmpty)
  }

  @Test("Normalizing the same server preserves sign-in drafts")
  func equivalentServerKeepsDrafts() {
    let connection = makeHarness(context: nil).connection
    connection.apiKey = "draft"
    connection.password = "draft"
    connection.serverURL = " https://SURE.example:443/ "
    #expect(connection.canConnectWithAPIKey)
    #expect(!connection.password.isEmpty)
  }

  @Test("A late MFA response cannot reopen a changed or cancelled login", arguments: ["identity", "cancel"])
  func staleSecondFactorResponse(_ action: String) async {
    let mobile = MobileSSOAuthenticationFake(error: MobileSSOError.mfaRequired)
    let connection = makeHarness(context: nil, mobileSSO: mobile).connection
    connection.email = "user@example.com"
    connection.password = "test-password"
    mobile.onPasswordSignIn = { [weak connection] in
      if action == "cancel" { connection?.cancelAuthentication() }
      else { connection?.email = "other@example.com" }
    }
    await connection.signInWithPassword()
    #expect(!connection.requiresSecondFactor)
    #expect(connection.secondFactorCode.isEmpty)
    #expect(!connection.isConfigured)
    if action == "cancel" { #expect(connection.status == .notConnected) }
  }

  @Test("Server attribution never displays an empty or invalid server", arguments: [
    "", " \n ", "relative/path", "https://", "https://user:password@sure.example"
  ])
  func serverAttributionFallback(_ server: String) {
    let connection = makeHarness(context: nil).connection
    connection.serverURL = server
    #expect(connection.serverDisplayName == "Sure")
    #expect(connection.serverWebsiteURL == nil)
    #expect(connection.signInAddress == "Sure")
  }

  @Test("Server attribution displays the validated host and follows draft changes")
  func serverAttributionHost() {
    let connection = makeHarness(context: nil).connection
    connection.serverURL = "  https://demo.sure.am/ \n"
    #expect(connection.serverDisplayName == "demo.sure.am")
    #expect(connection.serverWebsiteURL?.host == "demo.sure.am")
    #expect(connection.signInAddress == "demo.sure.am")
    connection.serverURL = "https://my.sure.example:8443/finance"
    #expect(connection.signInAddress == "my.sure.example:8443/finance")
    #expect(connection.serverDisplayName == "my.sure.example")
    connection.serverURL = ""
    #expect(connection.serverDisplayName == "Sure")
  }

  @Test("OAuth snapshots are isolated between logins on the same installation")
  func snapshotIdentityIsolation() throws {
    let first = makeHarness(
      context: try requestContext(server: "https://sure.example", authorization: .bearer("first")),
      oauthCredentials: try StoredOAuthCredentials(accessToken: "first", refreshToken: "refresh-first")
    )
    let second = makeHarness(
      context: try requestContext(server: "https://sure.example", authorization: .bearer("second")),
      oauthCredentials: try StoredOAuthCredentials(accessToken: "second", refreshToken: "refresh-second")
    )
    #expect(first.connection.connectedSnapshotIdentity != nil)
    #expect(first.connection.connectedSnapshotIdentity != second.connection.connectedSnapshotIdentity)
  }

  @Test("Hydration uses the server bound to verified credentials and honors sign-out")
  func hydration() throws {
    let oauthSession = try StoredOAuthSession(
      serverURL: #require(URL(string: "https://bound.sure.example/")),
      credentials: StoredOAuthCredentials(
        accessToken: "stored-access",
        refreshToken: "stored-refresh"
      ),
      isVerified: true
    )
    let credentials = CredentialRepositoryFake(
      snapshot: StoredCredentialSnapshot(session: .oauth(oauthSession))
    )
    let preferences = ConnectionPreferencesFake(
      serverURL: "https://person@wrong.example?token=private"
    )

    let connected = SureConnectionInitialState.load(
      credentials: credentials,
      preferences: preferences
    )
    #expect(connected.requestContext?.baseURL.absoluteString == "https://bound.sure.example")
    #expect(connected.requestContext?.authorization == .bearer("stored-access"))

    preferences.explicitlySignedOut = true
    let signedOut = SureConnectionInitialState.load(
      credentials: credentials,
      preferences: preferences
    )
    #expect(signedOut.requestContext == nil)
    #expect(signedOut.credentials.oauthCredentials?.accessToken == "stored-access")

    preferences.explicitlySignedOut = false
    let reconnected = SureConnectionInitialState.load(
      credentials: credentials,
      preferences: preferences
    )
    #expect(reconnected.requestContext?.baseURL == oauthSession.serverURL)
    #expect(reconnected.initializationError == nil)
  }

  @Test("Unverified migrated credentials never hydrate a request session")
  func unverifiedHydrationIsFailClosed() throws {
    let migrated = try StoredOAuthSession(
      serverURL: #require(URL(string: "https://sure.example")),
      credentials: StoredOAuthCredentials(
        accessToken: "legacy-access",
        refreshToken: "legacy-refresh"
      ),
      isVerified: false
    )
    let state = SureConnectionInitialState.load(
      credentials: CredentialRepositoryFake(
        snapshot: StoredCredentialSnapshot(session: .oauth(migrated))
      ),
      preferences: ConnectionPreferencesFake(serverURL: "https://sure.example")
    )

    #expect(state.requestContext == nil)
    #expect(state.credentials.oauthSession == migrated)
  }

  @Test("An API key is verified as a candidate before replacing the OAuth session")
  func apiKeySuccess() async throws {
    let previousOAuth = try StoredOAuthCredentials(
      accessToken: "old-access",
      refreshToken: "old-refresh"
    )
    let oldContext = try requestContext(
      server: "https://old.sure.example",
      authorization: .bearer("old-access")
    )
    let verifier = VerificationSpy()
    let harness = makeHarness(
      context: oldContext,
      oauthCredentials: previousOAuth,
      verifier: verifier
    )
    harness.connection.serverURL = "https://new.sure.example/"
    harness.connection.apiKey = "  candidate-key\n"

    await harness.connection.connectWithAPIKey()

    #expect(harness.connection.status == .connected)
    #expect(harness.connection.completedSignIns == 1)
    #expect(harness.connection.isConfigured)
    #expect(!harness.connection.isOAuthConnected)
    #expect(harness.connection.isAPIKeyStored)
    #expect(harness.credentials.snapshot.apiKey == "candidate-key")
    #expect(harness.credentials.snapshot.isAPIKeyVerified)
    #expect(harness.credentials.snapshot.oauthCredentials == nil)
    #expect(harness.preferences.savedServerURL == "https://new.sure.example")
    #expect(harness.preferences.explicitlySignedOut == false)
    #expect(harness.lifecycle.didConnectCount == 1)
    #expect(harness.lifecycle.events.first == "prepareForConnectionChange")
    let id = try #require(harness.connection.connectedSnapshotIdentity)
    #expect(await verifier.contexts == [
      try SureRequestContext(baseURL: URL(string: "https://new.sure.example")!,
        authorization: .apiKey("candidate-key"), connectionID: id)
    ])
    #expect(try await harness.session.requestContext().connectionID == id)
    #expect(try await harness.session.requestContext().authorization == .apiKey("candidate-key"))
    #expect(harness.oauth.revocations.map(\.token) == ["old-access", "old-refresh"])
  }

  @Test("A rejected API key leaves the previous session and credentials untouched")
  func apiKeyFailureRollback() async throws {
    let oldCredentials = try StoredOAuthCredentials(
      accessToken: "old-access",
      refreshToken: "old-refresh"
    )
    let oldContext = try requestContext(
      server: "https://old.sure.example",
      authorization: .bearer("old-access")
    )
    let verifier = VerificationSpy(error: SureAPIError.unauthorized)
    let harness = makeHarness(
      context: oldContext,
      oauthCredentials: oldCredentials,
      verifier: verifier
    )
    harness.connection.serverURL = "https://new.sure.example"
    harness.connection.apiKey = "rejected-key"

    await harness.connection.connectWithAPIKey()

    #expect(harness.connection.status == .failed("Sure rejected the current credentials."))
    #expect(harness.connection.isConfigured)
    #expect(harness.connection.isOAuthConnected)
    #expect(harness.credentials.snapshot.oauthCredentials == oldCredentials)
    #expect(harness.credentials.snapshot.apiKey == nil)
    #expect(try await harness.session.requestContext() == oldContext)
    #expect(harness.lifecycle.didConnectCount == 0)
    #expect(harness.lifecycle.events.isEmpty)
  }

  @Test("OAuth commits access and refresh together and removes a stale refresh")
  func oauthSuccessWithoutRefreshToken() async throws {
    let oldCredentials = try StoredOAuthCredentials(
      accessToken: "old-access",
      refreshToken: "stale-refresh"
    )
    let oldContext = try requestContext(
      server: "https://old.sure.example",
      authorization: .bearer("old-access")
    )
    let verifier = VerificationSpy()
    let oauth = OAuthAuthenticationFake(
      tokens: PasskeyOAuthTokens(
        accessToken: "new-access",
        refreshToken: nil
      )
    )
    let harness = makeHarness(
      context: oldContext,
      oauthCredentials: oldCredentials,
      oauth: oauth,
      verifier: verifier
    )
    harness.connection.serverURL = "https://new.sure.example/"

    await harness.connection.signInWithPasskey()

    #expect(harness.connection.status == .connected)
    #expect(harness.connection.isOAuthConnected)
    #expect(harness.credentials.snapshot.oauthCredentials?.accessToken == "new-access")
    #expect(harness.credentials.snapshot.oauthCredentials?.refreshToken == nil)
    #expect(try await harness.session.requestContext().authorization == .bearer("new-access"))
    #expect(await verifier.contexts.first?.authorization == .bearer("new-access"))
    #expect(oauth.revocations.map(\.token) == ["old-access", "stale-refresh"])
    #expect(harness.lifecycle.didConnectCount == 1)
  }

  @Test("OAuth persistence failure preserves the prior session and revokes the candidate")
  func oauthPersistenceFailure() async throws {
    let oldCredentials = try StoredOAuthCredentials(
      accessToken: "old-access",
      refreshToken: "old-refresh"
    )
    let oldContext = try requestContext(
      server: "https://old.sure.example",
      authorization: .bearer("old-access")
    )
    let oauth = OAuthAuthenticationFake(
      tokens: PasskeyOAuthTokens(
        accessToken: "candidate-access",
        refreshToken: "candidate-refresh"
      )
    )
    let harness = makeHarness(
      context: oldContext,
      oauthCredentials: oldCredentials,
      oauth: oauth
    )
    harness.credentials.failNextOAuthWrite = true
    harness.connection.serverURL = "https://new.sure.example"

    await harness.connection.signInWithPasskey()

    #expect(
      harness.connection.status
        == .failed("The Sure credentials couldn’t be saved securely.")
    )
    #expect(harness.credentials.snapshot.oauthCredentials == oldCredentials)
    #expect(try await harness.session.requestContext() == oldContext)
    #expect(oauth.revocations.map(\.token) == ["candidate-access", "candidate-refresh"])
    #expect(harness.lifecycle.didConnectCount == 1)
    #expect(harness.lifecycle.events == ["prepareForConnectionChange", "didConnect"])
  }

  @Test("Mobile SSO stores its refresh source and connects the verified session")
  func mobileSSOSuccess() async throws {
    let mobileSSO = MobileSSOAuthenticationFake(result: .authenticated(
      PasskeyOAuthTokens(accessToken: "mobile-access", refreshToken: "mobile-refresh"),
      deviceID: "device-123"
    ))
    let harness = makeHarness(context: nil, mobileSSO: mobileSSO)

    await harness.connection.signIn(with: .google)

    #expect(harness.connection.status == .connected)
    #expect(harness.connection.isConfigured)
    #expect(harness.credentials.snapshot.oauthSession?.tokenSource == .mobileDevice(
      deviceID: "device-123"
    ))
    #expect(mobileSSO.providers == [.google])
  }

  @Test("An unlinked SSO identity hands off to onboarding without inventing a session")
  func mobileSSOOnboarding() async throws {
    let context = MobileSSOOnboardingContext(
      linkingCode: "link-123",
      email: "person@example.com",
      firstName: "Taylor",
      lastName: nil,
      allowsAccountCreation: true,
      hasPendingInvitation: false
    )
    let harness = makeHarness(
      context: nil,
      mobileSSO: MobileSSOAuthenticationFake(result: .onboarding(context))
    )

    await harness.connection.signIn(with: .apple)

    #expect(harness.connection.pendingSSOOnboarding == context)
    #expect(harness.connection.status == .notConnected)
    #expect(!harness.connection.isConfigured)
    #expect(harness.credentials.snapshot.session == nil)
  }

  @Test("Passkey authentication clears an unlinked SSO handoff")
  func passkeyClearsMobileSSOOnboarding() async throws {
    let onboarding = MobileSSOOnboardingContext(
      linkingCode: "link-123",
      email: "person@example.com",
      firstName: nil,
      lastName: nil,
      allowsAccountCreation: false,
      hasPendingInvitation: false
    )
    let harness = makeHarness(
      context: nil,
      oauth: OAuthAuthenticationFake(tokens: PasskeyOAuthTokens(
        accessToken: "passkey-access",
        refreshToken: "passkey-refresh"
      )),
      mobileSSO: MobileSSOAuthenticationFake(result: .onboarding(onboarding))
    )

    await harness.connection.signIn(with: .google)
    await harness.connection.signInWithPasskey()

    #expect(harness.connection.pendingSSOOnboarding == nil)
    #expect(harness.connection.isConfigured)
    #expect(harness.connection.status == .connected)
  }

  @Test("Cancellation restores the prior stable state without persisting or reporting failure")
  func cancellation() async throws {
    let context = try requestContext(
      server: "https://sure.example",
      authorization: .apiKey("working-key")
    )
    let harness = makeHarness(
      context: context,
      apiKey: "working-key",
      isAPIKeyVerified: true,
      oauth: OAuthAuthenticationFake(error: CancellationError())
    )

    await harness.connection.signInWithPasskey()

    #expect(harness.connection.status == .connected)
    #expect(try await harness.session.requestContext() == context)
    #expect(harness.credentials.snapshot.apiKey == "working-key")
    #expect(harness.lifecycle.didConnectCount == 0)
  }

  @Test("Cancellation during lifecycle cleanup cannot commit a candidate session")
  func cancellationDuringLifecycleCleanup() async throws {
    let oldContext = try requestContext(
      server: "https://old.sure.example",
      authorization: .apiKey("old-key")
    )
    let lifecycle = ConnectionLifecycleSpy()
    lifecycle.suspendsConnectionPreparation = true
    let harness = makeHarness(
      context: oldContext,
      apiKey: "old-key",
      isAPIKeyVerified: true,
      lifecycle: lifecycle
    )
    harness.connection.serverURL = "https://new.sure.example"
    harness.connection.apiKey = "candidate-key"

    let task = Task { @MainActor in
      await harness.connection.connectWithAPIKey()
    }
    await lifecycle.waitUntilConnectionPreparationStarted()
    task.cancel()
    lifecycle.resumeConnectionPreparation()
    await task.value

    #expect(harness.connection.status == .connected)
    #expect(harness.credentials.snapshot.apiKey == "old-key")
    #expect(try await harness.session.requestContext() == oldContext)
    #expect(lifecycle.events == ["prepareForConnectionChange", "didConnect"])
  }

  @Test("Cancellation while acquiring credential exclusion cannot commit a candidate session")
  func cancellationWhileAcquiringCredentialExclusion() async throws {
    let oldContext = try requestContext(
      server: "https://old.sure.example",
      authorization: .apiKey("old-key")
    )
    let gate = CredentialChangeGate()
    let harness = makeHarness(
      context: oldContext,
      apiKey: "old-key",
      isAPIKeyVerified: true,
      beginCredentialChange: { await gate.begin() },
      endCredentialChange: { gate.end() }
    )
    harness.connection.serverURL = "https://new.sure.example"
    harness.connection.apiKey = "candidate-key"

    let task = Task { @MainActor in
      await harness.connection.connectWithAPIKey()
    }
    await gate.waitUntilStarted()
    task.cancel()
    gate.resume()
    await task.value

    #expect(harness.connection.status == .connected)
    #expect(harness.credentials.snapshot.apiKey == "old-key")
    #expect(try await harness.session.requestContext() == oldContext)
    #expect(gate.endCount == 1)
    #expect(harness.lifecycle.events == ["prepareForConnectionChange", "didConnect"])
  }

  @Test("Logout performs remote cleanup before clearing all local state")
  func logout() async throws {
    let oauthCredentials = try StoredOAuthCredentials(
      accessToken: "access-token",
      refreshToken: "refresh-token"
    )
    let context = try requestContext(
      server: "https://sure.example",
      authorization: .bearer("access-token")
    )
    let harness = makeHarness(
      context: context,
      oauthCredentials: oauthCredentials
    )

    await harness.connection.logOut()

    #expect(harness.connection.status == .notConnected)
    #expect(!harness.connection.isConfigured)
    #expect(harness.connection.apiKey.isEmpty)
    #expect(harness.credentials.snapshot.oauthCredentials == nil)
    #expect(harness.credentials.snapshot.apiKey == nil)
    #expect(harness.preferences.explicitlySignedOut)
    #expect(harness.lifecycle.events == ["prepareForLogout", "didLogOut"])
    #expect(harness.oauth.revocations.map(\.token) == ["access-token", "refresh-token"])
    do {
      _ = try await harness.session.requestContext()
      #expect(Bool(false))
    } catch let error as SureSessionError {
      #expect(error == .notConfigured)
    }
  }

  @Test("A verified replacement recovers from corrupt saved credentials")
  func replacementRecoversCorruptStorage() async throws {
    let harness = makeHarness(context: nil, credentialLoadFails: true)
    #expect(harness.connection.canLogOut)
    harness.connection.serverURL = "https://sure.example"
    harness.connection.apiKey = "replacement-key"

    await harness.connection.connectWithAPIKey()

    #expect(harness.connection.status == .connected)
    #expect(harness.credentials.snapshot.apiKey == "replacement-key")
    #expect(!harness.credentials.loadFails)
  }

  @Test("A fresh install allows Wallet without ever having subscription access")
  func walletWithoutSubscription() {
    let gate = BackendAccessGate()
    let harness = makeHarness(context: nil, accessGate: gate)
    #expect(!gate.isAllowed)
    #expect(!harness.preferences.hasConnectedToSure())
    #expect(!harness.connection.isConfigured)
    #expect(!harness.connection.isSignedOut)
    #expect(harness.connection.allowsWalletPreview)
  }

  @Test("Each sign-in is recorded by method and fixed category, a second factor prompt is not")
  func signInsAreRecorded() async throws {
    let recorder = ConnectionEventRecorderSpy()
    let mobile = MobileSSOAuthenticationFake(error: MobileSSOError.mfaRequired)
    let harness = makeHarness(context: nil, mobileSSO: mobile, recorder: recorder)
    harness.connection.email = "user@example.com"
    harness.connection.password = "test-password"
    await harness.connection.signInWithPassword()
    #expect(recorder.signIns.isEmpty)

    mobile.error = MobileSSOError.server(401)
    harness.connection.secondFactorCode = "123456"
    await harness.connection.signInWithPassword()
    #expect(recorder.signIns == [SignInReport(method: .password, failure: .credentialsRejected, httpStatus: 401, isDemo: false)])

    mobile.error = nil
    mobile.result = .authenticated(PasskeyOAuthTokens(accessToken: "access", refreshToken: "refresh"), deviceID: "device")
    harness.connection.secondFactorCode = "123456"
    await harness.connection.signInWithPassword()
    #expect(recorder.signIns.last == SignInReport(method: .password, isDemo: false))
  }

  @Test("A code Sure turns down is recorded; asking for one is not")
  func rejectedSecondFactorIsRecorded() async {
    let recorder = ConnectionEventRecorderSpy()
    let mobile = MobileSSOAuthenticationFake(error: MobileSSOError.mfaRequired)
    let harness = makeHarness(context: nil, mobileSSO: mobile, recorder: recorder)
    harness.connection.email = "user@example.com"
    harness.connection.password = "test-password"
    await harness.connection.signInWithPassword()
    #expect(recorder.signIns.isEmpty)
    harness.connection.secondFactorCode = "000000"
    await harness.connection.signInWithPassword()
    #expect(harness.connection.status == .requiresSecondFactor)
    #expect(recorder.signIns == [SignInReport(method: .password, failure: .secondFactorRejected, isDemo: false)])
  }

  @Test("A sign-in is recorded once saved, before the commit resets the analytics identity")
  func successIsRecordedBeforeIdentityReset() async {
    let recorder = ConnectionEventRecorderSpy()
    let lifecycle = ConnectionLifecycleSpy()
    let mobile = MobileSSOAuthenticationFake()
    mobile.result = .authenticated(PasskeyOAuthTokens(accessToken: "access", refreshToken: "refresh"), deviceID: "device")
    let harness = makeHarness(context: nil, mobileSSO: mobile, lifecycle: lifecycle, recorder: recorder)
    var commitsWhenRecorded: Int?
    recorder.onSignIn = { commitsWhenRecorded = lifecycle.committedConnectionChanges }
    harness.connection.email = "user@example.com"
    harness.connection.password = "test-password"
    await harness.connection.signInWithPassword()
    #expect(harness.connection.isConfigured)
    #expect(recorder.signIns == [SignInReport(method: .password, isDemo: false)])
    #expect(commitsWhenRecorded == 0)
    #expect(lifecycle.committedConnectionChanges == 1)
  }

  @Test("A sign-in stopped by the subscription is recorded")
  func lockedSignInIsRecorded() async {
    let recorder = ConnectionEventRecorderSpy()
    let harness = makeHarness(context: nil, accessGate: BackendAccessGate(), recorder: recorder)
    await harness.connection.signInWithPasskey()
    #expect(recorder.signIns == [SignInReport(method: .passkey, failure: .subscription, isDemo: false)])
  }

  @Test("Locked access prevents every sign-in method and still permits logout")
  func subscriptionGateBlocksAuthentication() async throws {
    let gate = BackendAccessGate()
    let verifier = VerificationSpy()
    let mobile = MobileSSOAuthenticationFake()
    let harness = makeHarness(context: nil, accessGate: gate, mobileSSO: mobile, verifier: verifier)
    harness.connection.apiKey = "test-key"
    harness.connection.email = "test@example.com"
    harness.connection.password = "test-password"
    await harness.connection.connectWithAPIKey()
    await harness.connection.signInWithPassword()
    await harness.connection.signInWithPasskey()
    await harness.connection.signIn(with: .apple)
    #expect(harness.oauth.signInServerURLs.isEmpty)
    #expect(mobile.providers.isEmpty)
    #expect(await verifier.contexts.isEmpty)
    #expect(!harness.connection.isConfigured)
    await harness.connection.logOut()
    #expect(harness.connection.isSignedOut)
  }

  @Test("Public demo credentials can connect without a StoreKit entitlement")
  func publicDemoWithoutSubscription() async throws {
    let gate = BackendAccessGate()
    let verifier = VerificationSpy()
    let harness = makeHarness(context: nil, accessGate: gate, verifier: verifier)
    harness.connection.serverURL = SureDemoServer.baseURL.absoluteString
    harness.connection.apiKey = "public-demo-key"

    #expect(harness.connection.isDemoServer)
    await harness.connection.connectWithAPIKey()

    #expect(harness.connection.status == .connected)
    #expect(harness.connection.isConfigured)
    #expect(await verifier.contexts.count == 1)
    #expect(harness.credentials.snapshot.apiKey == "public-demo-key")
    #expect(!gate.isAllowed)
  }

  @Test("Public demo password sign-in can connect without a StoreKit entitlement")
  func publicDemoPasswordWithoutSubscription() async {
    let gate = BackendAccessGate()
    let mobile = MobileSSOAuthenticationFake(result: .authenticated(
      PasskeyOAuthTokens(accessToken: "demo-access", refreshToken: "demo-refresh"),
      deviceID: "test-device"
    ))
    let harness = makeHarness(context: nil, accessGate: gate, mobileSSO: mobile)
    harness.connection.serverURL = "https://private.example"
    harness.connection.apiKey = "stale-key"
    harness.connection.prepareDemoSignIn()

    #expect(harness.connection.serverURL == SureDemoServer.baseURL.absoluteString)
    #expect(harness.connection.email == "user@example.com")
    #expect(harness.connection.password == "Password1!")
    #expect(harness.connection.apiKey.isEmpty)
    #expect(harness.connection.canSignInWithPassword)
    #expect(harness.connection.isDemoServer)

    await harness.connection.signInWithPassword()

    #expect(harness.connection.status == .connected)
    #expect(harness.connection.isConfigured)
    #expect(mobile.passwordEmails == ["user@example.com"])
    #expect(mobile.passwords == ["Password1!"])
    #expect(harness.connection.password.isEmpty)
    #expect(!gate.isAllowed)
  }

  @Test("Entering the demo clears an unfinished provider handoff")
  func demoEntryClearsOnboarding() async {
    let onboarding = MobileSSOOnboardingContext(
      linkingCode: "link-123", email: "person@example.com", firstName: nil, lastName: nil,
      allowsAccountCreation: false, hasPendingInvitation: false
    )
    let mobile = MobileSSOAuthenticationFake(result: .onboarding(onboarding))
    let harness = makeHarness(context: nil, accessGate: BackendAccessGate(), mobileSSO: mobile)
    harness.connection.serverURL = SureDemoServer.baseURL.absoluteString
    await harness.connection.signIn(with: .apple)
    #expect(harness.connection.pendingSSOOnboarding == onboarding)

    harness.connection.prepareDemoSignIn()

    #expect(harness.connection.pendingSSOOnboarding == nil)
    #expect(harness.connection.email == SureDemoServer.email)
    #expect(harness.connection.canSignInWithPassword)
  }

  @Test("Choosing your own server clears a demo draft, and leaves any other server alone")
  func serverEntryClearsDemoDraft() {
    let harness = makeHarness(context: nil, accessGate: BackendAccessGate())
    harness.connection.prepareDemoSignIn()
    harness.connection.prepareServerSignIn()
    #expect(harness.connection.serverURL.isEmpty)
    #expect(harness.connection.email.isEmpty)
    #expect(harness.connection.password.isEmpty)
    #expect(!harness.connection.isDemoServer)

    harness.connection.serverURL = "https://private.example"
    harness.connection.email = "person@example.com"
    harness.connection.prepareServerSignIn()
    #expect(harness.connection.serverURL == "https://private.example")
    #expect(harness.connection.email == "person@example.com")
  }

  @Test("Wallet preview returns after logout and relaunch, but not subscription suspension")
  func onboardingPreviewBoundary() async {
    let gate = entitledTestGate()
    let harness = makeHarness(context: nil, accessGate: gate)
    #expect(harness.connection.allowsWalletPreview)
    harness.connection.apiKey = "test-key"
    await harness.connection.connectWithAPIKey()
    #expect(!harness.connection.allowsWalletPreview)
    #expect(harness.preferences.hasConnectedToSure())
    gate.update(expiration: nil)
    #expect(!harness.connection.allowsWalletPreview)
    await harness.connection.logOut()
    #expect(harness.connection.allowsWalletPreview)
    #expect(harness.preferences.hasConnectedToSure())

    let initialState = SureConnectionInitialState.load(
      credentials: harness.credentials, preferences: harness.preferences
    )
    let relaunched = SureConnection(
      initialState: initialState,
      session: SureSession(context: initialState.requestContext),
      credentials: harness.credentials,
      preferences: harness.preferences,
      oauth: harness.oauth,
      mobileSSO: MobileSSOAuthenticationFake(),
      verify: { _ in },
      beginCredentialChange: {},
      endCredentialChange: {},
      lifecycle: ConnectionLifecycleSpy(),
      accessGate: entitledTestGate()
    )
    #expect(relaunched.isSignedOut)
    #expect(relaunched.allowsWalletPreview)
    relaunched.apiKey = "test-key"
    await relaunched.connectWithAPIKey()
    #expect(relaunched.isConfigured)
    #expect(!relaunched.allowsWalletPreview)
  }

  @Test("The cancel intent discards a verified candidate before it commits")
  func cancelIntent() async {
    let lifecycle = ConnectionLifecycleSpy()
    lifecycle.suspendsConnectionPreparation = true
    let harness = makeHarness(context: nil, lifecycle: lifecycle)
    harness.connection.apiKey = "candidate"
    let task = Task { await harness.connection.connectWithAPIKey() }
    await lifecycle.waitUntilConnectionPreparationStarted()
    harness.connection.cancelAuthentication()
    lifecycle.resumeConnectionPreparation()
    await task.value
    #expect(!harness.connection.isConfigured)
    #expect(harness.connection.status == .notConnected)
    #expect(harness.credentials.snapshot.session == nil)
  }

  @Test("Logout reports a failed disk cleanup while keeping the session signed out")
  func logoutCleanupFailure() async {
    let lifecycle = ConnectionLifecycleSpy()
    lifecycle.dataCleanupFailure = .cleanup
    let harness = makeHarness(context: nil, lifecycle: lifecycle)
    await harness.connection.logOut()
    #expect(harness.connection.isSignedOut)
    #expect(!harness.connection.isConfigured)
    #expect(harness.connection.status == .failed(DataFailure.cleanup.localizedDescription))
    #expect(harness.connection.canLogOut)
    lifecycle.dataCleanupFailure = nil
    await harness.connection.logOut()
    #expect(harness.connection.status == .notConnected)
  }

  @Test("A Log Out counts as finished only after its app data reset, even when cleanup fails",
    arguments: [false, true])
  func logoutCompletesAfterReset(cleanupFails: Bool) async {
    let lifecycle = ConnectionLifecycleSpy()
    if cleanupFails { lifecycle.dataCleanupFailure = .cleanup }
    let harness = makeHarness(context: nil, lifecycle: lifecycle)
    var countDuringReset: Int?
    var signedOutDuringReset: Bool?
    lifecycle.onDidLogOut = {
      countDuringReset = harness.connection.completedLogOuts
      signedOutDuringReset = harness.connection.isSignedOut
    }
    #expect(harness.connection.completedLogOuts == 0)

    await harness.connection.logOut()

    // isSignedOut is already true while the reset runs, so first run must not
    // be rebuilt from it; completedLogOuts moves only afterwards.
    #expect(signedOutDuringReset == true)
    #expect(countDuringReset == 0)
    #expect(harness.connection.completedLogOuts == 1)
  }

  @Test("Wallet early access closed by Log Out's reset stays closed in the rebuilt first run",
    arguments: [false, true])
  func firstRunAfterLogOutKeepsWalletHeldBack(cleanupFails: Bool) async throws {
    let domain = "SureConnectionTests.firstRun.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    WalletOnlyAccess(defaults: defaults).open()
    let resetter = ApplicationDataResetter(
      defaults: defaults, domain: domain,
      appSupportDirectory: FileManager.default.temporaryDirectory.appendingPathComponent(domain),
      clearSecrets: { if cleanupFails { throw DataFailure.cleanup } }
    )
    let lifecycle = ConnectionLifecycleSpy()
    let harness = makeHarness(context: nil, lifecycle: lifecycle)
    func firstRun() -> FirstRunStore? {
      FirstRunAssembly.makeStore(defaults: defaults, isConfigured: harness.connection.isConfigured,
        afterLogOut: true, walletAvailable: true, serverOffer: { .unknown },
        connectWallet: { true })
    }
    // What the old trigger saw: isSignedOut is already true, the reset not yet run.
    var builtBeforeReset: FirstRunStore?
    lifecycle.onDidLogOut = {
      builtBeforeReset = firstRun()
      do { try resetter.reset() } catch { lifecycle.dataCleanupFailure = .cleanup }
    }
    var builtAfterLogOut: FirstRunStore?
    let before = harness.connection.completedLogOuts

    await harness.connection.logOut()
    // ApplicationView rebuilds first run when completedLogOuts moves.
    if harness.connection.completedLogOuts != before { builtAfterLogOut = firstRun() }

    #expect(builtBeforeReset?.walletComingSoon == false)
    let store = try #require(builtAfterLogOut)
    #expect(store.walletComingSoon)
    #expect(!WalletOnlyAccess(defaults: defaults).isOpen)
  }

  // MARK: New accounts and single sign-on onboarding

  @Test("Sign-up commits the new account's tokens like any mobile sign-in")
  func signUpCommits() async throws {
    let mobile = MobileSSOAuthenticationFake(result: .authenticated(
      PasskeyOAuthTokens(accessToken: "signup-access", refreshToken: "signup-refresh"), deviceID: "device-123"))
    let harness = makeHarness(context: nil, mobileSSO: mobile)
    harness.connection.firstName = " Taylor "
    harness.connection.email = " person@example.com "
    harness.connection.password = "Password1!"
    harness.connection.inviteCode = "invite-1"
    #expect(harness.connection.canSignUp)

    await harness.connection.signUp()

    #expect(harness.connection.status == .connected)
    #expect(mobile.signUps == [SignUpDetails(email: "person@example.com", password: "Password1!",
      firstName: "Taylor", lastName: nil, inviteCode: "invite-1")])
    let session = try #require(harness.credentials.snapshot.oauthSession)
    #expect(session.credentials.accessToken == "signup-access")
    #expect(session.credentials.refreshToken == "signup-refresh")
    #expect(session.tokenSource == .mobileDevice(deviceID: "device-123"))
    #expect(session.isVerified)
    #expect(harness.connection.password.isEmpty)
    #expect(harness.connection.inviteCode.isEmpty)
    #expect(harness.connection.firstName.isEmpty)
  }

  @Test("Details that break Sure's rule are never sent")
  func signUpNeedsValidDetails() async {
    let mobile = MobileSSOAuthenticationFake()
    let connection = makeHarness(context: nil, mobileSSO: mobile).connection
    connection.email = "person@example.com"
    connection.password = "password"
    #expect(connection.signUpProblem == .passwordNeedsMixedCase)
    #expect(!connection.canSignUp)
    await connection.signUp()
    #expect(mobile.signUps.isEmpty)
    #expect(connection.status == .notConnected)
  }

  @Test("A sign-up Sure rejects commits nothing and says why")
  func signUpRejected() async {
    let mobile = MobileSSOAuthenticationFake(error: MobileSSOError.rejected(["Email has already been taken"]))
    let harness = makeHarness(context: nil, mobileSSO: mobile)
    harness.connection.email = "person@example.com"
    harness.connection.password = "Password1!"
    await harness.connection.signUp()
    #expect(harness.connection.status == .failed("Email has already been taken."))
    #expect(!harness.connection.isConfigured)
    #expect(harness.credentials.snapshot.session == nil)
    #expect(harness.lifecycle.events.isEmpty)

    mobile.error = MobileSSOError.inviteCodeRequired
    await harness.connection.signUp()
    #expect(harness.connection.status == .failed(MobileSSOError.inviteCodeRequired.localizedDescription))
  }

  @Test("Sign-up needs backend access like every other way in")
  func signUpIsGated() async {
    let mobile = MobileSSOAuthenticationFake(result: .authenticated(
      PasskeyOAuthTokens(accessToken: "access", refreshToken: "refresh"), deviceID: "device"))
    let harness = makeHarness(context: nil, accessGate: BackendAccessGate(), mobileSSO: mobile)
    harness.connection.email = "person@example.com"
    harness.connection.password = "Password1!"
    await harness.connection.signUp()
    #expect(mobile.signUps.isEmpty)
    #expect(!harness.connection.isConfigured)
    #expect(harness.credentials.snapshot.session == nil)
  }

  @Test("Linking keeps the hand-off open until Sure accepts the account")
  func linkSSOAccount() async throws {
    let onboarding = MobileSSOOnboardingContext(linkingCode: "link-123", email: "person@example.com",
      firstName: "Taylor", lastName: "Lee", allowsAccountCreation: false, hasPendingInvitation: false)
    let mobile = MobileSSOAuthenticationFake(result: .onboarding(onboarding))
    let harness = makeHarness(context: nil, mobileSSO: mobile)
    await harness.connection.signIn(with: .google)
    harness.connection.adoptSSOOnboardingDetails()
    #expect(harness.connection.email == "person@example.com")
    #expect(harness.connection.firstName == "Taylor")
    #expect(!harness.connection.canLinkSSOAccount)
    #expect(!harness.connection.canCreateSSOAccount)

    harness.connection.password = "wrong-password"
    mobile.error = MobileSSOError.linkRejected
    await harness.connection.linkSSOAccount()
    #expect(harness.connection.status == .failed(MobileSSOError.linkRejected.localizedDescription))
    #expect(harness.connection.pendingSSOOnboarding == onboarding)
    #expect(harness.connection.password.isEmpty)
    #expect(harness.credentials.snapshot.session == nil)

    harness.connection.password = "Password1!"
    mobile.error = nil
    mobile.result = .authenticated(
      PasskeyOAuthTokens(accessToken: "link-access", refreshToken: "link-refresh"), deviceID: "device-123")
    await harness.connection.linkSSOAccount()
    #expect(mobile.links == [
      ["link-123", "person@example.com", "wrong-password"], ["link-123", "person@example.com", "Password1!"]
    ])
    #expect(harness.connection.status == .connected)
    #expect(harness.connection.pendingSSOOnboarding == nil)
    #expect(harness.credentials.snapshot.oauthSession?.tokenSource == .mobileDevice(deviceID: "device-123"))
    #expect(harness.connection.password.isEmpty)

    // A code that is no longer pending cannot be sent again.
    await harness.connection.createSSOAccount()
    #expect(mobile.creations.isEmpty)
  }

  @Test("An account that needs a second factor cannot be linked, and nothing is committed")
  func linkNeedsSecondFactor() async {
    let onboarding = MobileSSOOnboardingContext(linkingCode: "link-123", email: "person@example.com",
      firstName: nil, lastName: nil, allowsAccountCreation: false, hasPendingInvitation: false)
    let mobile = MobileSSOAuthenticationFake(result: .onboarding(onboarding))
    let harness = makeHarness(context: nil, mobileSSO: mobile)
    await harness.connection.signIn(with: .apple)
    harness.connection.adoptSSOOnboardingDetails()
    harness.connection.password = "Password1!"
    mobile.error = MobileSSOError.linkNeedsSecondFactor
    await harness.connection.linkSSOAccount()
    #expect(harness.connection.status == .failed(MobileSSOError.linkNeedsSecondFactor.localizedDescription))
    #expect(!harness.connection.requiresSecondFactor)
    #expect(harness.credentials.snapshot.session == nil)

    harness.connection.cancelSSOOnboarding()
    #expect(harness.connection.pendingSSOOnboarding == nil)
  }

  @Test("A new account from single sign-on is made only where the server allows it")
  func createSSOAccount() async throws {
    let onboarding = MobileSSOOnboardingContext(linkingCode: "link-123", email: "person@example.com",
      firstName: "Taylor", lastName: nil, allowsAccountCreation: true, hasPendingInvitation: false)
    let mobile = MobileSSOAuthenticationFake(result: .onboarding(onboarding))
    let harness = makeHarness(context: nil, mobileSSO: mobile)
    await harness.connection.signIn(with: .google)
    harness.connection.adoptSSOOnboardingDetails()
    harness.connection.lastName = " Lee "
    #expect(harness.connection.canCreateSSOAccount)

    mobile.error = MobileSSOError.rejected([])
    await harness.connection.createSSOAccount()
    #expect(harness.connection.pendingSSOOnboarding == onboarding)
    #expect(!harness.connection.isConfigured)

    mobile.error = nil
    mobile.result = .authenticated(
      PasskeyOAuthTokens(accessToken: "new-access", refreshToken: "new-refresh"), deviceID: "device-123")
    await harness.connection.createSSOAccount()
    #expect(mobile.creations == [["link-123", "Taylor", "Lee"], ["link-123", "Taylor", "Lee"]])
    #expect(harness.connection.status == .connected)
    #expect(harness.connection.pendingSSOOnboarding == nil)
    #expect(harness.credentials.snapshot.oauthSession?.credentials.accessToken == "new-access")
    #expect(harness.connection.lastName.isEmpty)
  }

  @Test("Deleting the account ends in the same sign-out as Log Out")
  func deleteAccountSignsOut() async throws {
    let context = try requestContext(server: "https://sure.example", authorization: .bearer("access"))
    let harness = makeHarness(context: context,
      oauthCredentials: try StoredOAuthCredentials(accessToken: "access", refreshToken: "refresh"))
    let client = AccountManagementClientFake()
    let connection = harness.connection
    let store = AccountManagementStore(client: client, signOut: { await connection.logOut() })
    #expect(connection.isConfigured)

    client.delete = [.failure(SureAPIError.validation)]
    await store.deleteAccount()
    #expect(connection.isConfigured)
    #expect(harness.credentials.snapshot.session != nil)
    #expect(harness.lifecycle.events.isEmpty)

    await store.deleteAccount()
    #expect(client.calls == ["deleteAccount", "deleteAccount"])
    #expect(connection.status == .notConnected)
    #expect(connection.isSignedOut)
    #expect(!connection.isConfigured)
    #expect(harness.credentials.snapshot.session == nil)
    #expect(harness.preferences.explicitlySignedOut)
    #expect(harness.lifecycle.events == ["prepareForLogout", "didLogOut"])
    #expect((try? await harness.session.requestContext()) == nil)
  }

  private func makeHarness(
    context: SureRequestContext?,
    accessGate: BackendAccessGate? = nil,
    oauthCredentials: StoredOAuthCredentials? = nil,
    apiKey: String? = nil,
    isAPIKeyVerified: Bool = false,
    credentialLoadFails: Bool = false,
    oauth: OAuthAuthenticationFake? = nil,
    mobileSSO suppliedMobileSSO: MobileSSOAuthenticationFake? = nil,
    verifier: VerificationSpy = VerificationSpy(),
    lifecycle suppliedLifecycle: ConnectionLifecycleSpy? = nil,
    beginCredentialChange: @escaping () async -> Void = { },
    endCredentialChange: @escaping () async -> Void = { },
    recorder: (any ConnectionEventRecording)? = nil
  ) -> ConnectionHarness {
    let oauth = oauth ?? OAuthAuthenticationFake(
      tokens: PasskeyOAuthTokens(accessToken: "new-access", refreshToken: "new-refresh")
    )
    let mobileSSO = suppliedMobileSSO ?? MobileSSOAuthenticationFake()
    let baseURL = context?.baseURL ?? URL(string: "https://sure.example")!
    let storedSession: StoredAuthenticatedSession?
    if let oauthCredentials,
       let oauthSession = try? StoredOAuthSession(
         serverURL: baseURL,
         credentials: oauthCredentials,
         isVerified: true
       ) {
      storedSession = .oauth(oauthSession)
    } else if let apiKey,
              let apiKeySession = try? StoredAPIKeySession(
                serverURL: baseURL,
                apiKey: apiKey,
                isVerified: isAPIKeyVerified
              ) {
      storedSession = .apiKey(apiKeySession)
    } else {
      storedSession = nil
    }
    let snapshot = StoredCredentialSnapshot(session: storedSession)
    let credentials = CredentialRepositoryFake(snapshot: snapshot)
    credentials.loadFails = credentialLoadFails
    let preferences = ConnectionPreferencesFake(
      serverURL: context?.baseURL.absoluteString ?? "https://sure.example"
    )
    let lifecycle = suppliedLifecycle ?? ConnectionLifecycleSpy()
    let session = SureSession(context: context)
    let initialState = SureConnectionInitialState(
      serverURL: preferences.savedServerURL,
      credentials: snapshot,
      isExplicitlySignedOut: false,
      requestContext: context,
      initializationError: credentialLoadFails
        ? CredentialRepositoryError.invalidStoredCredentials.localizedDescription
        : nil
    )
    let connection = SureConnection(
      initialState: initialState,
      session: session,
      credentials: credentials,
      preferences: preferences,
      oauth: oauth,
      mobileSSO: mobileSSO,
      verify: { context in try await verifier.verify(context) },
      beginCredentialChange: beginCredentialChange,
      endCredentialChange: endCredentialChange,
      lifecycle: lifecycle,
      accessGate: accessGate ?? entitledTestGate(),
      recorder: recorder
    )
    return ConnectionHarness(
      connection: connection,
      session: session,
      credentials: credentials,
      preferences: preferences,
      oauth: oauth,
      lifecycle: lifecycle
    )
  }

  private func requestContext(
    server: String,
    authorization: SureRequestAuthorization
  ) throws -> SureRequestContext {
    try SureRequestContext(
      baseURL: #require(URL(string: server)),
      authorization: authorization
    )
  }
}

@MainActor
private struct ConnectionHarness {
  var connection: SureConnection
  var session: SureSession
  var credentials: CredentialRepositoryFake
  var preferences: ConnectionPreferencesFake
  var oauth: OAuthAuthenticationFake
  var lifecycle: ConnectionLifecycleSpy
}

private final class CredentialRepositoryFake: CredentialRepository, @unchecked Sendable {
  var snapshot: StoredCredentialSnapshot
  var failNextOAuthWrite = false
  var failNextAPIKeyWrite = false
  var loadFails = false

  init(
    snapshot: StoredCredentialSnapshot = StoredCredentialSnapshot(
      session: nil
    )
  ) {
    self.snapshot = snapshot
  }

  func loadCredentials() throws -> StoredCredentialSnapshot {
    if loadFails { throw CredentialRepositoryError.invalidStoredCredentials }
    return snapshot
  }

  func replaceSession(_ session: StoredAuthenticatedSession?) throws {
    if failNextOAuthWrite || failNextAPIKeyWrite {
      failNextOAuthWrite = false
      failNextAPIKeyWrite = false
      throw CredentialRepositoryError.persistenceFailed
    }
    snapshot = StoredCredentialSnapshot(session: session)
    loadFails = false
  }
}

private final class ConnectionPreferencesFake: ConnectionPreferences, @unchecked Sendable {
  var savedServerURL: String
  var explicitlySignedOut: Bool
  var hasConnected = false
  func hasConnectedToSure() -> Bool { hasConnected }
  func setHasConnectedToSure(_ connected: Bool) { hasConnected = connected }

  init(serverURL: String, explicitlySignedOut: Bool = false) {
    savedServerURL = serverURL
    self.explicitlySignedOut = explicitlySignedOut
  }

  func serverURL() -> String? { savedServerURL }
  func setServerURL(_ serverURL: String) { savedServerURL = serverURL }
  func isExplicitlySignedOut() -> Bool { explicitlySignedOut }
  func setExplicitlySignedOut(_ isSignedOut: Bool) { explicitlySignedOut = isSignedOut }
}

@MainActor
private final class OAuthAuthenticationFake: OAuthAuthenticating {
  struct Revocation: Equatable {
    var token: String
    var serverURL: String
  }

  var tokens: PasskeyOAuthTokens?
  var error: Error?
  private(set) var signInServerURLs: [String] = []
  private(set) var revocations: [Revocation] = []

  init(tokens: PasskeyOAuthTokens? = nil, error: Error? = nil) {
    self.tokens = tokens
    self.error = error
  }

  convenience init(error: Error) {
    self.init(tokens: nil, error: error)
  }

  func signIn(serverURL: String) async throws -> PasskeyOAuthTokens {
    signInServerURLs.append(serverURL)
    if let error { throw error }
    return try #require(tokens)
  }

  func revoke(token: String, serverURL: String) async {
    revocations.append(Revocation(token: token, serverURL: serverURL))
  }
}

@MainActor
private final class MobileSSOAuthenticationFake: MobileSSOAuthenticating {
  var result: MobileSSOResult?
  var error: Error?
  private(set) var providers: [SSOProvider] = []
  private(set) var passwordEmails: [String] = []
  private(set) var passwords: [String] = []
  private(set) var otpCodes: [String?] = []
  var onPasswordSignIn: (@MainActor () -> Void)?

  init(result: MobileSSOResult? = nil, error: Error? = nil) {
    self.result = result
    self.error = error
  }

  func signIn(
    email: String,
    password: String,
    otpCode: String?,
    serverURL: String
  ) async throws -> MobileSSOResult {
    passwordEmails.append(email)
    passwords.append(password)
    otpCodes.append(otpCode)
    onPasswordSignIn?()
    if let error { throw error }
    return try #require(result)
  }

  func signIn(
    provider: SSOProvider,
    serverURL: String
  ) async throws -> MobileSSOResult {
    providers.append(provider)
    if let error { throw error }
    return try #require(result)
  }

  private(set) var signUps: [SignUpDetails] = []
  private(set) var links: [[String]] = []
  private(set) var creations: [[String?]] = []

  func signUp(_ details: SignUpDetails, serverURL: String) async throws -> MobileSSOResult {
    signUps.append(details)
    if let error { throw error }
    return try #require(result)
  }

  func linkAccount(
    linkingCode: String,
    email: String,
    password: String,
    serverURL: String
  ) async throws -> MobileSSOResult {
    links.append([linkingCode, email, password])
    if let error { throw error }
    return try #require(result)
  }

  func createAccount(
    linkingCode: String,
    firstName: String?,
    lastName: String?,
    serverURL: String
  ) async throws -> MobileSSOResult {
    creations.append([linkingCode, firstName, lastName])
    if let error { throw error }
    return try #require(result)
  }
}

private actor VerificationSpy {
  var contexts: [SureRequestContext] = []
  var error: Error?

  init(error: Error? = nil) {
    self.error = error
  }

  func verify(_ context: SureRequestContext) throws {
    contexts.append(context)
    if let error { throw error }
  }
}

@MainActor
private final class ConnectionLifecycleSpy: SureConnectionLifecycleHandling {
  var dataCleanupFailure: DataFailure?
  private(set) var didConnectCount = 0
  var onDidConnect: (() -> Void)?
  private(set) var events: [String] = []
  var suspendsConnectionPreparation = false
  private var didStartConnectionPreparation = false
  private var connectionPreparationContinuation: CheckedContinuation<Void, Never>?
  private var connectionPreparationWaiters: [CheckedContinuation<Void, Never>] = []

  func didConnect() async {
    didConnectCount += 1
    events.append("didConnect")
    onDidConnect?()
  }

  func prepareForConnectionChange() async {
    events.append("prepareForConnectionChange")
    guard suspendsConnectionPreparation else { return }
    didStartConnectionPreparation = true
    let waiters = connectionPreparationWaiters
    connectionPreparationWaiters.removeAll()
    waiters.forEach { $0.resume() }
    await withCheckedContinuation { continuation in
      connectionPreparationContinuation = continuation
    }
  }

  func prepareForLogout() async {
    events.append("prepareForLogout")
  }

  /// Counted apart from `events`, which other tests compare whole.
  private(set) var committedConnectionChanges = 0
  func didCommitConnectionChange() async {
    committedConnectionChanges += 1
  }

  var onDidLogOut: (() -> Void)?

  func didLogOut() {
    events.append("didLogOut")
    onDidLogOut?()
  }

  func waitUntilConnectionPreparationStarted() async {
    guard !didStartConnectionPreparation else { return }
    await withCheckedContinuation { continuation in
      connectionPreparationWaiters.append(continuation)
    }
  }

  func resumeConnectionPreparation() {
    connectionPreparationContinuation?.resume()
    connectionPreparationContinuation = nil
  }
}

@MainActor
private final class CredentialChangeGate {
  private(set) var endCount = 0
  private var didStart = false
  private var continuation: CheckedContinuation<Void, Never>?
  private var startWaiters: [CheckedContinuation<Void, Never>] = []

  func begin() async {
    didStart = true
    let waiters = startWaiters
    startWaiters.removeAll()
    waiters.forEach { $0.resume() }
    await withCheckedContinuation { continuation in
      self.continuation = continuation
    }
  }

  func end() {
    endCount += 1
  }

  func waitUntilStarted() async {
    guard !didStart else { return }
    await withCheckedContinuation { continuation in
      startWaiters.append(continuation)
    }
  }

  func resume() {
    continuation?.resume()
    continuation = nil
  }
}

@MainActor
final class ConnectionEventRecorderSpy: ConnectionEventRecording {
  private(set) var serverChecks: [ServerCheckReport] = []
  private(set) var signIns: [SignInReport] = []
  func record(_ report: ServerCheckReport) { serverChecks.append(report) }
  var onSignIn: (() -> Void)?
  func record(_ report: SignInReport) {
    signIns.append(report)
    onSignIn?()
  }
}
