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
  /// True in Debug and TestFlight builds, which show Settings' Developer page.
  @Entry var showsDeveloperSettings = false
  /// The last server check and sign-in of this launch, for the Developer
  /// page's shareable details. Nil where nothing records them.
  @Entry var connectionTroubleshooting: ConnectionTroubleshooting? = nil
}
