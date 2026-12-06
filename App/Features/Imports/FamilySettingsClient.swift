/// The family's read-only settings on a Sure server.
protocol FamilySettingsClient {
  func fetchFamilySettings() async throws -> FamilySettings
}
