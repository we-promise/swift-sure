import SwiftUI

/// What Sure has flagged: each insight with a way to dismiss it, and the
/// switch for notifications about urgent ones.
struct InsightCard: View {
  var page: Binding<String?>?
  var insights: [BackendInsight]
  var isLoading: Bool
  var errorMessage: String?
  var notificationManager: any InsightNotificationControlling
  var acknowledgingIDs: Set<String>
  var acknowledgmentError: String?
  var acknowledge: (BackendInsight) -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var visibleInsights: [BackendInsight] {
    insights.filter { !acknowledgingIDs.contains($0.id) }
  }

  private var displayedInsights: [BackendInsight] {
    let items = visibleInsights
    guard let page else { return items }
    guard let current = items.first(where: { $0.id == page.wrappedValue }) ?? items.first else { return [] }
    return [current]
  }

  @ViewBuilder
  private func controls(_ items: [BackendInsight]) -> some View {
    if let page, items.count > 1 {
      let index = items.firstIndex { $0.id == page.wrappedValue } ?? 0
      HStack(spacing: 0) {
        Text("\(index + 1) of \(items.count)")
          .font(SureTheme.small)
          .monospacedDigit()
          .foregroundStyle(SureTheme.muted)
        Button("Previous insight", systemImage: "chevron.left") {
          page.wrappedValue = items[index - 1].id
        }
        .disabled(index == 0)
        Button("Next insight", systemImage: "chevron.right") {
          page.wrappedValue = items[index + 1].id
        }
        .disabled(index == items.count - 1)
      }
      .buttonStyle(IconButtonStyle())
      .padding(.vertical, -8)
      .padding(.trailing, -12)
    }
  }

  @AppStorage("insightNotificationsEnabled") private var notificationsEnabled = false
  @State private var showingNotificationFailure = false

  var body: some View {
    VStack(alignment: .leading, spacing: SureTheme.gap) {
      HStack(alignment: .firstTextBaseline) {
        Text("Insights")
          .font(SureTheme.section)
          .foregroundStyle(SureTheme.text)
          .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 8)
        if isLoading || !acknowledgingIDs.isEmpty {
          ProgressView()
            .controlSize(.small)
            .accessibilityLabel(isLoading ? "Loading insights" : "Dismissing insight")
        } else {
          controls(visibleInsights)
        }
      }
      VStack(alignment: .leading, spacing: 16) {
        if let errorMessage {
          Notice(errorMessage, kind: .warning)
            .padding(.horizontal, -4)
        }
        if insights.isEmpty {
          if isLoading {
            LoadingLines(count: 3, label: "Loading insights…")
          } else if errorMessage == nil {
            Text("Nothing to flag right now.")
              .font(SureTheme.small)
              .foregroundStyle(SureTheme.muted)
          }
        } else {
          ForEach(Array(displayedInsights.enumerated()), id: \.element.id) { index, insight in
            if index > 0 { RowRule() }
            InsightRow(insight: insight, isAcknowledging: acknowledgingIDs.contains(insight.id)) {
              acknowledge(insight)
            }
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity,
              removal: .move(edge: .leading).combined(with: .opacity)))
          }
        }

        if let acknowledgmentError {
          Text(acknowledgmentError)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.negative)
            .accessibilityIdentifier("insight-dismissal-error")
        }

        RowRule()
          .frame(maxHeight: page == nil ? nil : .infinity, alignment: .bottom)
        Toggle(isOn: $notificationsEnabled) {
          ViewThatFits(in: .horizontal) {
            Text("Notify me about urgent insights").fixedSize()
            Text("Urgent notifications").fixedSize(horizontal: false, vertical: true)
          }
        }
        .accessibilityLabel("Notify me about urgent insights")
        .font(SureTheme.body)
        .foregroundStyle(SureTheme.text)
        .tint(SureTheme.accent)
        .onChange(of: notificationsEnabled) { _, enabled in
          Task {
            guard enabled else {
              await notificationManager.disableInsightNotifications()
              return
            }
            let granted = await notificationManager.enableInsightNotifications()
            if !granted {
              notificationsEnabled = false
              showingNotificationFailure = true
            }
          }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .cardSurface()
    .animation(reduceMotion ? nil : .snappy, value: visibleInsights.map(\.id))
    .alert("Notifications are off", isPresented: $showingNotificationFailure) {
      Button("OK", role: .cancel) { }
    } message: {
      Text("You can allow notifications for Sure in System Settings.")
    }
  }
}
