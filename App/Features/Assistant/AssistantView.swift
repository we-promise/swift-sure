import SwiftUI

/// The Chat tab: every chat, newest first, and the way in to a new one.
struct AssistantView: View {
  var connection: SureConnection
  @State private var store: AssistantStore
  @State private var path: [AssistantRoute] = []
  /// The Sure chat that was opened last, so a failed load can be tried again.
  @State private var openedSureChat: AssistantConversation?

  init(
    connection: SureConnection,
    remoteAssistant: any RemoteAssistantClient,
    localAssistant: any LocalAssistantResponding,
    localHistory: any LocalAssistantHistory,
    makeMessageID: @escaping () -> UUID,
    now: @escaping () -> Date
  ) {
    self.connection = connection
    _store = State(
      initialValue: AssistantStore(
        connection: connection,
        remoteAssistant: remoteAssistant,
        localAssistant: localAssistant,
        localHistory: localHistory,
        historyScope: {
          guard let server = connection.connectedServerURL,
                let identity = connection.connectedSnapshotIdentity else { return nil }
          return server.absoluteString + "\n" + identity
        },
        makeID: makeMessageID,
        now: now
      )
    )
  }

  var body: some View {
    NavigationStack(path: $path) {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          header
          chats
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.bottom, SureTheme.gap)
      }
      .screenBackground()
      .titleInPage("Chat")
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Button("New chat", systemImage: "plus", action: startNewChat)
            .disabled(isBusy)
        }
      }
      .navigationDestination(for: AssistantRoute.self) { _ in
        AssistantConversationView(store: store, connection: connection, title: openTitle, reload: reload)
      }
      .refreshable { await store.refreshHistory() }
      // Runs on every return from a chat, so new chats and titles show up.
      .onAppear {
        Task { await store.refreshHistory() }
      }
    }
  }

  private var header: some View {
    PageTitle("Chat")
  }

  private func startNewChat() {
    store.startNewConversation()
    openedSureChat = nil
    path.append(.conversation)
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
        openedSureChat = nil
        path.append(.conversation)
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
        openedSureChat = conversation
        path.append(.conversation)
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

  private var openTitle: String {
    if let id = store.selectedConversationID,
       let conversation = store.conversations.first(where: { $0.id == id }) {
      return conversation.title
    }
    if let id = store.selectedLocalConversationID,
       let detail = store.localConversations.first(where: { $0.conversation.id == id }) {
      return detail.conversation.title
    }
    return openedSureChat?.title ?? String(localized: "New chat")
  }

  private var reload: (() async -> Void)? {
    guard let openedSureChat else { return nil }
    return { await store.selectConversation(openedSureChat) }
  }
}
