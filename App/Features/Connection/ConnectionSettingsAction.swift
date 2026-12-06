import SwiftUI

extension EnvironmentValues {
  @Entry var showSignIn: () -> Void = {}
  @Entry var showConnectionSettings: () -> Void = {}
  /// Erases the app's data and shows first run again. Nil where that cannot
  /// be done, which hides the option.
  @Entry var startOver: (@MainActor () async -> Void)? = nil
  /// The account on the connected Sure server. Nil without one, which hides
  /// the Account section in Settings.
  @Entry var accountManagement: AccountManagementStore? = nil
}
