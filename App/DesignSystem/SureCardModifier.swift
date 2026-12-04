import SwiftUI

/// The earlier look's card. New screens use `rowGroup()` and `cardSurface()`.
struct SureCardModifier: ViewModifier {
  func body(content: Content) -> some View {
    content
      .padding(20)
      .background(.background, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
          .stroke(.primary.opacity(0.06))
      }
  }
}

extension View {
  func sureCard() -> some View {
    modifier(SureCardModifier())
  }
}
