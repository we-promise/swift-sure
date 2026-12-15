import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The same native pickers serve the Activity menu and the inbox toolbar.
struct ReceiptCapture: ViewModifier {
  enum Placement {
    case activity(newTransaction: (() -> Void)?)
    case inbox
  }

  let store: ReceiptStore
  let placement: Placement
  @State private var camera = false
  @State private var photos = false
  @State private var files = false
  @State private var selection: PhotosPickerItem?
  @State private var message: String?
  @State private var saved = false
  @State private var busy = false

  func body(content: Content) -> some View {
    content
      .toolbar {
        ToolbarItemGroup(placement: .primaryAction) {
          switch placement {
          case .activity(let newTransaction):
            Menu("Add", systemImage: "plus") {
              if let newTransaction {
                Button("New transaction", systemImage: "plus", action: newTransaction)
                Divider()
              }
              scan
              imports
            }
            .disabled(busy || store.isSaving)
          case .inbox:
            scan.disabled(busy || store.isSaving)
            imports.disabled(busy || store.isSaving)
          }
        }
      }
      .safeAreaInset(edge: .top) {
        if let message {
          HStack {
            if saved {
              Label(message, systemImage: "checkmark.circle")
                .font(SureTheme.smallStrong)
                .foregroundStyle(SureTheme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 4)
            } else {
              Notice(message)
            }
            Button("Dismiss", systemImage: "xmark") { self.message = nil }
              .labelStyle(.iconOnly)
              .frame(minWidth: 44, minHeight: 44)
          }
          .padding(.horizontal, SureTheme.margin)
          .task(id: message) {
            guard saved else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { self.message = nil }
          }
        } else if busy {
          LoadingLines(count: 1, label: "Saving receipt").padding(.horizontal, SureTheme.margin)
        }
      }
      .photosPicker(isPresented: $photos, selection: $selection, matching: .images)
      .onChange(of: selection) { _, item in
        guard let item else { return }
        selection = nil
        capture {
          guard let bytes = try await item.loadTransferable(type: Data.self) else { throw ReceiptFailure.readFailed }
          return bytes
        }
      }
      .fileImporter(isPresented: $files, allowedContentTypes: [.image, .pdf]) { result in
        capture { try await store.reader.read(result.get()) }
      }
      .fullScreenCover(isPresented: $camera) {
        ReceiptScanner { result in
          camera = false
          if let result { capture { try result.get() } }
        }
        .ignoresSafeArea()
      }
  }

  private var scan: some View {
    Button("Scan receipt", systemImage: "camera") {
      message = nil
      if ReceiptScanner.isSupported {
        camera = true
      } else {
        saved = false
        message = String(localized: "The scanner is unavailable. Import a photo or PDF instead.")
      }
    }
  }

  private var imports: some View {
    Menu("Import receipt", systemImage: "square.and.arrow.down") {
      Button("Choose from Photos", systemImage: "photo") { photos = true }
      Button("Choose from Files", systemImage: "folder") { files = true }
    }
  }

  private func capture(_ read: @escaping () async throws -> Data) {
    busy = true
    message = nil
    saved = false
    Task {
      defer { busy = false }
      do {
        try await store.save(read())
        saved = true
        message = String(localized: "Saved to More → Receipts")
      } catch is CancellationError {
        return
      } catch ReceiptFailure.tooLarge {
        message = String(localized: "Choose a receipt up to 10 MB.")
      } catch ReceiptFailure.tooManyPages {
        message = String(localized: "Choose a receipt with up to 10 pages.")
      } catch ReceiptFailure.duplicate {
        message = String(localized: "This receipt is already in More → Receipts.")
      } catch ReceiptFailure.invalidDocument {
        message = String(localized: "Choose a readable image or an unlocked PDF.")
      } catch {
        message = String(localized: "Sure could not save the receipt. Try again.")
      }
    }
  }
}

extension View {
  @ViewBuilder
  func activityAddMenu(store: ReceiptStore?, newTransaction: (() -> Void)?) -> some View {
    if let store {
      modifier(ReceiptCapture(store: store, placement: .activity(newTransaction: newTransaction)))
    } else {
      self
    }
  }
}
