import SwiftUI

/// Shown while a reply is on its way, in the place the reply will appear: a
/// ghost of the reply, with a light passing over it.
struct AssistantThinkingIndicator: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      line.frame(maxWidth: .infinity)
      line.frame(maxWidth: 220)
    }
    .shimmer()
    .padding(SureTheme.cardPadding)
    .frame(maxWidth: 320, alignment: .leading)
    .background(SureTheme.surface, in: .rect(cornerRadius: SureTheme.cardRadius))
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("The assistant is thinking")
    .accessibilityIdentifier("assistant-thinking-indicator")
  }

  private var line: some View {
    RoundedRectangle(cornerRadius: 6).fill(SureTheme.raised).frame(height: 14)
  }
}
