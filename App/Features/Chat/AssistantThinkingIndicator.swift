import SwiftUI

/// Shown while a reply is on its way, in the place the reply will appear: a
/// small bubble with three dots that take turns. Still under Reduce Motion.
struct AssistantThinkingIndicator: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: 5) {
      ForEach(0..<3, id: \.self) { index in
        if reduceMotion {
          dot.opacity(0.6)
        } else {
          dot.phaseAnimator([0, 1, 2]) { dot, phase in
            dot
              .opacity(phase == index ? 1 : 0.35)
              .offset(y: phase == index ? -2 : 0)
          } animation: { _ in .easeInOut(duration: 0.35) }
        }
      }
    }
    .padding(.horizontal, 14)
    .frame(height: 36)
    .background(SureTheme.chatReply, in: .capsule)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("The assistant is thinking")
    .accessibilityIdentifier("assistant-thinking-indicator")
  }

  private var dot: some View {
    Circle().fill(SureTheme.chat).frame(width: 7, height: 7)
  }
}
