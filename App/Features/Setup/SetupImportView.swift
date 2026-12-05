import SwiftUI

/// Setup's importing step: a ring that fills as each kind of record lands,
/// and one row per kind with its count.
struct SetupImportView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var items: [SetupImportItem]
  var sky: SureSky = .lagoon
  /// Nothing came in: why, shown under the headline, with another go.
  var problem: String? = nil
  var retry: () -> Void = {}
  /// Back to the server address and sign-in; nil where there is none.
  var signInAgain: (() -> Void)? = nil
  var proceed: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      Spacer(minLength: 24)
      ring
      Text(headline)
        .font(SureTheme.font(30, .medium, relativeTo: .largeTitle))
        .tracking(-0.6)
        .multilineTextAlignment(.center)
        .padding(.top, 28)
        .accessibilityAddTraits(.isHeader)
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
        if let signInAgain { SetupQuietButton(title: "Sign in again", action: signInAgain) }
      } else {
        Button(action: proceed) {
          Text(isDone ? "Open Sure" : "Continue in the background")
            .font(SureTheme.bodyStrong)
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(SetupProceedButtonStyle(isProminent: isDone))
      }
    }
    .foregroundStyle(SetupPalette.ink)
    .frame(maxWidth: 520)
    .padding(.horizontal, 24)
    .padding(.bottom, 20)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background { SetupCanvas(sky: isDone ? .mint : sky) }
  }

  private var isDone: Bool { items.isFinished && problem == nil }

  private var headline: String {
    if problem != nil { return String(localized: "Your money didn’t come in.") }
    return isDone ? String(localized: "You’re all set.") : String(localized: "Bringing in your money.")
  }

  private var ring: some View {
    ZStack {
      Circle().stroke(SetupPalette.ink.opacity(0.1), lineWidth: 10)
      Circle()
        .trim(from: 0, to: items.fractionSettled)
        .stroke(FirstRunPalette.bright, style: StrokeStyle(lineWidth: 10, lineCap: .round))
        .rotationEffect(.degrees(-90))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.5), value: items.fractionSettled)
      Image("SureLogo")
        .resizable()
        .scaledToFit()
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
    .frame(width: 148, height: 148)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Import progress")
    .accessibilityValue(Text(items.fractionSettled, format: .percent.precision(.fractionLength(0))))
  }

  private var rows: some View {
    VStack(spacing: 0) {
      ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
        if index > 0 {
          Rectangle().fill(SetupPalette.ink.opacity(0.08)).frame(height: 1).padding(.leading, 60)
        }
        SetupImportRow(item: item)
      }
    }
    .background(SetupPalette.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(SetupPalette.ink.opacity(0.1))
    }
  }
}

private struct SetupProceedButtonStyle: ButtonStyle {
  var isProminent: Bool

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(isProminent ? FirstRunPalette.chartInk : SetupPalette.ink.opacity(0.75))
      .background(
        isProminent ? FirstRunPalette.bright : .clear,
        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
      )
      .opacity(configuration.isPressed ? 0.8 : 1)
  }
}
