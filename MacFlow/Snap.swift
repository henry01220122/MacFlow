import CoreGraphics
import Foundation

struct Snap {
  static let groups: [[Action]] = [
    [.left, .right], [.top, .bottom], [.tl, .tr, .bl, .br],
    [.first, .middle, .last], [.wideL, .last], [.first, .wideR], [.maximize],
  ]
  let screen: Display
  var panel: CGRect {
    let w = min(654, screen.area.width - 20)
    return CGRect(
      x: (screen.area.midX - w / 2).rounded(), y: screen.area.minY + 12, width: w, height: 106)
  }
  var tiles: [[(Action, CGRect)]] {
    let w = (panel.width - 24) / CGFloat(Self.groups.count)
    return Self.groups.enumerated().map { index, group in
      let frame = CGRect(x: 12 + CGFloat(index) * w + 4, y: 15, width: w - 8, height: 48)
      return group.compactMap { a in a.unit.map { (a, $0.expanded(in: frame)) } }
    }
  }
  func inPalette(_ point: CGPoint, open: Bool) -> Bool {
    let activationWidth: CGFloat = open ? panel.width / 2 + 10 : min(180, panel.width / 2)
    return abs(point.x - panel.midX) < activationWidth
      && point.y <= (open ? panel.maxY + 8 : screen.area.minY + 40)
  }
  func group(_ point: CGPoint) -> Int? {
    let local = CGPoint(x: point.x - panel.minX, y: point.y - panel.minY)
    return tiles.firstIndex { $0.contains { $0.1.contains(local) } }
  }
  func choice(_ point: CGPoint) -> Action? {
    let p = CGPoint(x: point.x - panel.minX, y: point.y - panel.minY)
    return tiles.joined().first(where: { $0.1.contains(p) })?.0
  }
  func edge(_ p: CGPoint) -> Action? {
    let f = screen.area
    let l = p.x - f.minX
    let r = f.maxX - p.x
    let t = p.y - f.minY
    let b = f.maxY - p.y
    guard min(l, r, t, b) <= 9 else { return nil }
    if l < 64 && t < 64 { return .tl }
    if r < 64 && t < 64 { return .tr }
    if l < 64 && b < 64 { return .bl }
    if r < 64 && b < 64 { return .br }
    if l <= 9 { return .left }
    if r <= 9 { return .right }
    return t <= 9 ? .maximize : .bottom
  }
  static func translated(_ start: CGRect, _ now: CGRect, _ from: CGPoint, _ to: CGPoint) -> Bool {
    let dx = now.minX - start.minX
    let dy = now.minY - start.minY
    return start.size == now.size && hypot(dx, dy) >= 5 && abs(dx - (to.x - from.x)) < 40
      && abs(dy - (to.y - from.y)) < 40
  }
}
