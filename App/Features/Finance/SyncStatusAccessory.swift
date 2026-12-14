import SwiftUI

/// The one place the app says the shown data isn't Sure's latest: a capsule
/// above the tab bar on every tab that shows Sure data. Nothing shows while
/// the data is current, so screens carry no freshness text of their own.
/// Swiping the capsule down hides it until the problem changes.
struct SyncStatusAccessory: ViewModifier {
  var status: SyncStatus
  @Binding var hiddenKind: Int?
  var retry: () async -> Void
  var showDetails: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var showsRecovered = false

  func body(content: Content) -> some View {
    content
      .safeAreaInset(edge: .bottom, spacing: 0) {
        VStack {
          if showsRecovered && status.isCurrent {
            SyncStatusCapsule.Recovered()
              .transition(transition)
          } else if !status.isCurrent, hiddenKind != status.kind {
            SyncStatusCapsule(status: status, retry: retry, showDetails: showDetails, hide: hide)
              .transition(transition)
          }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.4), value: showsRecovered)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.4), value: visibleKind)
      }
      .onChange(of: status) { old, new in
        // Coming back is worth a moment's word; staying current is not.
        guard new.isCurrent else { showsRecovered = false; return }
        if case .downloadedBalance = old { return }
        showsRecovered = true
      }
      .task(id: showsRecovered) {
        guard showsRecovered else { return }
        try? await Task.sleep(for: .seconds(2))
        showsRecovered = false
      }
  }

  private var visibleKind: Int? {
    status.isCurrent || hiddenKind == status.kind ? nil : status.kind
  }

  private var transition: AnyTransition {
    reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity)
  }

  private func hide() { hiddenKind = status.kind }
}

extension View {
  func syncStatusAccessory(
    _ status: SyncStatus, hiddenKind: Binding<Int?>,
    retry: @escaping () async -> Void, showDetails: @escaping () -> Void
  ) -> some View {
    modifier(SyncStatusAccessory(status: status, hiddenKind: hiddenKind, retry: retry, showDetails: showDetails))
  }
}

private struct SyncStatusCapsule: View {
  var status: SyncStatus
  var retry: () async -> Void
  var showDetails: () -> Void
  var hide: () -> Void
  @State private var isRetrying = false

  var body: some View {
    HStack(spacing: 12) {
      Button(action: showDetails) {
        HStack(spacing: 8) {
          if case .downloadedBalance = status {
            Image(systemName: "clock")
              .foregroundStyle(SureTheme.muted)
              .accessibilityHidden(true)
          } else {
            Circle()
              .fill(SureTheme.warning)
              .frame(width: 8, height: 8)
          }
          Text(status.capsuleTitle)
            .font(SureTheme.smallStrong)
            .foregroundStyle(SureTheme.text)
          if let since = status.since {
            TimelineView(.periodic(from: since, by: 30)) { timeline in
              Text(SyncStatusCopy.age(since, now: timeline.date))
                .font(SureTheme.small)
                .foregroundStyle(SureTheme.muted)
                .monospacedDigit()
            }
          }
        }
        .contentShape(.capsule)
      }
      .buttonStyle(.plain)
      .accessibilityHint("Shows what this means")
      if status.canRetry {
        Button(isRetrying ? "Retrying…" : "Retry") {
          Task {
            isRetrying = true
            await retry()
            isRetrying = false
          }
        }
        .buttonStyle(.plain)
        .font(SureTheme.smallStrong)
        .foregroundStyle(SureTheme.text)
        .disabled(isRetrying)
      }
    }
    .lineLimit(1)
    .padding(.horizontal, 16)
    .frame(minHeight: 44)
    .capsuleSurface()
    .padding(.horizontal, SureTheme.margin)
    .padding(.bottom, 8)
    .gesture(DragGesture(minimumDistance: 12).onEnded { drag in
      if drag.translation.height > 20 { hide() }
    })
    .accessibilityElement(children: .contain)
    .accessibilityAction(named: "Hide", hide)
    .sensoryFeedback(.warning, trigger: status.kind)
  }

  /// A short word that Sure is reachable again, shown for two seconds.
  struct Recovered: View {
    var body: some View {
      Label("Up to date", systemImage: "checkmark")
        .font(SureTheme.smallStrong)
        .foregroundStyle(SureTheme.text)
        .labelStyle(RecoveredLabelStyle())
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
        .capsuleSurface()
        .padding(.bottom, 8)
        .accessibilityAddTraits(.updatesFrequently)
    }
  }

  private struct RecoveredLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
      HStack(spacing: 8) {
        configuration.icon.foregroundStyle(SureTheme.positive)
        configuration.title
      }
    }
  }
}

private extension View {
  /// Glass where the system draws its own bars in glass, a raised surface
  /// before. The glass is tinted near-solid: plain glass lets the page's
  /// text show through the capsule's words.
  @ViewBuilder func capsuleSurface() -> some View {
    if #available(iOS 26, *) {
      glassEffect(.regular.tint(SureTheme.raised.opacity(0.85)), in: .capsule)
    } else {
      background(SureTheme.raised, in: .capsule)
        .overlay(Capsule().strokeBorder(SureTheme.rule))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
    }
  }
}

/// What the capsule and its sheet say for each status.
enum SyncStatusCopy {
  static func age(_ date: Date, now: Date) -> String {
    guard now.timeIntervalSince(date) >= 60 else { return String(localized: "just now") }
    return date.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated))
  }
}

extension SyncStatus {
  var capsuleTitle: LocalizedStringKey {
    switch self {
    case .current: "Up to date"
    case .downloadedBalance: "Net worth downloaded"
    case .offline: "Offline"
    case .behind: "Not fully updated"
    case .paused: "Sync paused"
    case .signInNeeded: "Sign in again"
    }
  }

  /// Trying again helps only when the network or the server was the problem.
  var canRetry: Bool {
    switch self {
    case .offline, .behind: true
    case .current, .downloadedBalance, .paused, .signInNeeded: false
    }
  }
}
