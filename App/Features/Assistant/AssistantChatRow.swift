import SwiftUI

/// One chat in the list: what it was about and when it was last used.
struct AssistantChatRow: View {
  var conversation: AssistantConversation

  var body: some View {
    HStack(spacing: 8) {
      VStack(alignment: .leading, spacing: 4) {
        Text(conversation.title.isEmpty ? String(localized: "Untitled conversation") : conversation.title)
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.text)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
        Text(conversation.updatedAt, format: .relative(presentation: .named))
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
      }
      Spacer(minLength: 8)
      DisclosureChevron()
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}
