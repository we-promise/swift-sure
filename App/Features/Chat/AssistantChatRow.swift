import SwiftUI

/// One chat in the list, as a card of its own: what it was about, how the
/// last reply began, where it lives and when it was last used.
struct AssistantChatRow: View {
  var conversation: AssistantConversation
  /// How the last reply began. Only chats saved on this device have one.
  var preview: String?
  var isLocal: Bool
  /// The chat that is open right now.
  var isOpen: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(conversation.title.isEmpty ? String(localized: "Untitled conversation") : conversation.title)
        .font(SureTheme.bodyStrong)
        .foregroundStyle(SureTheme.text)
        .lineLimit(2)
        .multilineTextAlignment(.leading)
        // Room for the list's menu button in the corner.
        .padding(.trailing, 32)
      if let preview, !preview.isEmpty {
        Text(preview)
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
      }
      HStack(spacing: 8) {
        source
        if isOpen {
          Text("Open")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.onChat)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(SureTheme.chat, in: .capsule)
        }
        Spacer(minLength: 8)
        Text(conversation.updatedAt, format: .relative(presentation: .named))
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(SureTheme.surface, in: .rect(cornerRadius: SureTheme.cardRadius))
    .overlay {
      if isOpen {
        RoundedRectangle(cornerRadius: SureTheme.cardRadius).strokeBorder(SureTheme.chat, lineWidth: 1.5)
      }
    }
    .contentShape(.rect(cornerRadius: SureTheme.cardRadius))
    .accessibilityElement(children: .combine)
  }

  /// Where the chat lives, as a small tag in Chat's green.
  private var source: some View {
    HStack(spacing: 6) {
      SureSymbol(isLocal ? "lock.shield" : "server.rack", size: 13)
      Text(isLocal ? "On this device" : "Sure")
        .font(SureTheme.small)
    }
    .foregroundStyle(SureTheme.chat)
    .padding(.horizontal, 10)
    .frame(height: 26)
    .background(SureTheme.chatReply, in: .capsule)
  }
}

/// A card gives a little when pressed, in place of a list row's grey flash.
struct CardPressStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.5)
      .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
  }
}
