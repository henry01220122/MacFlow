import Foundation

enum SwitchMode: String, CaseIterable {
  case off, command, option
  var label: String {
    switch self {
    case .off: return "關閉"
    case .command: return "⌘ Tab"
    case .option: return "⌥ Tab"
    }
  }
  var hint: String {
    switch self {
    case .off: return "保留系統快捷鍵。可從這裡或選單列開啟。"
    case .command: return "長按 Tab 或 ← → 連選。↑ 選視窗，↓ 回到 App。⇧Tab 反向。放開 ⌘ 確認。"
    case .option: return "長按 Tab 或 ← → 連選。↑ 選視窗，↓ 回到 App。⇧Tab 反向。放開 ⌥ 確認。"
    }
  }
}

enum SwitchInput: Equatable {
  case cycle(Int)
  case horizontal(Int)
  case enterWindows, leaveWindows
  case released(Int)
  case accept, cancel
  static func key(_ code: Int, shift: Bool, active: Bool) -> Self? {
    if code == 48 { return .cycle(shift ? -1 : 1) }
    guard active else { return nil }
    switch code {
    case 53: return .cancel
    case 36, 76: return .accept
    case 123: return .horizontal(-1)
    case 124: return .horizontal(1)
    case 126: return .enterWindows
    case 125: return .leaveWindows
    default: return nil
    }
  }
}

struct SwitchSelection {
  let apps: [Int32]
  private(set) var index: Int
  private(set) var window: Int?
  var current: Int32 { apps[index] }

  init?(available: [Int32], recent: [Int32], front: Int32?, step: Int) {
    guard !available.isEmpty else { return nil }
    var remaining = Set(available)
    let priority = [front].compactMap { $0 } + recent + available
    let ordered = priority.filter { remaining.remove($0) != nil }
    apps = ordered
    index =
      step < 0 ? ordered.count - 1 : (step > 0 && ordered.first == front ? 1 % ordered.count : 0)
  }
  mutating func move(_ step: Int) {
    index = (index + step % apps.count + apps.count) % apps.count
    window = nil
  }
  mutating func point(at candidate: Int32) {
    guard let i = apps.firstIndex(of: candidate), i != index else { return }
    index = i
    window = nil
  }
  mutating func horizontal(_ delta: Int, count: Int) {
    if window == nil { move(delta) } else { moveWindow(delta, count: count) }
  }
  mutating func enterWindows(count: Int) {
    if window == nil && count > 0 { window = 0 }
  }
  mutating func leaveWindows() { window = nil }

  mutating func moveWindow(_ step: Int, count: Int) {
    guard count > 0 else {
      window = nil
      return
    }
    let start = window ?? (step < 0 ? 0 : -1)
    window = (start + step % count + count) % count
  }
}

// Clock-driven repeat keeps a tap to one step and never replays a backlog after a stall.
struct SwitchRepeat {
  private var deadline: TimeInterval?
  private var input: SwitchInput?
  private var code: Int? {
    switch input {
    case .cycle: return 48
    case .horizontal(let direction): return direction < 0 ? 123 : 124
    default: return nil
    }
  }
  mutating func press(_ action: SwitchInput, now: TimeInterval) -> Bool {
    guard input != action else { return false }
    switch action {
    case .cycle, .horizontal:
      input = action
      deadline = now + 0.36
      return true
    default: return false
    }
  }
  mutating func tick(now: TimeInterval) -> SwitchInput? {
    guard let deadline, now >= deadline else { return nil }
    self.deadline = now + 0.095
    return input
  }
  // If Left is released after the user already pressed Right, keep moving right.
  mutating func release(_ key: Int? = nil) {
    guard key == nil || key == code else { return }
    deadline = nil
    input = nil
  }
}
