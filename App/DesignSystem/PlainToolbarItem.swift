import SwiftUI

/// A toolbar item that is words, not a control, so it gets no glass behind it.
struct PlainToolbarItem<Content: View>: ToolbarContent {
  var placement: ToolbarItemPlacement
  @ViewBuilder var content: Content

  var body: some ToolbarContent {
    if #available(iOS 26.0, macOS 26.0, *) {
      ToolbarItem(placement: placement) { content }
        .sharedBackgroundVisibility(.hidden)
    } else {
      ToolbarItem(placement: placement) { content }
    }
  }
}
