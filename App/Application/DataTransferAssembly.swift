import Foundation
import SureKit
import SwiftUI

/// Imports and exports for a connected Sure server. Their clients talk to
/// the network only through the gated transport, and run under the session
/// checks of the finance repository.
@MainActor
struct DataTransferAssembly {
  let imports: ImportsStore
  let exports: ExportsStore

  init(
    connection services: ConnectionAssembly,
    repository: CachedFinanceRepository,
    accounts: @escaping () -> [FinanceAccount]
  ) {
    // Export files are fetched over their own sessions: one that hands
    // Sure's redirect back, and one that then fetches the file without the
    // credentials sent to Sure. Neither keeps anything in an HTTP cache.
    let halting = SubscriptionHTTPDataTransport(
      base: RedirectLocationHTTPDataTransport(base: URLSessionHTTPDataTransport(session: URLSession(
        configuration: Self.sessionConfiguration(), delegate: RedirectHaltingDelegate(), delegateQueue: nil
      ))),
      gate: services.accessGate
    )
    let files = SubscriptionHTTPDataTransport(
      base: URLSessionHTTPDataTransport(session: URLSession(
        configuration: Self.sessionConfiguration(), delegate: DemoRedirectPolicy(), delegateQueue: nil
      )),
      gate: services.accessGate
    )
    let client = DataTransferRepository(
      session: repository,
      imports: ImportsAPIClient(transport: services.transport),
      importSessions: ImportSessionsAPIClient(transport: services.transport),
      exports: FamilyExportsAPIClient(
        transport: services.transport,
        // The status read just before a download has already renewed an
        // expired sign-in on the main transport.
        redirects: SureAPITransport(session: services.session, dataTransport: halting),
        files: files
      ),
      settings: FamilySettingsAPIClient(transport: services.transport)
    )
    let exportFiles = TemporaryExportFileStore()
    // A file left behind by an earlier run is of no further use.
    Task { await exportFiles.removeAll() }
    let connection = services.connection
    let gate = services.accessGate
    imports = ImportsStore(
      client: client, settings: client, reader: SecurityScopedImportFileReader(),
      destination: { [weak connection] in
        guard let server = connection?.connectedServerURL, let id = connection?.connectedSnapshotIdentity,
              !id.isEmpty, gate.isAllowed(for: server) else { return nil }
        return UploadDestination(serverURL: server, connectionID: id)
      },
      accounts: accounts
    )
    exports = ExportsStore(client: client, files: exportFiles)
  }

  /// Forgets everything, for when the Sure session changes.
  func reset() {
    imports.reset()
    exports.reset()
  }

  private static func sessionConfiguration() -> URLSessionConfiguration {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.urlCache = nil
    configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
    return configuration
  }
}

extension View {
  /// Puts the import and export stores in the environment. Nil while no
  /// Sure server is connected.
  func dataTransfer(_ assembly: DataTransferAssembly?) -> some View {
    environment(\.importsStore, assembly?.imports)
      .environment(\.exportsStore, assembly?.exports)
  }
}
