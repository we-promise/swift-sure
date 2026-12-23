import Foundation

/// One gate for every Sure network operation, including authentication and uploads.
public final class BackendAccessGate: @unchecked Sendable {
  public enum Permit: Equatable, Sendable {
    case subscription(Int)
    /// Public demo requests remain valid when a StoreKit entitlement changes.
    case demo
  }

  private let lock = NSLock()
  private var expiration: Date?
  private var generation = 0
  private var cancellations: [UUID: (Permit, @Sendable () -> Void)] = [:]
  private let now: @Sendable () -> Date

  public init(now: @escaping @Sendable () -> Date = { Date() }) { self.now = now }

  public var isAllowed: Bool { lock.withLock { expiration.map { $0 > now() } ?? false } }

  public func isAllowed(for url: URL?) -> Bool {
    isAllowed || SureDemoServer.allowsRequest(to: url)
  }

  public func update(expiration: Date?) {
    let callbacks = lock.withLock {
      self.expiration = expiration
      guard expiration.map({ $0 > now() }) != true else { return [@Sendable () -> Void]() }
      generation += 1
      let subscriptionIDs = cancellations.compactMap { id, entry -> UUID? in
        guard case .subscription = entry.0 else { return nil }
        return id
      }
      let result = subscriptionIDs.compactMap { cancellations.removeValue(forKey: $0)?.1 }
      return result
    }
    callbacks.forEach { $0() }
  }

  public func check() throws {
    guard isAllowed else { throw BackendAccessError.subscriptionRequired }
  }

  public func check(for url: URL?) throws {
    guard isAllowed(for: url) else { throw BackendAccessError.subscriptionRequired }
  }

  public func permit() throws -> Permit {
    try lock.withLock {
      guard expiration.map({ $0 > now() }) == true else { throw BackendAccessError.subscriptionRequired }
      return .subscription(generation)
    }
  }

  public func permit(for url: URL?) throws -> Permit {
    if SureDemoServer.allowsRequest(to: url) { return .demo }
    return try permit()
  }

  public func validate(_ permit: Permit, for url: URL? = nil) throws {
    try lock.withLock {
      let valid: Bool
      switch permit {
      case .subscription(let issuedGeneration):
        valid = generation == issuedGeneration && expiration.map({ $0 > now() }) == true
      case .demo:
        valid = SureDemoServer.allowsRequest(to: url)
      }
      guard valid else {
        throw BackendAccessError.subscriptionRequired
      }
    }
  }

  /// The request reached the transport. Discarding its reply says nothing
  /// about whether Sure already committed a write.
  public func validateResponse(_ permit: Permit, for url: URL?) throws {
    do { try validate(permit, for: url) }
    catch { throw BackendAccessError.responseDiscarded }
  }

  public func register(_ id: UUID, permit: Permit, for url: URL? = nil,
                cancel: @escaping @Sendable () -> Void) throws {
    try lock.withLock {
      switch permit {
      case .subscription(let issuedGeneration):
        guard generation == issuedGeneration, expiration.map({ $0 > now() }) == true else {
          throw BackendAccessError.subscriptionRequired
        }
      case .demo:
        guard SureDemoServer.allowsRequest(to: url) else { throw BackendAccessError.subscriptionRequired }
      }
      cancellations[id] = (permit, cancel)
    }
  }

  public func unregister(_ id: UUID) { lock.withLock { _ = cancellations.removeValue(forKey: id) } }
}

public enum BackendAccessError: LocalizedError {
  case subscriptionRequired
  case responseDiscarded
  public var errorDescription: String? {
    String(localized: "Sync is paused. Start or restore a subscription to connect to Sure. Downloaded data and local features remain available.")
  }
}
