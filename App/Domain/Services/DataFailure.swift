import Foundation

/// Safe, actionable failure categories. Raw responses never become UI messages.
enum DataFailure: Error, Equatable, LocalizedError, Sendable {
  case cancelled, offline, authentication, authorization, subscription, unavailable
  case validation, malformed, rateLimited, server, persistence, cleanup, unknown
  /// A sign-in gateway (a forward-auth proxy) answered in Sure's place.
  case signInGateway
  /// The server sends the app on to another address.
  case movedAddress

  var errorDescription: String? {
    switch self {
    case .cancelled: "The request was cancelled."
    case .offline: "Couldn’t reach Sure. Showing downloaded data when available."
    case .authentication: "Sign in again to refresh Sure data."
    case .authorization: "Your credentials don’t have access to this data."
    case .subscription: "An active subscription is required to refresh Sure data."
    case .unavailable: "This feature is unavailable on your Sure server."
    case .validation: "Sure rejected this request."
    case .malformed: "Sure returned data in an unexpected format."
    case .rateLimited: "Sure is busy. Try again shortly."
    case .server: "Sure couldn’t complete the request."
    case .persistence: "Downloaded data couldn’t be saved."
    case .cleanup: "Some downloaded data couldn’t be removed. Try signing out again."
    case .unknown: "The data couldn’t be loaded."
    case .signInGateway: "A sign-in gateway in front of your server blocks the app. Showing downloaded data when available."
    case .movedAddress: "Your server has moved to another address. Showing downloaded data when available."
    }
  }

  var canRetry: Bool { [.offline, .rateLimited, .server, .persistence, .cleanup, .unknown].contains(self) }
  /// A gateway or a move is a change in front of Sure, not to the data, so
  /// what was downloaded still stands.
  var allowsCachedRead: Bool { [.offline, .subscription, .signInGateway, .movedAddress].contains(self) }
}
