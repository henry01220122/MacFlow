import CoreGraphics
import Foundation

enum Action: String, CaseIterable, Codable, Identifiable {
  case left = "左半"
  case right = "右半"
  case top = "上半"
  case bottom = "下半"
  case tl = "左上"
  case tr = "右上"
  case bl = "左下"
  case br = "右下"
  case first = "左三分之一"
  case middle = "中三分之一"
  case last = "右三分之一"
  case wideL = "左三分之二"
  case wideR = "右三分之二"
  case maximize = "最大化"
  case center = "置中"
  case restore = "還原"
  case previous = "上一個顯示器"
  case next = "下一個顯示器"
  case all = "隱藏全部視窗"
  case others = "隱藏其他視窗"
  var id: String { rawValue }

  // AX coordinates use points from the upper left. Round shared edges together.
  var unit: CGRect? {
    let third: CGFloat = 1.0 / 3
    switch self {
    case .left: return CGRect(x: 0, y: 0, width: 0.5, height: 1)
    case .right: return CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
    case .top: return CGRect(x: 0, y: 0, width: 1, height: 0.5)
    case .bottom: return CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
    case .tl, .tr, .bl, .br:
      return CGRect(
        x: self == .tr || self == .br ? 0.5 : 0,
        y: self == .bl || self == .br ? 0.5 : 0, width: 0.5, height: 0.5)
    case .first, .middle, .last:
      return CGRect(
        x: self == .first ? 0 : (self == .middle ? third : 2 * third), y: 0, width: third, height: 1
      )
    case .wideL, .wideR:
      return CGRect(x: self == .wideL ? 0 : third, y: 0, width: 2 * third, height: 1)
    case .maximize: return CGRect(x: 0, y: 0, width: 1, height: 1)
    default: return nil
    }
  }

  func target(_ old: CGRect, in area: CGRect) -> CGRect? {
    if self == .center {
      return CGRect(
        x: (area.midX - old.width / 2).rounded(), y: (area.midY - old.height / 2).rounded(),
        width: old.width, height: old.height
      ).fitted(to: area)
    }
    return unit?.expanded(in: area)
  }
}

extension CGRect {
  func flipped(_ reference: CGFloat) -> CGRect {
    CGRect(x: minX, y: reference - maxY, width: width, height: height)
  }
  func relative(to area: CGRect) -> CGRect {
    CGRect(
      x: (minX - area.minX) / area.width, y: (minY - area.minY) / area.height,
      width: width / area.width, height: height / area.height)
  }
  func expanded(in area: CGRect) -> CGRect {
    let x = (minX * area.width).rounded()
    let y = (minY * area.height).rounded()
    return CGRect(
      x: area.minX + x, y: area.minY + y, width: (maxX * area.width).rounded() - x,
      height: (maxY * area.height).rounded() - y
    ).fitted(to: area)
  }
  func fitted(to area: CGRect) -> CGRect {
    let w = min(width, area.width)
    let h = min(height, area.height)
    return CGRect(
      x: max(area.minX, min(minX, area.maxX - w)), y: max(area.minY, min(minY, area.maxY - h)),
      width: w, height: h)
  }
  func overlap(_ other: CGRect) -> CGFloat {
    let i = intersection(other)
    return i.width * i.height
  }
}

struct Display: Identifiable {
  let id: String
  let name: String
  let area: CGRect
  let bounds: CGRect
  static func best(_ frame: CGRect, in screens: [Display]) -> Display? {
    screens.max { $0.bounds.overlap(frame) < $1.bounds.overlap(frame) }
  }
}

struct Placement: Codable {
  let display: String
  let fraction: CGRect
  init(_ frame: CGRect, on screen: Display) {
    display = screen.id
    fraction = frame.relative(to: screen.area)
  }
  func resolve(_ screens: [Display]) -> CGRect? {
    guard let target = screens.first(where: { $0.id == display }) ?? screens.first else {
      return nil
    }
    return fraction.expanded(in: target.area)
  }
}

// Avoid sending competing AX animation requests in the same turn of the run loop.
struct PlacementPlan {
  enum Step: Equatable { case position, size, done, failed }
  private var last: Step?
  private var writes = 0
  private var started: TimeInterval = 0
  private var changed: TimeInterval = 0
  private var observed: CGRect?

  // AX can report intermediate frames for both origin and size while animating
  // a single write. Polling must not consume the five write attempts.
  private static let minimumInterval: TimeInterval = 0.34

  mutating func didWrite(at now: TimeInterval) {
    started = now
    changed = now
    observed = nil
  }

  func pollDelay(at now: TimeInterval) -> TimeInterval {
    max(0.06, Self.minimumInterval - (now - started))
  }

  mutating func waiting(current: CGRect, target: CGRect, at now: TimeInterval) -> Bool {
    guard let last, current != target, now - started < 0.95 else { return false }
    // AppKit may publish the final AX position immediately while the window
    // server still draws an intermediate frame. Do not interrupt it with size.
    guard now - started >= Self.minimumInterval else { return true }
    if last == .position ? current.origin == target.origin : current.size == target.size {
      return false
    }
    if observed != current {
      observed = current
      changed = now
    }
    // Stop waiting for a constrained size or position once it stays still.
    return now - changed < 0.16
  }

  mutating func next(current: CGRect, target: CGRect) -> Step {
    if current == target { return .done }
    guard writes < 5 else { return .failed }
    let step: Step
    if current.size == target.size {
      step = .position
    } else if current.origin == target.origin {
      step = .size
    } else if let last {
      step = last == .position ? .size : .position
    } else {
      // Shrink first if the existing frame would not fit at the destination.
      step = current.width > target.width || current.height > target.height ? .size : .position
    }
    writes += 1
    last = step
    return step
  }
}
