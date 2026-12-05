import SwiftUI

extension EnvironmentValues {
  @Entry var showSignIn: () -> Void = {}
  @Entry var showConnectionSettings: () -> Void = {}
  /// Erases the app's data and shows first run again. Nil where that cannot
  /// be done, which hides the option.
  @Entry var startOver: (@MainActor () async -> Void)? = nil
}
