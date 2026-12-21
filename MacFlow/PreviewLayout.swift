import CoreGraphics
import Foundation

struct PreviewLayout {
  enum Side { case bottom, left, right, manual }
  let frame: CGRect
  let columns: Int
  let cardWidth: CGFloat
  let side: Side

  init(area: CGRect, anchor: CGRect?, count: Int) {
    let margin: CGFloat = 12
    let safe = area.insetBy(dx: margin, dy: margin)
    let capacity = max(1, min(4, Int((safe.width - 20) / 216)))
    columns = max(1, min(count, capacity))
    cardWidth = min(254, ((safe.width - 20) / CGFloat(columns)).rounded(.down) - 10)
    let w = CGFloat(columns) * (cardWidth + 10) + 20
    let h = min(safe.height, cardWidth * 0.60 + 98)
    var x = safe.midX - w / 2
    var y = safe.midY - h / 2
    if let anchor {
      let bottom = abs(area.minY - anchor.midY)
      let left = abs(area.minX - anchor.midX)
      let right = abs(area.maxX - anchor.midX)
      if bottom <= min(left, right) {
        side = .bottom
        x = anchor.midX - w / 2
        y = anchor.maxY + 8
      } else {
        side = left < right ? .left : .right
        x = left < right ? anchor.maxX + 8 : anchor.minX - w - 8
        y = anchor.midY - h / 2
      }
    } else {
      side = .manual
    }
    frame = CGRect(x: x.rounded(), y: y.rounded(), width: w, height: h.rounded(.up)).fitted(
      to: safe)
  }

  static func eligible(pid: Int32, owner: Int32?, layer: Int, onScreen: Bool, frame: CGRect) -> Bool
  {
    owner == pid && onScreen && layer == 0 && frame.width >= 64 && frame.height >= 48
  }

  static func match(title: String, frame: CGRect, candidates: [(String, CGRect)]) -> Int? {
    let geometric = candidates.indices.filter { index in
      let r = candidates[index].1
      return abs(frame.minX - r.minX) <= 3 && abs(frame.minY - r.minY) <= 3
        && abs(frame.width - r.width) <= 3 && abs(frame.height - r.height) <= 3
    }
    let named = candidates.indices.filter { !title.isEmpty && candidates[$0].0 == title }
    let both = geometric.filter(named.contains)
    if both.count == 1 { return both.first }
    if named.count == 1 { return named.first }
    if geometric.count == 1, let i = geometric.first, title.isEmpty || candidates[i].0.isEmpty {
      return i
    }
    return nil
  }
}

struct Dwell {
  var pid: Int32?
  var since = 0.0
  mutating func ready(_ next: Int32?, now: Double) -> Bool {
    if next != pid {
      pid = next
      since = now
    }
    return pid != nil && now - since >= 0.30
  }
}

enum DockIdentity {
  static func match(url: URL?, title: String?, records: [(URL?, String?)]) -> Int? {
    let matches: [Int]
    if let url {
      guard url.isFileURL else { return nil }
      let path = url.standardizedFileURL.path
      matches = records.indices.filter { records[$0].0?.standardizedFileURL.path == path }
    } else {
      guard let title, !title.isEmpty else { return nil }
      matches = records.indices.filter {
        let name = records[$0].1
        let file = records[$0].0?.lastPathComponent
        return title == name || title == file
          || (file?.hasSuffix(".app") == true && title + ".app" == file)
      }
    }
    return matches.count == 1 ? matches[0] : nil
  }
}

// Window metadata only. An off-screen SCWindow alone is not evidence of minimization.
struct PreviewPlan {
  struct Surface {
    let title: String
    let frame: CGRect
    let onScreen: Bool
  }
  struct Target {
    let title: String
    let frame: CGRect
    let minimized: Bool
  }
  struct Entry: Equatable {
    let surface: Int?
    let target: Int?
  }

  // Keep visible windows first. Ambiguous or missing screen surfaces must never
  // pin the wrong thumbnail to a window. AX-only cards can still be selected.
  static func entries(surfaces: [Surface], targets: [Target], hidden: Bool) -> [Entry] {
    var entries = [Entry]()
    var used = Set<Int>()
    let metadata = targets.map { ($0.title, $0.frame) }
    let candidates = surfaces.map {
      PreviewLayout.match(title: $0.title, frame: $0.frame, candidates: metadata)
    }
    let counts = Dictionary(grouping: candidates.compactMap { $0 }, by: { $0 })
    for i in surfaces.indices {
      let s = surfaces[i]
      let index = candidates[i].flatMap { counts[$0]?.count == 1 ? $0 : nil }
      if let index {
        guard s.onScreen || hidden || targets[index].minimized else { continue }
        used.insert(index)
      } else if !s.onScreen && !(hidden && targets.isEmpty && !s.title.isEmpty) {
        continue
      }
      entries.append(Entry(surface: i, target: index))
    }
    for i in targets.indices where !used.contains(i) && (hidden || targets[i].minimized) {
      entries.append(Entry(surface: nil, target: i))
    }
    let ranked = entries.enumerated().sorted { lhs, rhs in
      let l = lhs.element.target.map { targets[$0].minimized } ?? false
      let r = rhs.element.target.map { targets[$0].minimized } ?? false
      return l == r ? lhs.offset < rhs.offset : !l
    }
    return ranked.prefix(16).map(\.element)
  }

  // On a quick modifier release there may be no thumbnails yet. Never open
  // every minimized document when only an application was selected.
  static func defaultRestore(minimized: [Bool], preferred: Int?) -> Int? {
    guard !minimized.isEmpty, minimized.allSatisfy({ $0 }) else { return nil }
    if let preferred, minimized.indices.contains(preferred) { return preferred }
    return minimized.indices.first
  }
}
