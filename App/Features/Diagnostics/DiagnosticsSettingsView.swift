import SwiftUI

struct DiagnosticsSettingsView: View {
  var diagnostics: any DiagnosticsControlling
  /// Nil where Wallet is not part of the build.
  var wallet: AppleCardConnectionStore? = nil
  @Environment(\.openURL) private var openURL
  @Environment(\.startOver) private var startOver
  @State private var confirmsStartingOver = false
  @State private var previewsSetup = false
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
        #if os(iOS)
        Button("Preview setup screen") { previewsSetup = true }
          .fullScreenCover(isPresented: $previewsSetup) {
            SetupImportPreview { previewsSetup = false }
          }
        #endif
      } header: {
        Text("Early access")
      } footer: {
        Text("Off, Apple Wallet reads “Coming soon” until a Sure server is connected. Wallet access already given is not affected.")
      }
      if let startOver {
        #if os(iOS)
        if wallet?.state == .authorized {
          Section {
            Button("Turn off Wallet access") {
              if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
            }
            .accessibilityHint("Opens Sure in the Settings app")
          } footer: {
            Text("iOS keeps Sure’s Wallet access until you turn it off in Settings. A reset cannot remove it, so do this first for a clean start.")
          }
        }
        #endif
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
          Text(wallet?.state == .authorized
            ? "This deletes Sure’s data on this device. It can’t be undone. Wallet access stays on until you turn it off in Settings."
            : "This deletes Sure’s data on this device. It can’t be undone.")
        }
      }
    }
    .navigationTitle("Diagnostics")
  }
}
