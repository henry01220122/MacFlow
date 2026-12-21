import AppKit
import ApplicationServices
import CryptoKit

extension Display {
  static var reference: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }
  static var current: [Display] {
    let h = reference
    return NSScreen.screens.compactMap { screen in
      guard
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
      else { return nil }
      let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value).takeRetainedValue()
      return Display(
        id: CFUUIDCreateString(nil, uuid) as String, name: screen.localizedName,
        area: screen.visibleFrame.flipped(h), bounds: screen.frame.flipped(h))
    }
  }
}

extension AXUIElement {
  func get(_ key: String) -> CFTypeRef? {
    var result: CFTypeRef?
    guard AXUIElementCopyAttributeValue(self, key as CFString, &result) == .success else {
      return nil
    }
    return result
  }
  func writable(_ key: String) -> Bool {
    var flag = DarwinBoolean(false)
    return AXUIElementIsAttributeSettable(self, key as CFString, &flag) == .success
      && flag.boolValue
  }
  func set(_ key: String, _ value: CFTypeRef) -> Bool {
    AXUIElementSetAttributeValue(self, key as CFString, value) == .success
  }
  func element(_ key: String) -> AXUIElement? {
    guard let v = get(key), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
    return (v as! AXUIElement)
  }
  func read<T>(_ key: String, type: AXValueType, into value: inout T) -> Bool {
    guard let v = get(key), CFGetTypeID(v) == AXValueGetTypeID() else { return false }
    return withUnsafeMutablePointer(to: &value) { AXValueGetValue(v as! AXValue, type, $0) }
  }
}

struct ManagedWindow {
  let ax: AXUIElement
  let pid: pid_t
  init?(_ ax: AXUIElement) {
    var process: pid_t = 0
    guard AXUIElementGetPid(ax, &process) == .success, process != getpid(),
      ax.get(kAXSubroleAttribute) as? String == kAXStandardWindowSubrole,
      ax.get("AXFullScreen") as? Bool != true
    else { return nil }
    self.ax = ax
    self.pid = process
  }
  var frame: CGRect? {
    var p = CGPoint.zero
    var s = CGSize.zero
    guard ax.read(kAXPositionAttribute, type: .cgPoint, into: &p),
      ax.read(kAXSizeAttribute, type: .cgSize, into: &s), s.width > 0, s.height > 0
    else { return nil }
    return CGRect(origin: p, size: s)
  }
  var minimized: Bool? { ax.get(kAXMinimizedAttribute) as? Bool }
  var movable: Bool { ax.writable(kAXPositionAttribute) && ax.writable(kAXSizeAttribute) }
  func minimize(_ flag: Bool) -> Bool {
    ax.writable(kAXMinimizedAttribute)
      && ax.set(kAXMinimizedAttribute, flag ? kCFBooleanTrue : kCFBooleanFalse)
  }
  func perform(_ step: PlacementPlan.Step, target: CGRect) -> Bool {
    guard movable, minimized == false, ax.get("AXFullScreen") as? Bool != true else { return false }
    switch step {
    case .position:
      var point = target.origin
      guard let value = AXValueCreate(.cgPoint, &point) else { return false }
      return ax.set(kAXPositionAttribute, value)
    case .size:
      var size = target.size
      guard let value = AXValueCreate(.cgSize, &size) else { return false }
      return ax.set(kAXSizeAttribute, value)
    case .done: return true
    case .failed: return false
    }
  }
  var fingerprint: String {
    let title = ax.get(kAXTitleAttribute) as? String ?? ""
    let app = NSRunningApplication(processIdentifier: pid)
    let key =
      "\(pid)|\(app?.launchDate?.timeIntervalSince1970 ?? 0)|\(app?.bundleIdentifier ?? "")|\(title)"
    return Data(SHA256.hash(data: Data(key.utf8))).base64EncodedString()
  }
}

struct Profile: Codable, Identifiable {
  struct Entry: Codable {
    let id: UUID
    let fingerprint: String
    let place: Placement
  }
  let id: UUID
  let name: String
  let entries: [Entry]
}

final class Windows {
  private var originals: [(ManagedWindow, Placement)] = []
  private var batches: [Action: [ManagedWindow]] = [:]
  private var live: [UUID: ManagedWindow] = [:]
  #if DEBUG || SWITCH_TEST
    var demoOnly = false
  #else
    let demoOnly = false
  #endif

  func includes(_ app: NSRunningApplication) -> Bool {
    #if DEBUG || SWITCH_TEST
      if demoOnly { return app.bundleIdentifier == "tw.local.MacFlow.Sample" }
    #endif
    return true
  }
  private var pending: [AXUIElement: UUID] = [:]
  #if DEBUG
    var tracePlacement: ((String) -> Void)?
  #endif
  var incomplete: (() -> Void)?
  func cancelMoves() { pending.removeAll() }
  func cancelMove(_ w: ManagedWindow) { pending[w.ax] = nil }

  private func place(_ w: ManagedWindow, at target: CGRect, afterDrag: Bool = false) -> Bool {
    cancelMove(w)
    guard w.movable else { return false }
    let ticket = UUID()
    pending[w.ax] = ticket
    if afterDrag {
      // Let the app finish its own window tracking loop before the first AX write.
      schedule(w, target, ticket, PlacementPlan(), delay: 0.09)
      return true
    }
    return advance(w, target, ticket, PlacementPlan())
  }
  private func schedule(
    _ w: ManagedWindow, _ target: CGRect, _ ticket: UUID,
    _ plan: PlacementPlan, delay: TimeInterval
  ) {
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
      guard let self, self.pending[w.ax] == ticket else { return }
      guard NSEvent.pressedMouseButtons & 1 == 0 else {
        self.cancelMove(w)
        return
      }
      if !self.advance(w, target, ticket, plan) { self.incomplete?() }
    }
  }
  private func advance(
    _ w: ManagedWindow, _ target: CGRect, _ ticket: UUID,
    _ plan: PlacementPlan
  ) -> Bool {
    guard let current = w.frame else {
      cancelMove(w)
      return false
    }
    var nextPlan = plan
    #if DEBUG
      tracePlacement?("\(ProcessInfo.processInfo.systemUptime) read \(current)")
    #endif
    let now = ProcessInfo.processInfo.systemUptime
    if nextPlan.waiting(current: current, target: target, at: now) {
      schedule(w, target, ticket, nextPlan, delay: nextPlan.pollDelay(at: now))
      return true
    }
    let step = nextPlan.next(current: current, target: target)
    #if DEBUG
      tracePlacement?("\(ProcessInfo.processInfo.systemUptime) \(step) \(target)")
    #endif
    if step == .done {
      cancelMove(w)
      return true
    }
    guard step != .failed, w.perform(step, target: target) else {
      cancelMove(w)
      return false
    }
    nextPlan.didWrite(at: ProcessInfo.processInfo.systemUptime)
    schedule(w, target, ticket, nextPlan, delay: 0.04)
    return true
  }
  func allowed(_ app: NSRunningApplication) -> Bool {
    app.processIdentifier != getpid() && !app.isHidden && app.activationPolicy == .regular
      && includes(app)
  }
  func root(_ app: NSRunningApplication) -> AXUIElement {
    let element = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(element, 0.18)
    return element
  }
  func underPointer(_ point: CGPoint) -> ManagedWindow? {
    var hit: AXUIElement?
    guard
      AXUIElementCopyElementAtPosition(
        AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit) == .success,
      let hit
    else { return focused() }
    var pid: pid_t = 0
    guard AXUIElementGetPid(hit, &pid) == .success,
      let app = NSRunningApplication(processIdentifier: pid), allowed(app)
    else { return nil }
    let ax = hit.element(kAXWindowAttribute) ?? hit
    return ManagedWindow(ax)
  }
  func focused() -> ManagedWindow? {
    guard let app = NSWorkspace.shared.frontmostApplication, allowed(app),
      let ax = root(app).element(kAXFocusedWindowAttribute),
      let w = ManagedWindow(ax), w.minimized == false
    else { return nil }
    return w
  }
  func visible() -> [ManagedWindow] {
    NSWorkspace.shared.runningApplications.filter(allowed).flatMap { app -> [ManagedWindow] in
      let list = root(app).get(kAXWindowsAttribute) as? [AXUIElement] ?? []
      return list.compactMap(ManagedWindow.init).filter { $0.minimized == false }
    }
  }
  func hasBatch(_ a: Action) -> Bool { !(batches[a] ?? []).isEmpty }
  func toggle(_ a: Action) -> String {
    cancelMoves()
    if let list = batches[a], !list.isEmpty {
      var pending: [ManagedWindow] = []
      var count = 0
      for w in list where w.minimized == true {
        if w.minimize(false) { count += 1 } else { pending.append(w) }
      }
      batches[a] = pending
      return "已要求還原 \(count) 個視窗，待重試 \(pending.count) 個"
    }
    let keep = a == .others ? focused() : nil
    if a == .others && keep == nil { return "找不到要保留的前景視窗" }
    let list = visible().filter { w in
      if let keep, CFEqual(w.ax, keep.ax) { return false }
      return w.minimize(true)
    }
    batches[a] = list
    return "已要求最小化 \(list.count) 個視窗"
  }
  func remember(_ w: ManagedWindow, _ frame: CGRect, _ screens: [Display]) {
    guard !originals.contains(where: { CFEqual($0.0.ax, w.ax) }),
      let d = Display.best(frame, in: screens)
    else { return }
    if originals.count >= 128 { originals.removeFirst() }
    originals.append((w, Placement(frame, on: d)))
  }

  func apply(
    _ a: Action, window: ManagedWindow? = nil, start: CGRect? = nil, display: Display? = nil
  ) -> String {
    if a == .all || a == .others { return toggle(a) }
    let screens = Display.current
    guard let w = window ?? focused(), let f = w.frame,
      let d = display ?? Display.best(f, in: screens)
    else { return "請先選取可操作的前景視窗" }
    var target = a.target(f, in: d.area)
    if a == .restore {
      target = originals.first { CFEqual($0.0.ax, w.ax) }?.1.resolve(screens)
    } else if a == .next || a == .previous {
      guard screens.count > 1, let index = screens.firstIndex(where: { $0.id == d.id }) else {
        return "目前只有一部顯示器"
      }
      let next = (index + (a == .next ? 1 : -1) + screens.count) % screens.count
      target = f.relative(to: d.area).expanded(in: screens[next].area)
    }
    guard let target else { return "沒有可還原的位置" }
    guard place(w, at: target, afterDrag: start != nil) else { return "視窗不支援移動或調整大小" }
    if a == .restore {
      originals.removeAll { CFEqual($0.0.ax, w.ax) }
    } else {
      remember(w, start ?? f, screens)
    }
    return "已送出布局要求 · 「\(a.rawValue)」"
  }

  func capture(_ name: String) -> Profile? {
    let screens = Display.current
    let entries = visible().compactMap { w -> Profile.Entry? in
      guard w.movable, let f = w.frame, let d = Display.best(f, in: screens) else { return nil }
      let id = UUID()
      live[id] = w
      return Profile.Entry(id: id, fingerprint: w.fingerprint, place: Placement(f, on: d))
    }
    return entries.isEmpty ? nil : Profile(id: UUID(), name: name, entries: entries)
  }
  func forget(_ p: Profile) { for e in p.entries { live[e.id] = nil } }
  func recall(_ p: Profile) -> String {
    let screens = Display.current
    var available = visible()
    let grouped = Dictionary(grouping: p.entries, by: \.fingerprint)
    var count = 0
    for e in p.entries {
      guard let target = e.place.resolve(screens) else { continue }
      let index: Int?
      if let ref = live[e.id] {
        index = available.firstIndex { CFEqual(ref.ax, $0.ax) }
      } else {
        let matches = available.indices.filter { available[$0].fingerprint == e.fingerprint }
        index = grouped[e.fingerprint]?.count == 1 && matches.count == 1 ? matches.first : nil
      }
      guard let index else { continue }
      let w = available.remove(at: index)
      if let f = w.frame, place(w, at: target) {
        remember(w, f, screens)
        live[e.id] = w
        count += 1
      }
    }
    return "「\(p.name)」已送出 \(count) / \(p.entries.count) 個視窗的定位要求"
  }
}
