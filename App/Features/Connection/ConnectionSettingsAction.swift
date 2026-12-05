import SwiftUI

extension EnvironmentValues {
  @Entry var showSignIn: () -> Void = {}
  /// Opens sign-in on Sure's public demo, with its account filled in.
  @Entry var showDemoSignIn: () -> Void = {}
  @Entry var showConnectionSettings: () -> Void = {}
}
