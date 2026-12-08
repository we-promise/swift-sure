import Foundation
import Testing
@testable import Sure

@MainActor
struct ConnectionTroubleshootingTests {
  private let build = ConnectionTroubleshooting.Build(version: "2026.12", build: "42", system: "iOS 26.1")

  @Test func aFailedCheckIsReportedByCategoryOnly() {
    let diagnostics = DiagnosticRecordSpy()
    let analytics = UsageEventSpy()
    let troubleshooting = ConnectionTroubleshooting(diagnostics: diagnostics, analytics: analytics, build: build,
      now: { Date(timeIntervalSince1970: 1_800_000_000) })
    troubleshooting.record(ServerCheckReport(failure: .timedOut, attempts: 2, duration: .milliseconds(60_200),
      address: ServerAddressShape(host: .tailscale, hasPort: false, hasPath: false)))

    #expect(diagnostics.records == [.serverCheckFailed(failure: .timedOut, attempts: 2, httpStatus: nil)])
    #expect(analytics.events == [.serverCheck(failure: .timedOut)])
    let details = troubleshooting.details
    #expect(details.hasPrefix("Sure 2026.12 (42), iOS 26.1\n"))
    #expect(details.contains("failed, timed_out, 2 tries, 60.2 s"))
    #expect(details.contains("Address: tailscale"))
  }

  @Test func aCancelledCheckIsForgotten() {
    let diagnostics = DiagnosticRecordSpy()
    let troubleshooting = ConnectionTroubleshooting(diagnostics: diagnostics, analytics: nil, build: build)
    troubleshooting.record(ServerCheckReport(failure: .cancelled, attempts: 1, duration: .zero))
    #expect(!troubleshooting.hasDetails)
    #expect(diagnostics.records.isEmpty)
  }

  @Test func aServerThatAnsweredIsCountedButNotAnIssue() {
    let diagnostics = DiagnosticRecordSpy()
    let analytics = UsageEventSpy()
    let troubleshooting = ConnectionTroubleshooting(diagnostics: diagnostics, analytics: analytics, build: build)
    troubleshooting.record(ServerCheckReport(httpStatus: 200, attempts: 1, duration: .milliseconds(30)))
    #expect(diagnostics.records.isEmpty)
    #expect(analytics.events == [.serverCheck(failure: nil)])
    #expect(troubleshooting.details.contains("found Sure, 1 try, 0.0 s, HTTP 200"))
  }

  @Test func signInsAreKeptWithTheirMethod() {
    let diagnostics = DiagnosticRecordSpy()
    let analytics = UsageEventSpy()
    let troubleshooting = ConnectionTroubleshooting(diagnostics: diagnostics, analytics: analytics, build: build)
    troubleshooting.record(SignInReport(method: .password, failure: .credentialsRejected, httpStatus: 401, isDemo: false))
    troubleshooting.record(SignInReport(method: .provider, isDemo: false))

    #expect(diagnostics.records == [.signInFailed(method: .password, failure: .credentialsRejected, httpStatus: 401)])
    #expect(analytics.events == [
      .signIn(method: .password, failure: .credentialsRejected, isDemo: false),
      .signIn(method: .provider, failure: nil, isDemo: false)
    ])
    #expect(troubleshooting.details.contains("provider, signed in"))
  }

  @Test func theDetailsNeverCarryTheAddress() {
    let troubleshooting = ConnectionTroubleshooting(diagnostics: nil, analytics: nil, build: build)
    let url = URL(string: "https://sure.tail6bcba3.ts.net:8443/finance")!
    troubleshooting.record(ServerCheckReport(failure: .hostNotFound, attempts: 1, duration: .seconds(1),
      address: ServerAddressShape(url)))
    #expect(!troubleshooting.details.contains("tail6bcba3"))
    #expect(!troubleshooting.details.contains("finance"))
    #expect(!troubleshooting.details.contains("8443"))
    #expect(troubleshooting.details.contains("Address: tailscale, own port, with a path"))
  }
}

@MainActor
final class UsageEventSpy: UsageAnalytics {
  private(set) var events: [UsageEvent] = []
  func capture(_ event: UsageEvent) { events.append(event) }
  func resetIdentity() {}
}
