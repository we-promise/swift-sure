import SwiftUI
import UniformTypeIdentifiers

/// File sharing and importing records are two separate decisions.
struct ImportUploadView: View {
  @Bindable var store: ImportUploadStore

  @Environment(\.dismiss) private var dismiss
  @State private var isChoosingFile = false
  @State private var isConfirming = false

  private static let fileTypes: [UTType] = [.commaSeparatedText, .text]
    + ["ndjson", "jsonl"].compactMap { UTType(filenameExtension: $0) }

  private static let columnFields: [(label: LocalizedStringKey, name: String, path: WritableKeyPath<ImportDraft.Columns, String?>)] = [
    ("Date column", "Date column", \.date),
    ("Amount column", "Amount column", \.amount),
    ("Name column", "Name column", \.name),
    ("Category column", "Category column", \.category),
    ("Notes column", "Notes column", \.notes),
    ("Tags column", "Tags column", \.tags),
    ("Currency column", "Currency column", \.currency),
    ("Account column", "Account column", \.account)
  ]

  private var dateFormats: [String] {
    var formats = ["%Y-%m-%d", "%m/%d/%Y", "%d/%m/%Y", "%d.%m.%Y", "%m-%d-%Y", "%d-%m-%Y"]
    for extra in [store.familyDateFormat, store.dateFormat] {
      if let extra, !formats.contains(extra) { formats.insert(extra, at: 0) }
    }
    return formats
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          if !store.hasDestination {
            Notice("The connection or access changed. Close this screen and choose the file again.")
          } else if let outcome = store.outcome {
            finished(outcome)
          } else {
            if let destination = store.destination { UploadDestinationLabel(destination: destination) }
            fileGroup
            if let review = store.pendingReview {
              sharing(review)
            } else {
              if store.kind == .transactions, store.file != nil {
                SectionHeading("How to read it")
                settings
              }
              progress
              checkResult
              actions
            }
          }
          if store.hasDestination, let message = store.errorMessage { Notice(message) }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.vertical, SureTheme.gap)
      }
      .screenBackground()
      .navigationTitle("Import a file")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(store.outcome == nil ? "Cancel" : "Done") {
            if store.pendingReview != nil { store.discard() }
            dismiss()
          }
            .disabled(store.isBusy)
        }
      }
      .interactiveDismissDisabled(store.isBusy)
      .onChange(of: store.hasDestination) { _, available in
        if !available {
          isConfirming = false
          store.destinationChanged()
        }
      }
      .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: Self.fileTypes, allowsMultipleSelection: false) { result in
        switch result {
        case .success(let urls):
          guard let url = urls.first else { return }
          Task { await store.pick(url) }
        case .failure:
          store.errorMessage = String(localized: "The file couldn’t be opened.")
        }
      }
      .sheet(isPresented: $isConfirming) {
        ConfirmSheet(
          title: "Import this file?",
          message: "\(store.confirmationMessage)\n\nDestination\n\(store.destination?.serverURL.absoluteString ?? "")",
          action: "Import",
          isDestructive: false
        ) {
          Task { await store.send() }
        }
      }
    }
  }

  private func sharing(_ review: ImportUploadStore.SharingReview) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      if store.skipsCheck {
        Text("This export is too large to check first. If you allow sharing, the server will receive the entire file in parts only after you confirm Import.")
      } else {
        Text("Each check sends the entire file, including financial details, to this server. Sure may check it again to match columns or apply your settings.")
        Text("You’ll confirm Import separately before Sure changes your records.")
      }
      Button(sharingAction(review)) { Task { await store.confirmSharing(review) } }
        .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
      Button("Discard file") { store.discard() }
        .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
    }
    .font(SureTheme.body)
    .foregroundStyle(SureTheme.text)
    .disabled(store.isBusy)
  }

  private func sharingAction(_ review: ImportUploadStore.SharingReview) -> LocalizedStringKey {
    if store.skipsCheck {
      return review.destination.isPublicDemo ? "Allow sharing with the demo" : "Allow file sharing"
    }
    return review.destination.isPublicDemo ? "Send to demo for checking" : "Send for checking"
  }

  private var fileGroup: some View {
    VStack(alignment: .leading, spacing: 8) {
      VStack(spacing: 0) {
        if let file = store.file {
          FormRow("File") {
            Text(verbatim: file.name)
              .foregroundStyle(SureTheme.text)
              .multilineTextAlignment(.trailing)
              .fixedSize(horizontal: false, vertical: true)
          }
          .accessibilityElement(children: .combine)
          RowRule(inset: .text)
          FormRow("Kind") {
            Text(file.kind == .sure ? "Sure export" : "Transactions (CSV)")
              .foregroundStyle(SureTheme.text)
              .multilineTextAlignment(.trailing)
              .fixedSize(horizontal: false, vertical: true)
          }
          .accessibilityElement(children: .combine)
          RowRule(inset: .text)
        }
        Button {
          isChoosingFile = true
        } label: {
          HStack {
            Text(store.file == nil ? "Choose a file" : "Choose another file")
              .foregroundStyle(SureTheme.text)
            Spacer(minLength: 8)
            DisclosureChevron()
          }
          .padding(.horizontal, 16)
          .frame(minHeight: 56)
          .contentShape(.rect)
        }
        .buttonStyle(RowButtonStyle())
        .disabled(store.isBusy)
        .accessibilityHint("Opens the file picker")
      }
      .font(SureTheme.body)
      .rowGroup()
      if store.file == nil {
        Text("Choose a CSV of transactions up to 10 MB or a Sure export (.ndjson). You’ll review the destination before the file leaves this device.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .padding(.horizontal, 4)
      }
    }
  }

  private var settings: some View {
    VStack(spacing: 0) {
      FormRow("Into account") {
        Picker("Into account", selection: $store.accountID) {
          Text("Not set").tag(UUID?.none)
          ForEach(store.accounts) { account in
            Text(account.name).tag(UUID?.some(account.id))
          }
        }
        .labelsHidden()
        .tint(SureTheme.text)
      }
      ForEach(Array(Self.columnFields.enumerated()), id: \.offset) { _, field in
        RowRule(inset: .text)
        FormRow(field.label) {
          Picker(field.name, selection: column(field.path)) {
            Text("None").tag(String?.none)
            ForEach(columnChoices(field.path), id: \.self) { header in
              Text(header).tag(String?.some(header))
            }
          }
          .labelsHidden()
          .tint(SureTheme.text)
        }
      }
      RowRule(inset: .text)
      FormRow("Dates look like") {
        Picker("Dates look like", selection: $store.dateFormat) {
          Text("Sure’s default").tag(String?.none)
          ForEach(dateFormats, id: \.self) { format in
            Text(ImportText.dateExample(format)).tag(String?.some(format))
          }
        }
        .labelsHidden()
        .tint(SureTheme.text)
      }
      RowRule(inset: .text)
      FormRow("Numbers look like") {
        Picker("Numbers look like", selection: $store.numberFormat) {
          Text("Sure’s default").tag(ImportDraft.NumberFormat?.none)
          ForEach(ImportDraft.NumberFormat.allCases, id: \.self) { format in
            Text(format.rawValue).tag(ImportDraft.NumberFormat?.some(format))
          }
        }
        .labelsHidden()
        .tint(SureTheme.text)
      }
      RowRule(inset: .text)
      FormRow("Money coming in is") {
        Picker("Money coming in is", selection: $store.signage) {
          Text("Sure’s default").tag(ImportDraft.Signage?.none)
          Text("Positive").tag(ImportDraft.Signage?.some(.inflowsPositive))
          Text("Negative").tag(ImportDraft.Signage?.some(.inflowsNegative))
        }
        .labelsHidden()
        .tint(SureTheme.text)
      }
      RowRule(inset: .text)
      FormRow("Columns are split by") {
        Picker("Columns are split by", selection: $store.separator) {
          Text("Sure’s default").tag(ImportDraft.Separator?.none)
          Text("Comma").tag(ImportDraft.Separator?.some(.comma))
          Text("Semicolon").tag(ImportDraft.Separator?.some(.semicolon))
        }
        .labelsHidden()
        .tint(SureTheme.text)
      }
    }
    .font(SureTheme.body)
    .rowGroup()
    .disabled(store.isBusy)
  }

  @ViewBuilder
  private var progress: some View {
    if let activity = store.activity {
      VStack(alignment: .leading, spacing: 12) {
        Text(Self.words(for: activity))
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.text)
        LoadingLines(count: 2, label: "Working")
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .cardSurface()
    }
  }

  @ViewBuilder
  private var checkResult: some View {
    if let check = store.check, let kind = store.kind, !store.isBusy {
      VStack(alignment: .leading, spacing: 8) {
        SectionHeading("What Sure says")
        VStack(alignment: .leading, spacing: 8) {
          Text(check.isValid ? "This file is ready to import." : "This file can’t be imported as it is.")
            .font(SureTheme.bodyStrong)
            .foregroundStyle(check.isValid ? SureTheme.text : SureTheme.negative)
          ForEach(ImportText.checkLines(check, kind: kind), id: \.self) { line in
            Text(line)
              .font(SureTheme.small)
              .foregroundStyle(SureTheme.muted)
          }
          ForEach(Array(check.problems.enumerated()), id: \.offset) { _, problem in
            Notice(problem.message)
          }
          ForEach(check.warnings, id: \.self) { warning in
            Notice(warning, kind: .warning)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
      }
    } else if store.skipsCheck, !store.isBusy {
      Text("This file is too large to check in one piece. Sure checks each part as it arrives.")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .padding(.horizontal, 4)
    }
  }

  @ViewBuilder
  private var actions: some View {
    if store.file != nil, !store.isBusy {
      VStack(spacing: 10) {
        if store.canCheck {
          Button("Check the file") {
            Task { await store.runCheck() }
          }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
        }
        if store.canImport {
          Button("Import") { isConfirming = true }
            .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
            .accessibilityHint("Asks you to confirm first")
        }
      }
    }
  }

  @ViewBuilder
  private func finished(_ outcome: ImportUploadStore.Outcome) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      switch outcome {
      case .started(let detail):
        Text(detail.record.status == .failed ? "The import failed" : "Import started")
          .font(SureTheme.section)
          .foregroundStyle(SureTheme.text)
        Text(detail.record.status == .pending
          ? "Sure has the file but hasn’t started on it. Finish it in Sure on the web."
          : "Sure is adding \(ImportText.rows(detail.stats.rows)). It shows under Imports, with any rows that had a problem.")
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.muted)
          .fixedSize(horizontal: false, vertical: true)
      case .session(let session):
        Text(Self.title(for: session))
          .font(SureTheme.section)
          .foregroundStyle(SureTheme.text)
        Text(Self.detail(for: session))
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.muted)
          .fixedSize(horizontal: false, vertical: true)
        ForEach(ImportText.summaryLines(session.summary), id: \.self) { line in
          Text(line)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
    Button("Done") { dismiss() }
      .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
  }

  private func column(_ path: WritableKeyPath<ImportDraft.Columns, String?>) -> Binding<String?> {
    Binding(
      get: { store.columns[keyPath: path] },
      set: { store.columns[keyPath: path] = $0 }
    )
  }

  /// The file's columns, plus the current choice if Sure no longer lists it.
  private func columnChoices(_ path: WritableKeyPath<ImportDraft.Columns, String?>) -> [String] {
    var choices = store.headers
    if let current = store.columns[keyPath: path], !choices.contains(current) { choices.append(current) }
    return choices
  }

  private static func words(for activity: ImportUploadStore.Activity) -> String {
    switch activity {
    case .reading: String(localized: "Reading the file…")
    case .checking: String(localized: "Asking Sure to check the file…")
    case .uploading(let part, let count):
      count == 1 ? String(localized: "Uploading…") : String(localized: "Uploading part \(part) of \(count)…")
    case .starting: String(localized: "Starting the import…")
    case .waiting: String(localized: "Sure is importing. This can take a while…")
    }
  }

  private static func title(for session: ImportSession) -> String {
    switch session.status {
    case .complete: String(localized: "Imported")
    case .failed: String(localized: "The import failed")
    case .pending, .importing: String(localized: "Still importing")
    }
  }

  private static func detail(for session: ImportSession) -> String {
    switch session.status {
    case .complete: String(localized: "Sure has added everything in the file.")
    case .failed: String(localized: "Sure couldn’t import this file. Nothing more will be added from it.")
    case .pending, .importing: String(localized: "Sure is still working through the file. You can close this; it carries on in Sure.")
    }
  }
}
