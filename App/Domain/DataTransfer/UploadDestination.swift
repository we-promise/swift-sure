import Foundation
import SureKit

/// Bind a review to the committed login. Two families may share a server,
/// and token rotation must keep the same connection.
struct UploadDestination: Equatable, Sendable {
  let serverURL: URL
  let connectionID: String

  var isPublicDemo: Bool { SureDemoServer.allowsRequest(to: serverURL) }
}
