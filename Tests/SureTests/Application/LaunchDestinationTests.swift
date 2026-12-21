import Foundation
import Testing
@testable import Sure

@Suite
struct LaunchDestinationTests {
  @Test func defaultsToHomeAndRestoresEachDestination() throws {
    let name = "LaunchDestinationTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }

    #expect(LaunchDestination.load(from: defaults) == .home)
    defaults.set("unknown", forKey: LaunchDestination.storageKey)
    #expect(LaunchDestination.load(from: defaults) == .home)
    for destination in LaunchDestination.allCases {
      defaults.set(destination.rawValue, forKey: LaunchDestination.storageKey)
      #expect(LaunchDestination.load(from: defaults) == destination)
    }
    #expect(LaunchDestination.camera.tab == .home)
    #expect(LaunchDestination.allCases.filter { $0 != .camera }.map(\.tab) == AppSection.allCases)
  }

  @Test(arguments: [true, false])
  func migratesCameraSwitchOnce(enabled: Bool) throws {
    let name = "LaunchDestinationTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }

    defaults.set(enabled, forKey: "openReceiptCameraOnLaunch")
    let expected: LaunchDestination = enabled ? .camera : .home
    #expect(LaunchDestination.load(from: defaults) == expected)
    #expect(defaults.object(forKey: "openReceiptCameraOnLaunch") == nil)
    #expect(defaults.string(forKey: LaunchDestination.storageKey) == expected.rawValue)
    defaults.set("activity", forKey: LaunchDestination.storageKey)
    #expect(LaunchDestination.load(from: defaults) == .activity)
  }
}
