import SwiftUI

/// Shown while a reply is on its way, in the place the reply will appear.
struct AssistantThinkingIndicator: View {
  var body: some View {
    HStack(spacing: 10) {
      ProgressView()
        .controlSize(.small)
        .accessibilityHidden(true)
      Text("Thinking")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .background(SureTheme.surface, in: .rect(cornerRadius: SureTheme.cardRadius))
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("The assistant is thinking")
    .accessibilityIdentifier("assistant-thinking-indicator")
  }
}
