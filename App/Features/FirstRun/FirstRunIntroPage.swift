import SwiftUI

/// First step: floating chart artwork behind one headline and one button.
struct FirstRunIntroPage: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var copy: FirstRunCopy
  var showcase: FirstRunShowcase
  var configuration: FirstRunConfiguration
  var start: () -> Void

  @State private var risen = false

  var body: some View {
    // The artwork floats behind the copy; on short screens the darkened lower
    // half of the backdrop keeps the copy legible.
    ZStack(alignment: .bottom) {
      FirstRunShowcaseStage(showcase: showcase, configuration: configuration)
        .padding(.top, 48)
        .frame(maxHeight: .infinity, alignment: .top)
      text
    }
    .onAppear { risen = true }
  }

  private var text: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(spacing: 8) {
        Image("SureLogo")
          .resizable()
          .scaledToFit()
          .frame(width: 26, height: 26)
          .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        Text(verbatim: "Sure")
          .font(.headline)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: "Sure"))
      .firstRunRise(risen, delay: 0, reduceMotion: reduceMotion)

      Text(copy.introTitle)
        .font(.largeTitle.weight(.medium))
        .tracking(-1.1)
        .minimumScaleFactor(0.7)
        .shadow(color: .black.opacity(0.3), radius: 10, y: 2)
        .accessibilityAddTraits(.isHeader)
        .firstRunRise(risen, delay: 0.06, reduceMotion: reduceMotion)

      Text(copy.introBody)
        .font(.callout)
        .foregroundStyle(.white.opacity(0.78))
        .padding(.bottom, 10)
        .firstRunRise(risen, delay: 0.12, reduceMotion: reduceMotion)

      VStack(spacing: 12) {
        Button(action: start) {
          HStack(spacing: 8) {
            Text(copy.introAction)
            Image(systemName: "arrow.right")
          }
          .font(.headline)
          .frame(maxWidth: .infinity, minHeight: 56)
          .contentShape(Rectangle())
        }
        .buttonStyle(FirstRunPrimaryButtonStyle())

        Text(copy.introFootnote)
          .font(.footnote)
          .foregroundStyle(.white.opacity(0.65))
      }
      .frame(maxWidth: .infinity)
      .firstRunRise(risen, delay: 0.18, reduceMotion: reduceMotion)
    }
    .foregroundStyle(.white)
    .frame(maxWidth: 520, alignment: .leading)
    .padding(.horizontal, 24)
    .padding(.bottom, 24)
  }
}
