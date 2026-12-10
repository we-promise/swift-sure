import SwiftUI

/// Where the person's Sure server lives. One field; the button checks that a
/// server answers there before moving on.
struct SetupServerStep: View {
  var store: SetupStore
  @Bindable var connection: SureConnection
  var leading: SetupLeading
  @FocusState private var isFocused: Bool

  var body: some View {
    SetupStepScaffold(
      title: "Where’s your Sure server?",
      detail: "The address you open Sure at in a browser.",
      leading: leading,
      content: {
        VStack(spacing: 12) {
          TextField("Server address", text: $connection.serverURL,
            prompt: Text(verbatim: "https://sure.example.com").foregroundStyle(SetupPalette.ink.opacity(0.4)))
            .textContentType(.URL)
            .focused($isFocused)
            .submitLabel(.continue)
            .onSubmit(submit)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .setupField(isFocused: isFocused)
            .accessibilityHint("The HTTPS address of your Sure server")
          if let problem = store.serverProblem { SetupProblem(message: problem) }
          if let guide = store.serverGuide {
            Link("Open the setup guide", destination: guide)
              .font(SureTheme.small)
              .foregroundStyle(SetupPalette.ink)
              .underline()
              .frame(maxWidth: .infinity, alignment: .leading)
              .accessibilityHint("Shows which paths to leave outside the sign-in gateway")
          }
        }
      },
      actions: {
        SetupPrimaryButton(title: "Continue", isBusy: store.isBusy, action: submit)
          .disabled(!hasAddress || store.isBusy)
        if let details = store.serverDetails {
          ShareLink(item: details) {
            Text("Share details")
              .font(SureTheme.body)
              .foregroundStyle(SetupPalette.ink.opacity(0.7))
              .frame(maxWidth: .infinity, minHeight: 48)
              .contentShape(.rect)
          }
          .buttonStyle(.plain)
          .accessibilityHint("Shares what the check found, without the address, for a bug report")
        }
      }
    )
    .onChange(of: connection.serverURL) { store.serverAddressChanged() }
    .onAppear { if connection.serverURL.isEmpty { isFocused = true } }
  }

  /// Any address goes to the check, which says what is wrong with one that
  /// is not a full HTTPS address rather than leaving Continue greyed out.
  private var hasAddress: Bool {
    !connection.serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  private func submit() {
    guard hasAddress else { return }
    Task { await store.submitServer(connection.serverURL) }
  }
}
