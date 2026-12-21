import AppKit
import SwiftUI

private final class SwitchPanel: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
}

final class AppSwitcher: ObservableObject {
  private let preview: WindowPreview
  private let keys = SwitchKeys()
  private var allowSnapshots = false
  private var allowTitles = false
  private var recent: [pid_t] = []
  private var timer: Timer?
  private var click: Any?
  private var local: Any?
  private var capture: Task<Void, Never>?
  private var token = UUID()
  private var startMouse = CGPoint.zero
  private var began = 0.0
  private var held = SwitchMode.off
  private var repeating = SwitchRepeat()
  private var pendingWindowFocus = false
  var report: ((String) -> Void)?
  var stopped: (() -> Void)?
  @Published private(set) var apps: [NSRunningApplication] = []
  @Published private(set) var selection: SwitchSelection?
  @Published private(set) var cards: [Thumb] = []
  @Published private(set) var hint = ""
  var selected: NSRunningApplication? {
    guard let index = selection?.index, apps.indices.contains(index) else { return nil }
    return apps[index]
  }
  var instruction: String {
    held == .off ? "Tab 選 App" : "放開 " + (held == .command ? "⌘" : "⌥") + " 切換"
  }
  private lazy var panel: SwitchPanel = {
    let p = SwitchPanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    p.backgroundColor = .clear
    p.isOpaque = false
    p.hasShadow = true
    p.hidesOnDeactivate = false
    p.level = .popUpMenu
    p.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .fullScreenAuxiliary]
    return p
  }()

  init(_ preview: WindowPreview) {
    self.preview = preview
    keys.deliver = { [weak self] in self?.handle($0) }
    keys.stopped = { [weak self] in
      self?.close()
      self?.stopped?()
      self?.report?("系統已停止切換快捷鍵，已恢復原生 ⌘Tab。")
    }
    let center = NSWorkspace.shared.notificationCenter
    center.addObserver(
      self, selector: #selector(activated(_:)),
      name: NSWorkspace.didActivateApplicationNotification, object: nil)
    for name in [
      NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidSleepNotification,
      NSWorkspace.sessionDidResignActiveNotification,
    ] {
      center.addObserver(self, selector: #selector(cancel), name: name, object: nil)
    }
    if let front = NSWorkspace.shared.frontmostApplication { recent = [front.processIdentifier] }
  }
  deinit { NSWorkspace.shared.notificationCenter.removeObserver(self) }

  @objc private func activated(_ note: Notification) {
    guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
      app.activationPolicy == .regular
    else { return }
    recent.removeAll { $0 == app.processIdentifier }
    recent.insert(app.processIdentifier, at: 0)
    recent = Array(recent.prefix(100))
  }
  @objc private func cancel() { close() }
  func configure(_ mode: SwitchMode, snapshots: Bool, titles: Bool = false) -> String? {
    close()
    allowSnapshots = snapshots
    allowTitles = titles
    return keys.install(mode)
  }

  func open(step: Int = 0) {
    if selection != nil { close() }
    preview.close()
    let candidates = preview.switchable
    let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
    guard
      let choice = SwitchSelection(
        available: candidates.map(\.processIdentifier),
        recent: recent, front: front, step: step),
      let area =
        (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?
        .visibleFrame
    else {
      repeating.release()
      keys.finish()
      report?("目前沒有可切換的 App")
      return
    }
    let byID = Dictionary(uniqueKeysWithValues: candidates.map { ($0.processIdentifier, $0) })
    apps = choice.apps.compactMap { byID[$0] }
    selection = choice
    held = step == 0 ? .off : keys.mode
    if held == .option { keys.beginNavigation() }
    began = ProcessInfo.processInfo.systemUptime
    let width = min(area.width - 24, max(780, min(1060, CGFloat(apps.count) * 82 + 48)))
    let height = min(area.height - 24, 368)
    let frame = CGRect(
      x: area.midX - width / 2, y: area.midY - height / 2, width: width, height: height)
    let host = NSHostingView(rootView: SwitcherView(model: self, size: frame.size))
    panel.contentView = host
    panel.setFrame(frame.integral, display: true)
    panel.alphaValue = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1 : 0
    panel.makeKeyAndOrderFront(nil)
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.11
      panel.animator().alphaValue = 1
    }
    local = NSEvent.addLocalMonitorForEvents(matching: [
      .keyDown, .keyUp, .leftMouseDown, .rightMouseDown,
    ]) {
      [weak self] event in
      guard let self else { return event }
      if event.type == .keyUp {
        self.repeating.release(Int(event.keyCode))
        return event
      }
      if event.window !== self.panel {
        if event.type != .keyDown { self.close() }
        return event
      }
      guard event.type == .keyDown else { return event }
      if let action = SwitchInput.key(
        Int(event.keyCode), shift: event.modifierFlags.contains(.shift), active: true)
      {
        if event.isARepeat { return nil }
        self.handle(action)
        return nil
      }
      self.close()
      return event
    }
    click = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
      [weak self] _ in self?.close()
    }
    let t = Timer(timeInterval: 0.025, repeats: true) { [weak self] _ in self?.poll() }
    RunLoop.main.add(t, forMode: .common)
    timer = t
    load()
  }

  private func poll() {
    guard let selected, !selected.isTerminated else {
      close()
      return
    }
    let elapsed = ProcessInfo.processInfo.systemUptime - began
    guard elapsed < 45 else {
      close()
      return
    }
    if held != .off && !NSEvent.modifierFlags.contains(held == .command ? .command : .option) {
      accept()
      return
    }
    advanceRepeat(now: ProcessInfo.processInfo.systemUptime)
  }

  func advanceRepeat(now: TimeInterval) {
    switch repeating.tick(now: now) {
    case .cycle(let delta): cycle(delta)
    case .horizontal(let delta): horizontal(delta)
    default: break
    }
  }

  private func horizontal(_ delta: Int) {
    pendingWindowFocus = false
    let old = selection?.current
    selection?.horizontal(delta, count: cards.count)
    if old != selection?.current { load() }
  }

  private func cycle(_ delta: Int) {
    let old = selection?.current
    pendingWindowFocus = false
    selection?.move(delta)
    if old != selection?.current { load() }
  }

  func handle(_ action: SwitchInput) {
    switch action {
    case .cycle(let step):
      guard repeating.press(action, now: ProcessInfo.processInfo.systemUptime) else { return }
      guard selection != nil else {
        if keys.mode != .off { open(step: step) }
        return
      }
      if held == .off && keys.mode != .off
        && NSEvent.modifierFlags.contains(keys.mode == .command ? .command : .option)
      {
        held = keys.mode
        if held == .option { keys.beginNavigation() }
      }
      cycle(step)
    case .released(let code): repeating.release(code)
    case .horizontal(let delta):
      guard selection != nil, repeating.press(action, now: ProcessInfo.processInfo.systemUptime)
      else { return }
      horizontal(delta)
    case .enterWindows:
      repeating.release()
      pendingWindowFocus = cards.isEmpty
      selection?.enterWindows(count: cards.count)
    case .leaveWindows:
      repeating.release()
      pendingWindowFocus = false
      selection?.leaveWindows()
    case .cancel: close()
    case .accept: accept()
    }
  }
  func hover(_ pid: pid_t) {
    guard let selection, selection.current != pid else { return }
    let p = NSEvent.mouseLocation
    if hypot(p.x - startMouse.x, p.y - startMouse.y) < 3 { return }
    self.selection?.point(at: pid)
    if self.selection?.current == pid { load() }
  }
  func chooseApp(_ pid: pid_t) {
    guard selection?.apps.contains(pid) == true else { return }
    selection?.point(at: pid)
    accept(appOnly: true)
  }
  private func load() {
    pendingWindowFocus = false
    capture?.cancel()
    token = UUID()
    startMouse = NSEvent.mouseLocation
    cards = []
    hint = "正在取得視窗…"
    guard let app = selected else { return }
    guard allowSnapshots || allowTitles else {
      hint = "目前只顯示 App 圖示。啟用縮圖並允許螢幕錄影即可預覽。"
      return
    }
    let id = token
    let pid = app.processIdentifier
    let cache = preview.recent
    let pictures = allowSnapshots
    capture = Task { @MainActor [weak self] in
      do {
        try await Task.sleep(nanoseconds: 130_000_000)
        guard !app.isTerminated, self?.token == id,
          self?.preview.permits(app) == true,
          !pictures || CGPreflightScreenCaptureAccess()
        else {
          if self?.token == id { self?.hint = "無法預覽，請檢查螢幕錄影權限" }
          return
        }
        let result: [Thumb]
        if pictures {
          result = try await WindowSnapshots.take(app, recent: cache)
        } else {
          result = await WindowSnapshots.titles(app)
        }
        guard let self, self.token == id, !Task.isCancelled,
          self.selected?.processIdentifier == pid,
          !app.isTerminated
        else { return }
        self.cards = result
        if self.pendingWindowFocus {
          self.selection?.enterWindows(count: result.count)
          self.pendingWindowFocus = false
        }
        if !pictures {
          self.hint = "允許螢幕錄影後即可查看視窗縮圖"
          self.report?("未擷取畫面，可用名稱選取隱藏或最小化的視窗")
          return
        }
        self.hint = "找不到可預覽的視窗"
        self.report?("切換列已取得 \(result.compactMap(\.image).count) / \(result.count) 張縮圖")
      } catch {
        guard !Task.isCancelled, self?.token == id else { return }
        self?.hint = "無法擷取，請檢查螢幕錄影權限"
      }
    }
  }
  func accept(card: Thumb? = nil, appOnly: Bool = false) {
    guard let app = selected, !app.isTerminated else {
      close()
      return
    }
    if let card, !cards.contains(where: { $0.id == card.id }) { return }
    let chosen = card ?? selection?.window.flatMap { cards.indices.contains($0) ? cards[$0] : nil }
    close()
    preview.switchWindow(app, appOnly ? nil : chosen)
  }
  #if SWITCH_TEST
    func showFixtures(_ fixtures: [Thumb]) {
      capture?.cancel()
      token = UUID()
      cards = fixtures
    }
  #endif

  func close() {
    repeating.release()
    pendingWindowFocus = false
    keys.finish()
    token = UUID()
    capture?.cancel()
    capture = nil
    timer?.invalidate()
    timer = nil
    if let click {
      NSEvent.removeMonitor(click)
      self.click = nil
    }
    if let local {
      NSEvent.removeMonitor(local)
      self.local = nil
    }
    guard selection != nil else { return }
    panel.orderOut(nil)
    panel.contentView = nil
    selection = nil
    cards = []
    apps = []
    held = .off
  }
}
