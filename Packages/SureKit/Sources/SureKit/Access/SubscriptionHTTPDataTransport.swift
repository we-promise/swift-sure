import Foundation

public struct SubscriptionHTTPDataTransport: HTTPDataTransport {
  public var base: any HTTPDataTransport
  public var gate: BackendAccessGate

  public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    let permit = try gate.permit(for: request.url)
    let id = UUID()
    let cancellation = SubscriptionRequestCancellation()
    try gate.register(id, permit: permit, for: request.url, cancel: { cancellation.cancel() })
    defer { gate.unregister(id) }
    let task = Task {
      try Task.checkCancellation()
      try gate.validate(permit, for: request.url)
      return try await base.data(for: request)
    }
    cancellation.install { task.cancel() }
    return try await withTaskCancellationHandler {
      let result = try await task.value
      try Task.checkCancellation()
      try gate.validateResponse(permit, for: result.1.url)
      return result
    } onCancel: { cancellation.cancel() }
  }

  public init(base: any HTTPDataTransport, gate: BackendAccessGate) {
    self.base = base
    self.gate = gate
  }
}

// Revocation can happen before the request task exists. Remember it so installing
// the task's cancellation action cannot lose that notification.
public final class SubscriptionRequestCancellation: @unchecked Sendable {
  private let lock = NSLock()
  private var isCancelled = false
  private var action: (@Sendable () -> Void)?

  public init() {}

  public func install(_ action: @escaping @Sendable () -> Void) {
    let shouldCancel = lock.withLock {
      if isCancelled { return true }
      self.action = action
      return false
    }
    if shouldCancel { action() }
  }

  public func cancel() {
    let action = lock.withLock {
      isCancelled = true
      let action = self.action
      self.action = nil
      return action
    }
    action?()
  }
}
