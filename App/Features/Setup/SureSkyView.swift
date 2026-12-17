import SwiftUI

/// A `SureSky` filling its space. It drifts slowly, and holds still under
/// Reduce Motion or Low Power Mode. Without Metal it is a still gradient.
struct SureSkyView: View {
  @Environment(\.colorScheme) private var colorScheme
  var sky: SureSky

  @State private var renderer: SureSkyRenderer?

  var body: some View {
    Group {
      if let renderer {
        SureSkyMetal(renderer: renderer, sky: sky.resolved(isLight: colorScheme == .light))
      } else {
        fallback
      }
    }
    .accessibilityHidden(true)
    .task { renderer = await SureSkyRenderer.preparation.value }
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

private struct SureSkyMetal: UIViewRepresentable {
  let renderer: SureSkyRenderer
  var sky: SureSky

  func makeUIView(context: Context) -> SureSkyMetalView { SureSkyMetalView(renderer: renderer, sky: sky) }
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
  private var hasDrawn = false
  private var lastTick: CFTimeInterval?
  private var displayLink: CADisplayLink?

  private let renderer: SureSkyRenderer

  init(renderer: SureSkyRenderer, sky: SureSky) {
    self.renderer = renderer
    self.sky = sky
    time = sky.start
    super.init(frame: .zero)
    isOpaque = true
    isUserInteractionEnabled = false
    metal?.device = renderer.device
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
    // The sky is a soft gradient. Render at point resolution and leave
    // the text, cards and controls at the display's native scale.
    guard let metal, !bounds.isEmpty else { return }
    let size = CGSize(width: ceil(bounds.width), height: ceil(bounds.height))
    guard metal.contentsScale != 1 || metal.drawableSize != size || !hasDrawn else { return }
    metal.contentsScale = 1
    metal.drawableSize = size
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
    guard let metal else { hasDrawn = false; return }
    hasDrawn = renderer.draw(sky, time: time, in: metal)
  }
}
