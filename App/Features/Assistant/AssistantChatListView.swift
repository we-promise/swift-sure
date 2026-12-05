import SwiftUI

/// Every chat, newest first. Picking one makes it the open chat and goes back.
struct AssistantChatListView: View {
  var store: AssistantStore
  /// Called once a chat is picked, with the Sure chat when it is one of Sure's.
  var open: (AssistantConversation?) -> Void

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        chats
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.vertical, 12)
    }
    .screenBackground()
    .navigationTitle("Chats")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .refreshable { await store.refreshHistory() }
    .task { await store.refreshHistory() }
  }

  @ViewBuilder
  private var chats: some View {
    let local = store.localConversations.map(\.conversation)
    if !local.isEmpty {
      section(bothSources ? "On this device" : nil, chats: local) { conversation in
        guard let detail = store.localConversations.first(where: { $0.conversation.id == conversation.id }) else {
          return
        }
        store.selectLocalConversation(detail)
        open(nil)
      }
    }
    if store.localHistoryLoadFailed {
      Notice(String(localized: "Couldn’t load chats saved on this device."), retry: {
        await store.refreshLocalConversations()
      })
    }
    if !store.conversations.isEmpty {
      section(bothSources ? "On your Sure server" : nil, chats: store.conversations) { conversation in
        // Clears the last chat first, so it never shows under this one's title.
        store.startNewConversation()
        open(conversation)
        Task { await store.selectConversation(conversation) }
      }
    }
    if let message = store.historyErrorMessage {
      Notice(message, retry: { await store.refreshConversations() })
    }
    if local.isEmpty, store.conversations.isEmpty {
      if store.isLoadingConversations || store.isLoadingLocalConversations {
        LoadingLines(count: 4, label: "Loading chats…", style: .rows)
          .cardSurface()
      } else if !store.localHistoryLoadFailed, store.historyErrorMessage == nil {
        Text("No chats yet. Start one to ask about your spending, accounts or budget.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .frame(maxWidth: .infinity, alignment: .leading)
          .cardSurface()
      }
    }
  }

  private func section(
    _ title: LocalizedStringKey?,
    chats: [AssistantConversation],
    open: @escaping (AssistantConversation) -> Void
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      if let title {
        Text(title)
          .font(SureTheme.section)
          .foregroundStyle(SureTheme.text)
          .padding(.horizontal, 4)
          .padding(.top, 8)
          .accessibilityAddTraits(.isHeader)
      }
      VStack(spacing: 0) {
        ForEach(Array(chats.enumerated()), id: \.element.id) { index, conversation in
          if index > 0 { RowRule(inset: .text) }
          Button {
            open(conversation)
          } label: {
            AssistantChatRow(conversation: conversation)
          }
          .buttonStyle(RowButtonStyle())
          .disabled(isBusy)
          .accessibilityIdentifier("assistant-history-\(conversation.id)")
        }
      }
      .rowGroup()
    }
  }

  /// Chats are only labelled by where they live when there are both kinds.
  private var bothSources: Bool {
    !store.localConversations.isEmpty && !store.conversations.isEmpty
  }

  /// A reply on its way belongs to the open chat, so no other can be opened.
  private var isBusy: Bool {
    store.isResponding || store.isLoadingConversation
  }
}
