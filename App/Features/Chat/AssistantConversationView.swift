import SwiftUI

/// One chat: its messages, questions to start from, and the box to write in.
struct AssistantConversationView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.showSignIn) private var showSignIn
  @Bindable var store: AssistantStore
  var connection: SureConnection
  var title: String
  /// Loads the chat again after a failed load. Nil for a chat with nothing to load.
  var reload: (() async -> Void)?
  @State private var reveal = AssistantReplyReveal()
  /// Where a new chat sends its first message. Sure answers when a server is connected.
  @State private var newChatDestination: AssistantDestination

  private static let starters: [LocalizedStringResource] = [
    "How much did I spend on food last month?",
    "What changed most in my spending this month?",
    "Which subscriptions am I paying for?"
  ]

  init(store: AssistantStore, connection: SureConnection, title: String, reload: (() async -> Void)?) {
    self.store = store
    self.connection = connection
    self.title = title
    self.reload = reload
    _newChatDestination = State(initialValue: connection.isConfigured ? .sureServer : .localModel)
  }

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 12) {
        if store.isLoadingConversation {
          LoadingLines(count: 4, label: "Loading conversation…")
            .cardSurface()
        } else if let message = store.conversationErrorMessage {
          Notice(message, retry: reload)
        } else if store.transcript.isEmpty {
          starterList
        }
        ForEach(store.transcript) { message in
          let text = reveal.visibleText(for: message)
          if !text.isEmpty {
            AssistantBubble(role: message.role, text: text, fullText: message.content)
          }
        }
        if store.isResponding {
          AssistantThinkingIndicator()
        }
        if let message = store.errorMessage {
          Notice(message)
        }
      }
      .frame(maxWidth: 760, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.vertical, 12)
    }
    .defaultScrollAnchor(.bottom)
    #if os(iOS)
    .scrollDismissesKeyboard(.immediately)
    #endif
    .accessibilityIdentifier("assistant-transcript")
    .screenBackground()
    .safeAreaInset(edge: .bottom) {
      composer
    }
    .navigationTitle(title)
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      if choosesDestination {
        ToolbarItem(placement: .primaryAction) {
          destinationMenu
        }
      }
    }
    .onChange(of: store.latestReplyID) { _, id in
      // Only a reply that has just arrived is typed out, not a chat being opened.
      guard !reduceMotion, let reply = store.messages.last, reply.id == id else { return }
      reveal.start(reply)
    }
    .onDisappear { reveal.stop() }
  }

  // MARK: Starting a chat

  /// Questions to start from, so a new chat is never a blank page.
  private var starterList: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Ask about your money")
        .font(SureTheme.section)
        .foregroundStyle(SureTheme.text)
        .padding(.horizontal, 4)
        .accessibilityAddTraits(.isHeader)
      VStack(spacing: 0) {
        ForEach(Array(Self.starters.enumerated()), id: \.offset) { index, starter in
          if index > 0 { RowRule(inset: .text) }
          Button {
            store.draft = String(localized: starter)
            send()
          } label: {
            Text(starter)
              .font(SureTheme.body)
              .foregroundStyle(SureTheme.text)
              .multilineTextAlignment(.leading)
              .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
              .padding(.horizontal, 16)
              .contentShape(.rect)
          }
          .buttonStyle(RowButtonStyle())
          .disabled(!canStart)
        }
      }
      .rowGroup()
      if !connection.isConfigured {
        Text("Answered on this device. Nothing you ask leaves it.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .padding(.horizontal, 4)
      }
    }
  }

  /// A chat stays with whoever answered first, so the choice is only offered
  /// before the first message, and only when there is a server to choose.
  private var choosesDestination: Bool {
    connection.isConfigured && store.activeDestination == nil && !store.isLoadingConversation
  }

  private var destinationMenu: some View {
    Menu {
      Picker("Answer with", selection: $newChatDestination) {
        Label("Sure", image: "IconServer").tag(AssistantDestination.sureServer)
        Label("On this device", image: "IconDevice").tag(AssistantDestination.localModel)
      }
      .pickerStyle(.inline)
    } label: {
      Label("Answer with", image: newChatDestination == .sureServer ? "IconServer" : "IconDevice")
    }
    .accessibilityValue(newChatDestination == .sureServer ? "Sure" : "On this device")
  }

  // MARK: Writing

  private var composer: some View {
    HStack(alignment: .bottom, spacing: 8) {
      TextField("Message", text: $store.draft, axis: .vertical)
        .font(SureTheme.body)
        .lineLimit(1...5)
        .textFieldStyle(.plain)
        .accessibilityIdentifier("assistant-composer")
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(SureTheme.surface, in: .rect(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(SureTheme.track) }
        .onSubmit { send() }
      Button {
        send()
      } label: {
        Label("Send", image: "IconSend")
      }
      .buttonStyle(IconButtonStyle(isProminent: true, fill: SureTheme.chat, ink: SureTheme.onChat))
      .disabled(!canStart || store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
    .frame(maxWidth: 760)
    .frame(maxWidth: .infinity)
    .padding(.horizontal, SureTheme.margin)
    .padding(.vertical, 8)
    .background(SureTheme.ground)
  }

  private var canStart: Bool {
    !store.isResponding && !store.isLoadingConversation
  }

  private func send() {
    let destination = store.activeDestination ?? newChatDestination
    if destination == .sureServer && !connection.isConfigured {
      showSignIn()
      return
    }
    Task { await store.send(to: destination) }
  }
}
