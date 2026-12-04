import SwiftUI

/// The bar of a screen that names itself in the page: no title, and always
/// there, so the page title sits at the same height on every tab whether or
/// not the screen has toolbar actions.
struct TitleInPageModifier: ViewModifier {
  func body(content: Content) -> some View {
    content
      .navigationTitle("")
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar(.visible, for: .navigationBar)
      #endif
  }
}

extension View {
  /// For a screen whose title is in the page. See `TitleInPageModifier`.
  func titleInPage() -> some View {
    modifier(TitleInPageModifier())
  }
}
