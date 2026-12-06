import Foundation

/// Reads the names behind the identifiers a rule refers to. A rule stores a
/// category, merchant or tag by ID; a person knows it by name.
struct RuleNamesAPIClient {
  var transport: SureAPITransport

  /// Names by identifier, from Sure's categories, merchants and tags.
  ///
  /// The names are a courtesy on a read-only screen, so a list that cannot be
  /// read is left out instead of failing the rules with it: the rule is then
  /// worded without that name. Cancellation still stops the whole read.
  func fetchAll() async throws -> [UUID: String] {
    var names: [UUID: String] = [:]
    let lookups: [() async throws -> [NamedDTO]] = [
      { try await CategoriesAPIClient(transport: transport).fetchAll().map { NamedDTO(id: $0.id, name: $0.name) } },
      { try await transport.send(APIRequest<[NamedDTO]>(method: .get, pathComponents: ["api", "v1", "merchants"])) },
      { try await transport.send(APIRequest<[NamedDTO]>(method: .get, pathComponents: ["api", "v1", "tags"])) }
    ]
    for lookup in lookups {
      try Task.checkCancellation()
      do {
        for item in try await lookup() { names[item.id] = item.name }
      } catch {
        if DataFailure(error) == .cancelled { throw error }
      }
    }
    return names
  }

  /// The two fields this needs of `MerchantDetail` and `TagDetail`.
  struct NamedDTO: Decodable {
    var id: UUID
    var name: String
  }
}
