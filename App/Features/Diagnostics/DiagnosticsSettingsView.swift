import SwiftUI

struct DiagnosticsSettingsView: View {
  var diagnostics: any DiagnosticsControlling
  @Environment(\.startOver) private var startOver
  @State private var confirmsStartingOver = false
  @AppStorage(WalletOnlyAccess.storageKey) private var walletOnlyIsOpen = false

  var body: some View {
    Form {
      Section {
        Toggle("Share diagnostics", isOn: Binding(
          get: { diagnostics.isEnabled },
          set: { diagnostics.setEnabled($0) }
        ))
        .disabled(!diagnostics.isAvailable)
        .accessibilityHint("Allow Sure to send crash reports and app diagnostics to Sentry.")
      } footer: {
        Text("Help fix crashes by sharing crash reports and a fixed set of app diagnostics with Sentry, along with app and device information. Sure server addresses, credentials, financial data, and conversations are excluded. No screenshots, view recordings, or network addresses are collected. You can turn this off at any time.")
      }
      if !diagnostics.isAvailable {
        Text("Diagnostics is not configured for this build.")
          .foregroundStyle(.secondary)
      }
      Section {
        Toggle("Wallet without a Sure server", isOn: $walletOnlyIsOpen)
      } header: {
        Text("Early access")
      } footer: {
        Text("Off, Apple Wallet reads “Coming soon” until a Sure server is connected. Wallet access already given is not affected.")
      }
      if let startOver {
        Section {
          Button("Reset onboarding", role: .destructive) { confirmsStartingOver = true }
        } footer: {
          Text("Signs you out, deletes everything Sure saved on this device, stops Wallet sync to Sure and shows the welcome screens again. Your Sure server, Apple Wallet and your subscription are not changed.")
        }
        .alert("Start over?", isPresented: $confirmsStartingOver) {
          Button("Erase and start over", role: .destructive) {
            Task { await startOver() }
          }
          Button("Cancel", role: .cancel) {}
        } message: {
          Text("This deletes Sure’s data on this device. It can’t be undone.")
        }
      }
    }
    .navigationTitle("Diagnostics")
  }
}
