import SwiftUI

/// A `SureSky` filling its space. It drifts slowly, and holds still under
/// Reduce Motion or Low Power Mode. Without Metal it is a still gradient.
struct SureSkyView: View {
  @Environment(\.colorScheme) private var colorScheme
  var sky: SureSky

  var body: some View {
    Group {
      #if os(iOS)
      if SureSkyRenderer.shared != nil {
        SureSkyMetal(sky: sky.resolved(isLight: colorScheme == .light))
      } else {
        fallback
      }
      #else
      fallback
      #endif
    }
    .accessibilityHidden(true)
  }

  private var fallback: some View {
    ZStack {
      SetupPalette.ground
      RadialGradient(
        colors: [FirstRunPalette.logoGreen.opacity(0.34), .clear],
        center: UnitPoint(x: 0.9, y: 0.05), startRadius: 0, endRadius: 420
      )
      RadialGradient(
        colors: [SetupPalette.glow.opacity(0.9), .clear],
        center: UnitPoint(x: 0.05, y: 0.95), startRadius: 0, endRadius: 460
      )
    }
  }
}

#if os(iOS)
private struct SureSkyMetal: UIViewRepresentable {
  var sky: SureSky

  func makeUIView(context: Context) -> SureSkyMetalView { SureSkyMetalView(sky: sky) }
  func updateUIView(_ view: SureSkyMetalView, context: Context) { view.sky = sky }
}

/// The Metal layer and the clock that moves the sky.
final class SureSkyMetalView: UIView {
  override class var layerClass: AnyClass { CAMetalLayer.self }
  private var metal: CAMetalLayer? { layer as? CAMetalLayer }

  var sky: SureSky {
    didSet {
      guard sky != oldValue else { return }
      time = sky.start
      drawFrame()
    }
  }

  private var time: Double
  private var lastTick: CFTimeInterval?
  private var displayLink: CADisplayLink?

  init(sky: SureSky) {
    self.sky = sky
    time = sky.start
    super.init(frame: .zero)
    isOpaque = true
    isUserInteractionEnabled = false
    metal?.device = SureSkyRenderer.shared?.device
    metal?.pixelFormat = SureSkyRenderer.pixelFormat
    metal?.framebufferOnly = true
    for name in [UIAccessibility.reduceMotionStatusDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange] {
      NotificationCenter.default.addObserver(self, selector: #selector(conditionsChanged), name: name, object: nil)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    updateAnimation()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let scale = window?.screen.scale ?? traitCollection.displayScale
    metal?.contentsScale = scale
    metal?.drawableSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
    drawFrame()
  }

  @objc private func conditionsChanged() {
    DispatchQueue.main.async { [weak self] in self?.updateAnimation() }
  }

  /// The link holds its target, so it only lives while the view is on screen.
  private func updateAnimation() {
    let moves = window != nil
      && !UIAccessibility.isReduceMotionEnabled
      && !ProcessInfo.processInfo.isLowPowerModeEnabled
    if moves, displayLink == nil {
      let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
      link.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
      link.add(to: .main, forMode: .common)
      displayLink = link
    } else if !moves {
      displayLink?.invalidate()
      displayLink = nil
      lastTick = nil
    }
  }

  @objc private func tick(_ link: CADisplayLink) {
    if let lastTick { time += (link.timestamp - lastTick) * sky.speed }
    lastTick = link.timestamp
    drawFrame()
  }

  private func drawFrame() {
    guard let metal else { return }
    SureSkyRenderer.shared?.draw(sky, time: time, in: metal)
  }
}
#endif
