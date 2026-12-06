import SwiftUI

/// An icon by its system symbol name, drawn with the app's own art where we
/// have it and with the system's symbol where we do not. Names stay system
/// names so saved data and the server's categories keep working.
struct SureSymbol: View {
  var name: String
  /// The side of the drawing at the default text size.
  var size: CGFloat = 20
  @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

  init(_ name: String, size: CGFloat = 20) {
    self.name = name
    self.size = size
  }

  var body: some View {
    if let asset = Self.asset(for: name) {
      Image(asset)
        .resizable()
        .scaledToFit()
        .frame(width: size * scale, height: size * scale)
    } else {
      Image(systemName: name)
        .font(.system(size: size * 0.85, weight: .medium))
    }
  }

  /// Our drawing for a system symbol, if there is one.
  static func asset(for symbol: String) -> String? { assets[symbol] }

  private static let assets: [String: String] = [
    "cart.fill": "IconCart",
    "fork.knife": "IconDining",
    "car.fill": "IconCar",
    "bolt.fill": "IconBolt",
    "bag.fill": "IconBag",
    "creditcard": "IconCard",
    "creditcard.fill": "IconCard",
    "banknote": "IconCash",
    "banknote.fill": "IconCash",
    "percent": "IconPercent",
    "arrow.down.left.circle.fill": "IconIncome",
    "arrow.left.arrow.right": "IconTransfer",
    "building.columns": "IconBank",
    "building.columns.fill": "IconBank",
    "chart.line.uptrend.xyaxis": "IconInvest",
    "house.fill": "TabHome",
    "arrow.triangle.2.circlepath": "IconSync",
    "arrow.trianglehead.2.clockwise.rotate.90": "IconSync",
    "chart.bar.xaxis": "IconBars",
    "gearshape": "IconGear",
    "ladybug": "IconBug",
    "wallet.bifold": "IconWallet",
    "wallet.bifold.fill": "IconWallet",
    "server.rack": "IconServer",
    "lock.shield": "IconDevice",
    "list.bullet": "TabActivity",
    "chart.pie": "TabPlan"
  ]
}
