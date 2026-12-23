import SwiftUI

/// Show the exact address under review, including any port or server path.
struct UploadDestinationLabel: View {
  let destination: UploadDestination

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      VStack(alignment: .leading, spacing: 4) {
        Text(destination.isPublicDemo ? "Send to the public demo" : "Send to")
          .font(SureTheme.smallStrong).foregroundStyle(SureTheme.muted)
        Text(verbatim: destination.serverURL.absoluteString)
          .font(SureTheme.bodyStrong)
          .fixedSize(horizontal: false, vertical: true)
      }
      .accessibilityElement(children: .combine)
      if destination.isPublicDemo {
        Text("Other people using the public demo may see your data. Use sample data only.")
          .font(SureTheme.bodyStrong)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .foregroundStyle(SureTheme.text)
  }
}
