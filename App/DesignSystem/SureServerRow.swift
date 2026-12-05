import SwiftUI

/// The way in to a Sure server, as one row instead of a full-screen prompt.
struct SureServerRow: View {
  @Environment(\.showSignIn) private var showSignIn
  var hasSyncAccess: Bool
  /// What signing in brings to the screen the row is on.
  var signedOutDetail: LocalizedStringKey = "Sign in to load every account in your household."

  var body: some View {
    Button {
      showSignIn()
    } label: {
      HStack(spacing: 12) {
        Image("SureLogo")
          .resizable()
          .scaledToFit()
          .frame(width: 40, height: 40)
          .clipShape(.rect(cornerRadius: SureTheme.tileRadius))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(hasSyncAccess ? "Connect your Sure account" : "Add your Sure server")
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
          Text(hasSyncAccess ? signedOutDetail : "Needs a subscription. Apple Wallet stays free.")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
        }
        Spacer(minLength: 8)
        DisclosureChevron()
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .frame(minHeight: 68)
      .contentShape(.rect)
    }
    .buttonStyle(RowButtonStyle())
    .rowGroup()
    .accessibilityHint(hasSyncAccess ? "Opens Sure sign-in" : "Shows subscription options")
  }
}
