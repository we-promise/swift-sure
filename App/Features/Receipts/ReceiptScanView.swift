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
  @Environment(\.dynamicTypeSize) private var typeSize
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
            ReceiptImage(store: store, receipt: receipt, pixels: 900)
              .clipShape(.rect(cornerRadius: 6))
              .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
              .frame(maxWidth: 240)
              .containerRelativeFrame(.vertical) { height, _ in
                min(300, height * (typeSize.isAccessibilitySize ? 0.35 : 0.5))
              }
              .padding(.bottom, 8)
              .accessibilityHidden(true)
          }
          VStack(spacing: 8) {
            Label {
              Text(typeSize.isAccessibilitySize ? "Saved" : "Receipt saved")
            } icon: {
              Image(systemName: "checkmark.circle.fill").foregroundStyle(SureTheme.positive)
            }
            .font(SureTheme.title)
            .accessibilityLabel("Receipt saved")
            .accessibilityAddTraits(.isHeader)
            if let printed = store.review.printed[receipt.id] {
              SavedReceiptDetails(printed: printed)
            } else if store.review.failures.contains(receipt.id) {
              Text("Text unreadable").font(SureTheme.body).foregroundStyle(SureTheme.muted)
            } else {
              LoadingLines(count: 1, label: "Reading receipt").frame(width: 140)
            }
          }
        } actions: {
          if typeSize >= .xxLarge {
            savedActions
          } else {
            ViewThatFits(in: .horizontal) {
              HStack(spacing: 12) { savedActions }
              VStack(spacing: 10) { savedActions }
            }
          }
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
          cancel
        }
      case .failed(let message):
        result {
          Notice(message)
        } actions: {
          Button("Try again") { stage = .starting }
          cancel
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

  @ViewBuilder
  private var savedActions: some View {
    Button {
      stage = .starting
    } label: {
      Label("Scan another", systemImage: "camera").padding(.horizontal, 12)
    }
    .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
    Button("Done") { dismiss() }
  }

  private var cancel: some View {
    Button("Cancel") { dismiss() }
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

private struct SavedReceiptDetails: View {
  let printed: ReceiptPrint

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 8) {
        merchant
        if printed.merchant != nil, printed.total != nil {
          Text("·").accessibilityHidden(true)
        }
        total
      }
      VStack(spacing: 4) {
        merchant
        total
      }
    }
    .font(SureTheme.body)
    .foregroundStyle(SureTheme.muted)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("receipt-saved-details")
  }

  @ViewBuilder
  private var merchant: some View {
    if let name = printed.merchant { Text(name) }
  }

  @ViewBuilder
  private var total: some View {
    if let amount = printed.total {
      Text(amount)
        .font(SureTheme.bodyStrong)
        .accessibilityLabel("Receipt total \(amount)")
        .amountPrivacy()
    }
  }
}
