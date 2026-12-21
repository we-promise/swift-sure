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
      title: "Server address",
      detail: "Enter the address you use to open Sure in your browser.",
      leading: leading, centersForm: true,
      content: {
        VStack(spacing: 12) {
          TextField("Server address", text: Self.addressField(connection, onChange: store.serverAddressChanged),
            prompt: Text(verbatim: "sure.example.com").foregroundStyle(SetupPalette.placeholder))
            .textContentType(.URL)
            .focused($isFocused)
            .submitLabel(.continue)
            .onSubmit(submit)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .setupField(isFocused: isFocused)
            .accessibilityHint("The address of your Sure server")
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
        SetupPrimaryButton(title: "Connect", isBusy: store.isBusy, action: submit)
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
    .onAppear { if connection.serverURL.isEmpty { isFocused = true } }
  }

  /// The probe validates the address. A bare hostname always uses HTTPS.
  private var hasAddress: Bool {
    !connection.serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  private func submit() {
    guard hasAddress else { return }
    isFocused = false
    let address = Self.address(connection.serverURL)
    connection.serverURL = address
    Task { await store.submitServer(address) }
  }

  static func addressField(_ connection: SureConnection, onChange: @escaping () -> Void) -> Binding<String> {
    func displayedAddress() -> String {
      let address = connection.serverURL
      let prefix = "https://"
      return address.hasPrefix(prefix) ? String(address.dropFirst(prefix.count)) : address
    }

    return Binding(get: displayedAddress, set: { draft in
      // Ending editing can send the displayed text again after Connect adds HTTPS.
      guard !draft.utf8.elementsEqual(displayedAddress().utf8),
            !address(draft).utf8.elementsEqual(connection.serverURL.utf8) else { return }
      connection.serverURL = draft
      onChange()
    })
  }

  static func address(_ draft: String) -> String {
    let host = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !host.isEmpty, !host.contains("://"), !host.hasPrefix("/") else { return host }
    return "https://" + host
  }
}
