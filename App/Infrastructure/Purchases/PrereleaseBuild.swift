import StoreKit

/// Whether this copy came from Xcode or TestFlight rather than the App Store.
/// Settings shows the Developer page only then.
///
/// App Review installs also report the sandbox, so reviewers see the page.
enum PrereleaseBuild {
  static func detect() async -> Bool {
    #if DEBUG
    return true
    #else
    guard let result = try? await AppTransaction.shared,
          case .verified(let transaction) = result else { return false }
    return transaction.environment != .production
    #endif
  }
}
