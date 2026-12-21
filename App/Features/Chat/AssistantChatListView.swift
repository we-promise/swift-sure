import SwiftUI

/// Every chat, newest first, as cards under the day they were last used.
/// Chats on this device and on Sure share one timeline. Picking one makes it
/// the open chat and goes back.
struct AssistantChatListView: View {
  var store: AssistantStore
  var embedded = false
  /// Called once a chat is picked, with the Sure chat when it is one of Sure's.
  var open: (AssistantConversation?) -> Void
  @State private var renaming: Entry?
  @State private var deleting: Entry?

  var body: some View {
    if embedded {
      history
    } else {
      history
        .navigationTitle("Chats")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await store.refreshHistory() }
    }
  }

  private var history: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 10) {
        if embedded { SectionHeading("Chats") }
        chats
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.vertical, 12)
    }
    .screenBackground()
    .refreshable { await store.refreshHistory() }
    .sheet(item: $renaming) { entry in
      AssistantRenameSheet(current: entry.conversation.title) { title in
        Task { await store.rename(entry.id, isLocal: entry.isLocal, to: title) }
      }
    }
    .sheet(item: $deleting) { entry in
      ConfirmSheet(
        title: "Delete this chat?",
        message: entry.isLocal
          ? "It is removed from this device and can’t be brought back."
          : "It is removed from your Sure server and can’t be brought back.",
        action: "Delete chat"
      ) {
        Task { await store.delete(entry.id, isLocal: entry.isLocal) }
      }
    }
  }

  /// Rename and Delete, for a card's menu button and for a long press on it.
  @ViewBuilder
  private func actions(for entry: Entry) -> some View {
    Button("Rename", systemImage: "pencil") { renaming = entry }
    Button("Delete", systemImage: "trash", role: .destructive) { deleting = entry }
  }

  @ViewBuilder
  private var chats: some View {
    let entries = entries
    if let message = store.historyActionError {
      Notice(message)
    }
    ForEach(AssistantChatPeriod.allCases, id: \.self) { period in
      let inPeriod = entries.filter { period == AssistantChatPeriod(of: $0.conversation.updatedAt, now: .now, calendar: .current) }
      if !inPeriod.isEmpty {
        Text(period.title)
          .font(SureTheme.small)
          .fontWeight(.semibold)
          .foregroundStyle(SureTheme.muted)
          .padding(.horizontal, 4)
          .padding(.top, period == .today ? 0 : 10)
          .accessibilityAddTraits(.isHeader)
        ForEach(inPeriod) { entry in
          Button {
            pick(entry)
          } label: {
            AssistantChatRow(
              conversation: entry.conversation,
              preview: entry.preview,
              isLocal: entry.isLocal,
              isOpen: entry.isLocal
                ? store.selectedLocalConversationID == entry.id
                : store.selectedConversationID == entry.id
            )
          }
          .buttonStyle(CardPressStyle())
          .disabled(isBusy)
          .accessibilityIdentifier("assistant-history-\(entry.id)")
          .contextMenu { actions(for: entry) }
          .overlay(alignment: .topTrailing) {
            Menu {
              actions(for: entry)
            } label: {
              Image(systemName: "ellipsis")
                .font(SureTheme.glyph)
                .foregroundStyle(SureTheme.muted)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
            }
            .disabled(isBusy)
            .accessibilityLabel("More for \(entry.conversation.title)")
            .accessibilityIdentifier("assistant-history-menu-\(entry.id)")
          }
        }
      }
    }
    if store.localHistoryLoadFailed {
      Notice(String(localized: "Couldn’t load chats saved on this device."), retry: {
        await store.refreshLocalConversations()
      })
    }
    if let message = store.historyErrorMessage {
      Notice(message, retry: { await store.refreshConversations() })
    }
    if entries.isEmpty {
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

  /// Both kinds of chat in one list, newest first.
  private var entries: [Entry] {
    let local = store.localConversations.map { detail in
      Entry(
        conversation: detail.conversation,
        isLocal: true,
        preview: detail.messages.last(where: { $0.role == .assistant })
          .map { String(MarkdownText.inline($0.content).characters.prefix(140)) }
      )
    }
    let sure = store.conversations.map { Entry(conversation: $0, isLocal: false, preview: nil) }
    return (local + sure).sorted { $0.conversation.updatedAt > $1.conversation.updatedAt }
  }

  private func pick(_ entry: Entry) {
    if entry.isLocal {
      guard let detail = store.localConversations.first(where: { $0.conversation.id == entry.id }) else { return }
      store.selectLocalConversation(detail)
      open(nil)
    } else {
      // Clears the last chat first, so it never shows under this one's title.
      store.startNewConversation()
      open(entry.conversation)
      Task { await store.selectConversation(entry.conversation) }
    }
  }

  /// A reply on its way belongs to the open chat, so no other can be opened.
  private var isBusy: Bool {
    store.isResponding || store.isLoadingConversation
  }

  private struct Entry: Identifiable {
    var conversation: AssistantConversation
    var isLocal: Bool
    var preview: String?
    var id: UUID { conversation.id }
  }
}

/// The day a chat was last used, as the list groups it.
enum AssistantChatPeriod: CaseIterable {
  case today, yesterday, thisWeek, earlier

  init(of date: Date, now: Date, calendar: Calendar) {
    let days = calendar.dateComponents(
      [.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)
    ).day ?? 0
    switch days {
    case ...0: self = .today
    case 1: self = .yesterday
    case 2...6: self = .thisWeek
    default: self = .earlier
    }
  }

  var title: LocalizedStringKey {
    switch self {
    case .today: "Today"
    case .yesterday: "Yesterday"
    case .thisWeek: "Last 7 days"
    case .earlier: "Earlier"
    }
  }
}
