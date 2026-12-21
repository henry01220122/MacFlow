import CoreGraphics
import Foundation

// One gesture consists of four deliberate horizontal strokes, with three reversals.
struct Shake {
  private var origin: CGPoint?
  private var peak: CGFloat = 0
  private var direction: CGFloat = 0
  private var started = 0.0
  private var turns = 0
  private var distance: CGFloat = 0
  private var fired = false

  mutating func feed(_ p: CGPoint, at time: Double) -> Bool {
    guard !fired else { return false }
    guard let origin, time >= started, time - started <= 0.95,
      abs(p.y - origin.y) <= 72, abs(p.x - origin.x) <= 260
    else {
      self = Shake()
      self.origin = p
      peak = p.x
      started = time
      return false
    }
    let dx = p.x - peak
    if direction == 0 {
      guard abs(dx) >= 44 else { return false }
      direction = dx > 0 ? 1 : -1
    } else if dx * direction < 0 {
      guard abs(dx) >= 44 else { return false }
      direction = -direction
      turns += 1
    }
    peak = p.x
    distance += abs(dx)
    if turns >= 3 && distance >= 205 && time - started >= 0.14 {
      fired = true
      return true
    }
    return false
  }
}
