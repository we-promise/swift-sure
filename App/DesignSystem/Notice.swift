import SwiftUI

/// A short line that something went wrong, or needs care, with an icon in
/// front. Red is for what failed. Amber is for a caution that is not an error.
struct Notice: View {
  enum Kind {
    case error, warning

    var color: Color { self == .error ? SureTheme.negative : SureTheme.warning }
    var symbol: String { self == .error ? "exclamationmark.circle.fill" : "exclamationmark.triangle.fill" }
  }

  let text: String
  var kind = Kind.error
  var retry: (() async -> Void)?

  init(_ text: String, kind: Kind = .error, retry: (() async -> Void)? = nil) {
    self.text = text
    self.kind = kind
    self.retry = retry
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Label(text, systemImage: kind.symbol)
        .font(SureTheme.small)
        .foregroundStyle(kind.color)
        .fixedSize(horizontal: false, vertical: true)
      if let retry {
        Button("Try again") {
          Task { await retry() }
        }
        .buttonStyle(.plain)
        .font(SureTheme.smallStrong)
        .foregroundStyle(SureTheme.text)
        .frame(minHeight: 44)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 4)
  }
}
