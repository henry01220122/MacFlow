import ServiceManagement
import SwiftUI

final class Model: ObservableObject {
  let windows = Windows()
  private let hotkeys = HotKeys()
  private lazy var drag = Drag(windows)
  private let prefs = UserDefaults.standard
  private var keyMonitor: Any?
  lazy var previews = WindowPreview(windows)
  @Published var previewsOn = UserDefaults.standard.bool(forKey: "previewsOn") {
    didSet {
      prefs.set(previewsOn, forKey: "previewsOn")
      refresh()
    }
  }
  @Published var captureAllowed = false
  lazy var switcher = AppSwitcher(previews)
  @Published private(set) var shortcutMode = SwitchMode.off
  @Published private(set) var switchStatus = ""
  func selectMode(_ mode: SwitchMode) {
    shortcutMode = mode
    configurePreview()
  }
  func openSwitcher() {
    guard canSwitch else { return }
    switcher.open()
  }

  func openAccessSettings() {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    {
      NSWorkspace.shared.open(url)
    }
  }

  private static func otherVersionRunning() -> Bool {
    let ids = ["tw.local.MacFlow", "tw.local.MacFlow.Lab",
               "tw.local.MacFlow.Debug", "tw.local.MacFlow.Release"]
    return ids.contains { id in
      NSRunningApplication.runningApplications(withBundleIdentifier: id).contains {
        $0.processIdentifier != getpid() && !$0.isTerminated
      }
    }
  }
  @Published private(set) var otherVersionOpen = Model.otherVersionRunning()
  var canSwitch: Bool { !paused && !otherVersionOpen && recording == nil }
  var previewActive: Bool { previewsOn && captureAllowed && canSwitch }
  var previewApps: [NSRunningApplication] { previews.apps }
  func requestPreview() {
    previewsOn = true
    captureAllowed = CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess()
    refresh()
    if captureAllowed {
      message = "已開啟視窗縮圖"
    } else {
      message = "請在系統設定允許 MacFlow 擷取螢幕，必要時重新啟動 MacFlow"
    }
  }
  func openCaptureSettings() {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    {
      NSWorkspace.shared.open(url)
    }
  }
  @Published var trusted = AXIsProcessTrusted()
  @Published var paused = false { didSet { refresh() } }
  @Published var edges = !UserDefaults.standard.bool(forKey: "noEdges") {
    didSet {
      prefs.set(!edges, forKey: "noEdges")
      refresh()
    }
  }
  @Published var shakeEnabled = UserDefaults.standard.bool(forKey: "shakeEnabled") {
    didSet {
      prefs.set(shakeEnabled, forKey: "shakeEnabled")
      refresh()
    }
  }
  @Published var palette = !UserDefaults.standard.bool(forKey: "noPalette") {
    didSet {
      prefs.set(!palette, forKey: "noPalette")
      refresh()
    }
  }
  @Published var login = SMAppService.mainApp.status == .enabled
  @Published var message = "縮圖預設關閉，視窗管理不需要螢幕錄影權限。"
  @Published var shortcuts: [String: Shortcut]
  @Published var profiles: [Profile]
  @Published var conflicts = Set<Action>()
  @Published var recording: Action?
  @Published var displays = Display.current
  var active: Bool { trusted && !paused && !otherVersionOpen && recording == nil }
  var statusChanged: (() -> Void)?
  init() {
    let d = UserDefaults.standard
    shortcuts =
      (try? JSONDecoder().decode(
        [String: Shortcut].self, from: d.data(forKey: "shortcuts") ?? Data())) ?? Shortcut.defaults
    profiles =
      (try? JSONDecoder().decode([Profile].self, from: d.data(forKey: "profiles") ?? Data())) ?? []
    shortcutMode = SwitchMode(rawValue: d.string(forKey: "switchMode") ?? "") ?? .off
    if previewsOn { message = "可從選單列或快捷鍵開啟切換列。" }
    captureAllowed = previewsOn && CGPreflightScreenCaptureAccess()
    previews.report = { [weak self] text in self?.message = text }
    previews.beforeShow = { [weak self] in self?.switcher.close() }
    switcher.report = { [weak self] text in self?.message = text }
    switcher.stopped = { [weak self] in self?.selectMode(.off) }
    hotkeys.fire = { [weak self] a in self?.run(a) }
    windows.incomplete = { [weak self] in self?.message = "部分視窗受 App 或系統限制，無法精確符合布局" }
    drag.report = { [weak self] msg in self?.message = msg }
    refresh()
  }
  private func configurePreview() {
    previews.configure(enabled: previewActive)
    let available = canSwitch
    let failure = switcher.configure(
      available ? shortcutMode : .off, snapshots: previewActive,
      titles: previewsOn && trusted && canSwitch)
    if let failure {
      shortcutMode = .off
      switchStatus = failure
    } else if otherVersionOpen {
      switchStatus = "另一版 MacFlow 正在執行。結束該版本後會自動恢復。"
    } else if !canSwitch {
      switchStatus = "暫停或錄製快捷鍵時不會接手切換。"
    } else {
      switchStatus = shortcutMode.hint
    }
    prefs.set(shortcutMode.rawValue, forKey: "switchMode")
  }
  func refresh() {
    windows.cancelMoves()
    drag.shakeEnabled = shakeEnabled
    drag.edges = edges
    drag.palette = palette
    configurePreview()
    drag.listen(active)
    conflicts = hotkeys.register(active ? shortcuts : [:])
    statusChanged?()
  }
  func check() {
    let other = Self.otherVersionRunning()
    if otherVersionOpen != other {
      otherVersionOpen = other
      refresh()
    }
    let canCapture = previewsOn && CGPreflightScreenCaptureAccess()
    if captureAllowed != canCapture {
      captureAllowed = canCapture
      message = canCapture ? "已開啟視窗縮圖" : "未啟用視窗縮圖"
      refresh()
    }
    let now = AXIsProcessTrusted()
    if trusted != now {
      trusted = now
      refresh()
    }
    let on = SMAppService.mainApp.status == .enabled
    if on != login { login = on }
  }
  func authorize() {
    let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
    _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    openAccessSettings()
  }
  func setLogin(_ on: Bool) {
    do {
      if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
      check()
      if SMAppService.mainApp.status == .requiresApproval {
        SMAppService.openSystemSettingsLoginItems()
      }
    } catch { message = "無法更新登入項目 · \(error.localizedDescription)" }
  }
  func run(_ a: Action) {
    guard active else { return }
    message = windows.apply(a)
  }
  func store(_ a: Action, _ shortcut: Shortcut?) {
    if let s = shortcut, s.enabled, s.key == 48,
      ["⌘⇥", "⇧⌘⇥", "⌥⇥", "⌥⇧⇥"].contains(s.label)
    {
      message = "此快捷鍵保留給 App 切換列，請換一組。"
      return
    }
    if let s = shortcut, s.enabled,
      let duplicate = shortcuts.first(where: {
        $0.key != a.id && $0.value.enabled && $0.value.flags == s.flags && $0.value.key == s.key
      })
    {
      message = "\(s.label) 已用於「\(duplicate.key)」"
      return
    }
    shortcuts[a.id] = shortcut
    prefs.set(try? JSONEncoder().encode(shortcuts), forKey: "shortcuts")
    refresh()
    message = conflicts.contains(a) ? "系統無法註冊此組合，請換一組快捷鍵" : "已更新「\(a.id)」快捷鍵"
  }
  func stopRecording() {
    guard recording != nil else { return }
    if let keyMonitor {
      NSEvent.removeMonitor(keyMonitor)
      self.keyMonitor = nil
    }
    recording = nil
    message = "已結束錄製"
    refresh()
  }
  func record(_ a: Action) {
    let was = recording
    stopRecording()
    guard was != a else { return }
    recording = a
    refresh()
    message = "請搭配 ⌃、⌥ 或 ⌘ 按下按鍵，按 Esc 取消"
    keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      guard let self else { return event }
      if event.keyCode == 53 {
        self.stopRecording()
        return nil
      }
      guard let s = Shortcut.parse(event) else {
        NSSound.beep()
        return nil
      }
      self.stopRecording()
      self.store(a, s)
      return nil
    }
  }
  func save(_ name: String) -> Bool {
    let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard active, !clean.isEmpty else { return false }
    guard !profiles.contains(where: { $0.name == clean }) else {
      message = "已有相同名稱的情境"
      return false
    }
    guard let p = windows.capture(clean) else {
      message = "找不到可記錄的視窗"
      return false
    }
    profiles.append(p)
    persist()
    message = "已儲存 \(p.entries.count) 個視窗"
    return true
  }
  func recall(_ p: Profile) {
    if active { message = windows.recall(p) }
  }
  func remove(_ p: Profile) {
    windows.forget(p)
    profiles.removeAll { $0.id == p.id }
    persist()
    message = "已刪除「\(p.name)」"
  }
  private func persist() { prefs.set(try? JSONEncoder().encode(profiles), forKey: "profiles") }
}
