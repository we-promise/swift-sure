import SwiftUI

/// The Chat tab. It opens on a new chat, or on the last one if that was used
/// in the last ten minutes. Every other chat is one tap away in the list.
struct AssistantView: View {
  var connection: SureConnection
  @State private var store: AssistantStore
  @Environment(\.scenePhase) private var scenePhase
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
      AdaptivePage { columns in
        HStack(spacing: 0) {
          if columns.isSplit {
            history(embedded: true)
              .frame(width: columns.sidebarWidth)
            Divider()
          }
          AssistantConversationView(store: store, connection: connection, title: openTitle, reload: reload)
        }
        .frame(maxWidth: columns.isSplit ? columns.pageWidth : .infinity)
        .toolbar {
          if !columns.isSplit {
            ToolbarItem(placement: .navigation) {
              Button("Chats", systemImage: "list.bullet") { path = [.chats] }
            }
          }
          ToolbarItem(placement: .primaryAction) {
            Button("New chat", systemImage: "square.and.pencil", action: startNewChat)
              .disabled(isBusy || !store.hasOpenChat)
          }
        }
      }
      .navigationDestination(for: AssistantRoute.self) { _ in
        AdaptivePage { columns in
          history(embedded: false)
            .onChange(of: columns.isSplit, initial: true) { _, split in
              if split { path = [] }
            }
        }
      }
      .task { await store.refreshHistory() }
    }
    .onAppear(perform: openOnTheRightChat)
    .onChange(of: scenePhase) { _, phase in
      if phase == .active { openOnTheRightChat() }
    }
  }

  private func history(embedded: Bool) -> some View {
    AssistantChatListView(store: store, embedded: embedded) { sureChat in
      openedSureChat = sureChat
      path = []
    }
  }

  /// Runs each time Chat comes on screen. A chat left more than ten minutes
  /// ago gives way to a new one; it stays in the list.
  private func openOnTheRightChat() {
    guard store.startFreshIfStale() else { return }
    openedSureChat = nil
    path = []
  }

  private func startNewChat() {
    store.startNewConversation()
    openedSureChat = nil
  }

  /// A reply on its way belongs to the open chat, so no other can be started.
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
