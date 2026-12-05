import SwiftUI

/// One message in a chat. The person's own sits to the right in a filled
/// bubble; a reply takes the full width, so its tables have room.
struct AssistantBubble: View {
  var role: AssistantRole
  /// What is drawn, which is less than the whole reply while it is typed out.
  var text: String
  /// The whole message, for VoiceOver.
  var fullText: String

  var body: some View {
    if role == .user {
      HStack {
        Spacer(minLength: 48)
        Text(text)
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.onPrimary)
          .textSelection(.enabled)
          .padding(.horizontal, 16)
          .padding(.vertical, 12)
          .background(SureTheme.primary, in: .rect(cornerRadius: SureTheme.cardRadius))
      }
      .accessibilityElement(children: .combine)
      .accessibilityLabel("You: \(fullText)")
    } else {
      MarkdownText(source: text)
        .textSelection(.enabled)
        .padding(SureTheme.cardPadding)
        .background(SureTheme.surface, in: .rect(cornerRadius: SureTheme.cardRadius))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Sure Assistant: \(spoken)")
    }
  }

  /// The reply without its Markdown marks.
  private var spoken: String {
    String(MarkdownText.inline(fullText).characters)
  }
}
