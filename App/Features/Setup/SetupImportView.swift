import SwiftUI

/// Setup's importing step. It always plays from zero: each kind of record
/// waits its turn, counts up to what came in, and lands with a tap, then the
/// screen turns to "You’re all set." However fast the import was, the person
/// sees it happen.
struct SetupImportView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var items: [SetupImportItem]
  var demo = false
  var sky: SureSky = .lagoon
  /// Nothing came in: why, shown under the headline, with another go.
  var problem: String? = nil
  var retry: () -> Void = {}
  var retryWallet: (() -> Void)? = nil
  var isRetryingWallet = false
  /// Back to the server address and sign-in; nil where there is none.
  var signInAgain: (() -> Void)? = nil
  /// Out of setup when nothing came in and there is no sign-in to redo.
  var goBack: (() -> Void)? = nil
  var proceed: () -> Void

  /// Rows that have finished their turn.
  @State private var landed: Set<SetupImportItem.Kind> = []
  /// The row counting now, the number it shows, and how far through it is.
  @State private var counting: SetupImportItem.Kind?
  @State private var shown = 0
  @State private var turnProgress = 0.0
  @State private var ticks = 0
  @State private var celebrates = false
  @State private var showsOpenButton = false
  /// The latest `items`, where the running performance can read them.
  @State private var live: [SetupImportItem] = []

  var body: some View {
    GeometryReader { proxy in
      ScrollView {
        content
          .frame(maxWidth: .infinity, minHeight: proxy.size.height)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .background {
      SetupCanvas(sky: isDone ? .mint : sky)
    }
    .sensoryFeedback(.impact(weight: .light, intensity: 0.5), trigger: ticks)
    .sensoryFeedback(.impact(weight: .medium), trigger: landed.count) { _, count in count > 0 }
    .sensoryFeedback(.success, trigger: celebrates) { _, celebrates in celebrates && !hasFailures && !hasPending }
    .onChange(of: items, initial: true) { _, items in live = items }
    // A failed run that is tried again plays again from zero.
    .task(id: problem == nil) { await play() }
  }

  private var content: some View {
    VStack(spacing: 0) {
      Spacer(minLength: 24)
      if problem != nil || (celebrates && hasFailures) {
        Image(systemName: "exclamationmark.circle").font(.largeTitle)
          .foregroundStyle(SetupPalette.problem).frame(height: 148)
      } else {
        ring
      }
      Text(headline)
        .font(SureTheme.font(30, .medium, relativeTo: .largeTitle))
        .tracking(-0.6)
        .multilineTextAlignment(.center)
        .padding(.top, 28)
        .accessibilityAddTraits(.isHeader)
        .id(headline)
        .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 0.94)))
      if let problem {
        Text(problem)
          .font(SureTheme.body)
          .foregroundStyle(SetupPalette.ink.opacity(0.75))
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 10)
      }
      Spacer(minLength: 24)
      rows
      Spacer(minLength: 24)
      if problem != nil {
        SetupPrimaryButton(title: "Try again", action: retry)
        if let signInAgain {
          SetupQuietButton(title: "Sign in again", action: signInAgain)
        } else if let goBack {
          SetupQuietButton(title: "Go back", action: goBack)
        }
      } else if celebrates {
        if let retryWallet {
          SetupPrimaryButton(title: "Retry Wallet sync", isBusy: isRetryingWallet, action: retryWallet)
            .disabled(isRetryingWallet)
          SetupQuietButton(title: "Open Sure", action: proceed)
        } else if showsOpenButton || reduceMotion || hasFailures {
          SetupPrimaryButton(title: "Open Sure", action: proceed)
        } else {
          Color.clear.frame(height: 56)
        }
      } else {
        Button(action: proceed) {
          Text(demo ? "Open demo while loading" : "Open Sure while loading")
            .font(SureTheme.bodyStrong)
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(SetupPalette.ink.opacity(0.75))
      }
    }
    .foregroundStyle(SetupPalette.ink)
    .frame(maxWidth: 520)
    .padding(.horizontal, 24)
    .padding(.bottom, 20)
  }

  private var hasFailures: Bool { items.contains { $0.state == .failed } }
  private var hasPending: Bool { items.contains { $0.state == .pending } }
  private var isDone: Bool { celebrates && problem == nil && !hasFailures && !hasPending && !isRetryingWallet }

  private var headline: String {
    if problem != nil { return String(localized: "Couldn’t load your accounts") }
    if isRetryingWallet { return String(localized: "Syncing Apple Wallet") }
    if celebrates && hasFailures { return String(localized: "Some data couldn’t load") }
    if celebrates && hasPending { return String(localized: "Wallet sync is pending") }
    if demo { return String(localized: "Loading sample data") }
    return isDone ? String(localized: "You’re all set.") : String(localized: "Loading your accounts")
  }

  // MARK: The performance

  private func play() async {
    landed = []
    counting = nil
    shown = 0
    turnProgress = 0
    celebrates = false
    showsOpenButton = false
    guard problem == nil else { return }
    guard await pause(0.5) else { return }
    for kind in items.map(\.kind) {
      counting = kind
      shown = 0
      turnProgress = 0
      // A pending receipt can resume later. End this pass without marking it done.
      while let row = item(kind), !row.isSettled, row.state != .pending {
        guard await pause(0.12) else { return }
      }
      if case .done(let count?) = item(kind)?.state, count > 0 {
        guard await countUp(to: count) else { return }
      }
      withAnimation(landing) {
        _ = landed.insert(kind)
        counting = nil
        turnProgress = 0
      }
      guard await pause(0.28) else { return }
    }
    if demo && !hasFailures {
      if !Task.isCancelled { proceed() }
      return
    }
    withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.18)) { celebrates = true }
    // Move the pause after the ring completes, without adding time to setup.
    if !reduceMotion && !hasFailures && !hasPending {
      guard await pause(0.32) else { return }
    }
    showsOpenButton = true
  }

  /// Counts the row's number up from zero, fast then slowing, ticking as it
  /// goes. Small counts step through every number.
  private func countUp(to count: Int) async -> Bool {
    guard !reduceMotion else {
      shown = count
      return true
    }
    let steps = min(count, 30)
    let duration = count <= 10 ? Double(count) * 0.09 : 1.2
    for step in 1...steps {
      guard await pause(duration / Double(steps)) else { return false }
      let fraction = Double(step) / Double(steps)
      let eased = 1 - pow(1 - fraction, 3)
      withAnimation(.snappy(duration: 0.14)) {
        shown = step == steps ? count : max(shown, Int((Double(count) * eased).rounded()))
        turnProgress = eased
      }
      if count <= 10 || step.isMultiple(of: 3) { ticks += 1 }
    }
    return true
  }

  /// False when the screen went away while waiting.
  private func pause(_ seconds: Double) async -> Bool {
    (try? await Task.sleep(for: .seconds(seconds))) != nil
  }

  private func item(_ kind: SetupImportItem.Kind) -> SetupImportItem? { live.first { $0.kind == kind } }

  private var landing: Animation {
    reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.4, bounce: 0.35)
  }

  /// What a row shows at this point of the performance.
  private func stage(of item: SetupImportItem) -> SetupImportRow.Stage {
    if problem != nil { return .landed(item.state) }
    if landed.contains(item.kind) { return .landed(item.state) }
    guard counting == item.kind else { return .waiting }
    return turnProgress > 0 ? .counting(shown) : .working
  }

  private var fraction: Double {
    // Nothing came in: an empty ring, not a full one.
    guard problem == nil else { return 0 }
    guard !items.isEmpty else { return 1 }
    let confirmed = items.count { landed.contains($0.kind) && $0.isSettled }
    return min(1, (Double(confirmed) + turnProgress) / Double(items.count))
  }

  // MARK: Pieces

  private var ring: some View {
    ZStack {
      Circle().stroke(SetupPalette.ink.opacity(0.1), lineWidth: 10)
      Circle()
        .trim(from: 0, to: fraction)
        .stroke(FirstRunPalette.bright, style: StrokeStyle(lineWidth: 10, lineCap: .round))
        .rotationEffect(.degrees(-90))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: fraction)
      Image("SureLogo")
        .resizable()
        .scaledToFit()
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .scaleEffect(isDone && !reduceMotion ? 1.12 : 1)
    }
    .frame(width: 148, height: 148)
    .scaleEffect(isDone || reduceMotion ? 1 : 0.94)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Import progress")
    .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
  }

  private var rows: some View {
    VStack(spacing: 0) {
      ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
        if index > 0 {
          Rectangle().fill(SetupPalette.ink.opacity(0.08)).frame(height: 1).padding(.leading, 60)
        }
        SetupImportRow(kind: item.kind, stage: stage(of: item), note: item.note)
      }
    }
    .background(SetupPalette.group, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(SetupPalette.ink.opacity(0.1))
    }
  }
}
