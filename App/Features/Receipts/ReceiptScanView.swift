import AVFoundation
import SwiftUI

/// The real scanner and the sample camera share the same capture flow.
struct ReceiptCamera {
  typealias Finish = (Result<Data, Error>?) -> Void
  var authorize: @MainActor () async -> Bool
  var view: @MainActor (@escaping Finish) -> AnyView

  static let live = ReceiptCamera {
    guard ReceiptScanner.isSupported else { return false }
    return await AVCaptureDevice.requestAccess(for: .video)
  } view: { finish in
    AnyView(ReceiptScanner(finish: finish).ignoresSafeArea())
  }
}

extension EnvironmentValues {
  @Entry var receiptCamera = ReceiptCamera.live
}

struct ReceiptScanView: View {
  let store: ReceiptStore
  @Environment(\.receiptCamera) private var camera
  @Environment(\.dismiss) private var dismiss
  @Environment(\.hidesAmounts) private var hidden
  @State private var stage = Stage.starting
  @State private var picker = ReceiptImportPicker()

  private enum Stage {
    case starting, scanning, saving, unavailable
    case saved(Receipt)
    case failed(String)
  }

  var body: some View {
    Group {
      switch stage {
      case .starting:
        Color.clear.task {
          let allowed = await camera.authorize()
          if !Task.isCancelled { stage = allowed ? .scanning : .unavailable }
        }
      case .scanning:
        camera.view(finish)
      case .saving:
        LoadingLines(count: 2, label: "Saving receipt")
          .padding(.horizontal, SureTheme.margin)
      case .saved(let receipt):
        result {
          if !hidden {
            ReceiptImage(store: store, receipt: receipt, pixels: 700)
              .frame(maxWidth: 220, maxHeight: 300)
              .padding(12)
              .background(SureTheme.surface, in: .rect(cornerRadius: SureTheme.cardRadius))
          }
          Label("Receipt saved", systemImage: "checkmark.circle.fill")
            .font(SureTheme.title)
            .accessibilityAddTraits(.isHeader)
          if let printed = store.review.printed[receipt.id], let source = store.review.source(for: receipt.id) {
            ReceiptSummary(receipt: receipt, printed: printed, compact: true)
              .multilineTextAlignment(.leading)
              .cardSurface()
            ReceiptReadingLabel(source: source)
          } else if store.review.failures.contains(receipt.id) {
            Text("Sure could not read the receipt. You can still link it manually.")
              .font(SureTheme.small).foregroundStyle(SureTheme.muted)
          } else if store.review.matches[receipt.id] == nil {
            Text("Reading on this device…").font(SureTheme.small).foregroundStyle(SureTheme.muted)
          }
          Text("Find it in More → Receipts.")
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.muted)
        } actions: {
          Button("Scan another", systemImage: "camera") { stage = .starting }
          close("Done")
        }
      case .unavailable:
        result {
          Text("Camera unavailable").font(SureTheme.title)
          Text("Import a photo or PDF. If you denied camera access, you can allow it in Settings.")
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.muted)
        } actions: {
          Button("Choose from Photos", systemImage: "photo") { picker.photos = true }
          Button("Choose from Files", systemImage: "folder") { picker.files = true }
            .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
          close("Cancel")
        }
      case .failed(let message):
        result {
          Notice(message)
        } actions: {
          Button("Try again") { stage = .starting }
          close("Cancel")
        }
      }
    }
    .screenBackground()
    .receiptImports($picker, reader: store.reader, capture: save)
  }

  private func result(
    @ViewBuilder content: () -> some View,
    @ViewBuilder actions: () -> some View
  ) -> some View {
    ScrollView {
      VStack(spacing: SureTheme.gap, content: content)
        .multilineTextAlignment(.center)
        .foregroundStyle(SureTheme.text)
        .padding(24)
        .frame(maxWidth: 480)
    }
    .scrollBounceBehavior(.basedOnSize)
    .defaultScrollAnchor(.center, for: .alignment)
    .safeAreaInset(edge: .bottom) {
      VStack(spacing: 10, content: actions)
        .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
        .padding(SureTheme.margin)
        .frame(maxWidth: 480)
    }
  }

  private func close(_ title: LocalizedStringKey) -> some View {
    Button(title) { dismiss() }
      .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
  }

  private func finish(_ result: Result<Data, Error>?) {
    guard case .scanning = stage else { return }
    guard let result else { dismiss(); return }
    save { try result.get() }
  }

  private func save(_ read: @escaping () async throws -> Data) {
    stage = .saving
    Task {
      do {
        stage = .saved(try await store.save(read()))
      } catch is CancellationError {
        dismiss()
      } catch {
        stage = .failed(ReceiptCapture.failureMessage(error))
      }
    }
  }
}

struct ReceiptReadingLabel: View {
  let source: ReceiptEvidence.Source

  var body: some View {
    Text(source == .visionAndModel ? "Read with Vision and Apple Intelligence" : "Read with Apple Vision")
      .font(SureTheme.small)
      .foregroundStyle(SureTheme.muted)
  }
}
