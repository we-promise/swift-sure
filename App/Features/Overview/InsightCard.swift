import SwiftUI

/// What Sure has flagged: each insight with a way to dismiss it, and the
/// switch for notifications about urgent ones.
struct InsightCard: View {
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

  @AppStorage("insightNotificationsEnabled") private var notificationsEnabled = false
  @State private var showingNotificationFailure = false

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SectionHeading(title: "Insights") {
        if isLoading || !acknowledgingIDs.isEmpty {
          ProgressView()
            .controlSize(.small)
            .accessibilityLabel(isLoading ? "Loading insights" : "Dismissing insight")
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
          ForEach(Array(visibleInsights.enumerated()), id: \.element.id) { index, insight in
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

        #if os(iOS)
        RowRule()
        Toggle("Notify me about urgent insights", isOn: $notificationsEnabled)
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
        #endif
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .cardSurface()
    }
    .animation(reduceMotion ? nil : .snappy, value: visibleInsights.map(\.id))
    #if os(iOS)
    .alert("Notifications are off", isPresented: $showingNotificationFailure) {
      Button("OK", role: .cancel) { }
    } message: {
      Text("You can allow notifications for Sure in System Settings.")
    }
    #endif
  }
}
