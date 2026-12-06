import SwiftUI

/// Shrinks the tab bar out of the way while reading down a screen and brings
/// it back on scrolling up, where the system can do that.
struct TabBarMinimizeModifier: ViewModifier {
  func body(content: Content) -> some View {
    #if os(iOS)
    if #available(iOS 26.0, *) {
      content.tabBarMinimizeBehavior(.onScrollDown)
    } else {
      content
    }
    #else
    content
    #endif
  }
}
