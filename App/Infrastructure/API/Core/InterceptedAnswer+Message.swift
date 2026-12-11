import Foundation
import SureKit

extension InterceptedAnswer {
  /// What the person can do about it. Sign-in, data loading and the server
  /// check all say the same thing.
  var message: String {
    switch self {
    case .signInGateway:
      String(localized: "Your server is behind a sign-in gateway that blocks the app. Leave Sure’s API paths outside the gateway, as the setup guide shows.")
    case .movedAddress:
      String(localized: "This server sends the app on to another address. Enter the address Sure uses, such as the one with or without www.")
    }
  }

  /// Where self-hosters learn which paths to leave outside a gateway.
  static let setupGuideURL = URL(string: "https://github.com/we-promise/swift-sure/blob/main/Docs/ReverseProxies.md")!
}
