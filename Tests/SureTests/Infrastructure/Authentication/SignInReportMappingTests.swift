import Foundation
import SureKit
import Testing
@testable import Sure

struct SignInReportMappingTests {
  @Test func errorsBecomeFixedCategories() {
    let cases: [(any Error, SignInFailure, Int?)] = [
      (MobileSSOError.server(401), .credentialsRejected, 401),
      (MobileSSOError.server(500), .server, 500),
      (MobileSSOError.transport, .transport, nil),
      (MobileSSOError.signInFailed, .providerFailed, nil),
      (MobileSSOError.rejected(["Email has already been taken"]), .accountRejected, nil),
      (MobileSSOError.linkExpired, .linkFailed, nil),
      (PasskeyOAuthError.missingClientRegistration, .registration, nil),
      (PasskeyOAuthError.rejected(.tokenExchange, .invalidGrant, 400), .credentialsRejected, 400),
      (PasskeyOAuthError.rejected(.registration, nil, 422), .registration, 422),
      (PasskeyOAuthError.transport, .transport, nil),
      (BackendAccessError.subscriptionRequired, .subscription, nil),
      (URLError(.timedOut), .timedOut, nil),
      (URLError(.cannotFindHost), .transport, nil),
      (MobileSSOError.timedOut, .timedOut, nil),
      (PasskeyOAuthError.timedOut, .timedOut, nil),
      (SureAPIError.unauthorized, .credentialsRejected, 401),
      (SureAPIError.forbidden, .permission, 403),
      (SureAPIError.server(503), .server, 503),
      (SureAPIError.unexpectedStatus(418), .server, 418),
      (DataFailure.authorization, .permission, nil)
    ]
    for (error, failure, status) in cases {
      let (found, foundStatus) = SignInReport.classify(error)
      #expect(found == failure, "\(error)")
      #expect(foundStatus == status, "\(error)")
    }
  }

  @Test func theServersOwnWordsNeverCrossTheBoundary() {
    let report = SignInReport(method: .password(email: "jane@example.com", password: "secret"),
      error: MobileSSOError.rejected(["jane@example.com is taken"]), isDemo: false)
    #expect(report == SignInReport(method: .password, failure: .accountRejected, httpStatus: nil, isDemo: false))
  }

  @Test func everyVocabularyTermIsLowercaseWithoutSpaces() {
    let terms = SignInFailure.allCases.map(\.rawValue) + SignInMethod.allCases.map(\.rawValue)
      + ServerCheckFailure.allCases.map(\.rawValue)
    for term in terms {
      #expect(term == term.lowercased())
      #expect(!term.contains(where: { $0.isWhitespace }))
    }
  }
}
