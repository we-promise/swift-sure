import Foundation
import Observation

/// Types the newest reply onto the screen a little at a time.
@MainActor
@Observable
final class AssistantReplyReveal {
  private(set) var revealingID: UUID?
  private(set) var revealedCount = 0
  private var task: Task<Void, Never>?

  /// The text to draw for a message: all of it, or the part typed so far.
  func visibleText(for message: AssistantMessage) -> String {
    message.id == revealingID ? String(message.content.prefix(revealedCount)) : message.content
  }

  func start(_ message: AssistantMessage) {
    stop()
    let text = message.content
    revealingID = message.id
    task = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1 / TextReveal.rate))
        guard let self, !Task.isCancelled, revealingID == message.id else { return }
        guard revealedCount < text.count else {
          revealingID = nil
          return
        }
        revealedCount = TextReveal.nextCount(current: revealedCount, text: text)
      }
    }
  }

  func stop() {
    task?.cancel()
    task = nil
    revealingID = nil
    revealedCount = 0
  }
}
