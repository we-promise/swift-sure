import Foundation
import Observation

/// Keeps the last server check and sign-in of this launch so a person can
/// share what went wrong, and reports their fixed categories to diagnostics
/// and analytics. Nothing is saved to disk. The shared details never carry
/// the address, an email, a credential or the server's own words.
@MainActor
@Observable
final class ConnectionTroubleshooting: ConnectionEventRecording {
  /// Which copy of the app on which system, for the first line of the details.
  struct Build: Equatable, Sendable {
    var version: String
    var build: String
    var system: String

    static func current(bundle: Bundle = .main, process: ProcessInfo = .processInfo) -> Build {
      Build(
        version: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?",
        build: bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?",
        system: Self.systemName + " " + process.operatingSystemVersionString
      )
    }

    private static var systemName: String {
      #if os(macOS)
      "macOS"
      #elseif os(watchOS)
      "watchOS"
      #else
      "iOS"
      #endif
    }
  }

  struct Entry<Report: Equatable>: Equatable {
    var report: Report
    var at: Date
  }

  private(set) var serverCheck: Entry<ServerCheckReport>?
  private(set) var signIn: Entry<SignInReport>?
  private let diagnostics: (any DiagnosticsLogging)?
  private let analytics: (any UsageAnalytics)?
  private let build: Build
  private let now: () -> Date

  init(diagnostics: (any DiagnosticsLogging)?, analytics: (any UsageAnalytics)?, build: Build,
       now: @escaping () -> Date = { Date() }) {
    self.diagnostics = diagnostics
    self.analytics = analytics
    self.build = build
    self.now = now
  }

  var hasDetails: Bool { serverCheck != nil || signIn != nil }

  func record(_ report: ServerCheckReport) {
    guard report.failure != .cancelled else { return }
    serverCheck = Entry(report: report, at: now())
    if let failure = report.failure {
      diagnostics?.log(.serverCheckFailed(failure: failure, attempts: report.attempts, httpStatus: report.httpStatus))
      analytics?.capture(.serverCheck(failure: failure))
    } else {
      analytics?.capture(.serverCheck(failure: nil))
    }
  }

  func record(_ report: SignInReport) {
    signIn = Entry(report: report, at: now())
    if let failure = report.failure {
      diagnostics?.log(.signInFailed(method: report.method, failure: failure, httpStatus: report.httpStatus))
    }
    analytics?.capture(.signIn(method: report.method, failure: report.failure, isDemo: report.isDemo))
  }

  /// Plain text to paste into a bug report or a chat. Written in English on
  /// purpose: it is read by whoever looks after the app, not shown as UI.
  var details: String {
    var lines = ["Sure \(build.version) (\(build.build)), \(build.system)"]
    if let serverCheck {
      let report = serverCheck.report
      var line = "Server check at \(Self.time(serverCheck.at)): "
      line += report.failure.map { "failed, \($0.rawValue)" } ?? "found Sure"
      line += ", \(report.attempts) \(report.attempts == 1 ? "try" : "tries")"
      line += ", \(Self.seconds(report.duration))"
      if let status = report.httpStatus { line += ", HTTP \(status)" }
      lines.append(line)
      if let address = report.address {
        var shape = "Address: \(address.host.rawValue)"
        if address.hasPort { shape += ", own port" }
        if address.hasPath { shape += ", with a path" }
        lines.append(shape)
      }
    }
    if let signIn {
      let report = signIn.report
      var line = "Sign-in at \(Self.time(signIn.at)): \(report.method.rawValue)"
      if report.isDemo { line += " to the demo" }
      line += report.failure.map { ", failed, \($0.rawValue)" } ?? ", signed in"
      if let status = report.httpStatus { line += ", HTTP \(status)" }
      lines.append(line)
    }
    return lines.joined(separator: "\n")
  }

  private static func time(_ date: Date) -> String {
    date.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).timeZone(separator: .omitted))
  }

  private static func seconds(_ duration: Duration) -> String {
    let value = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    return String(format: "%.1f s", value)
  }
}
