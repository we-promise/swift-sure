import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ReceiptImportPicker {
  var photos = false
  var files = false
  var selection: PhotosPickerItem?
}

extension View {
  func receiptImports(
    _ picker: Binding<ReceiptImportPicker>,
    reader: any ReceiptReading,
    capture: @escaping (@escaping () async throws -> Data) -> Void
  ) -> some View {
    photosPicker(isPresented: picker.photos, selection: picker.selection, matching: .images)
      .onChange(of: picker.wrappedValue.selection) { _, item in
        guard let item else { return }
        picker.wrappedValue.selection = nil
        capture {
          guard let bytes = try await item.loadTransferable(type: Data.self) else { throw ReceiptFailure.readFailed }
          return bytes
        }
      }
      .fileImporter(isPresented: picker.files, allowedContentTypes: [.image, .pdf]) { result in
        capture { try await reader.read(result.get()) }
      }
  }
}
