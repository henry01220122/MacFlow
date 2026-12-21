import AppKit
import ScreenCaptureKit
import SwiftUI

// Switching is independent of tiling: a hidden or minimized AXDialog may be a regular
// document on macOS 27. Never widen the set of windows eligible for tiling.
struct SwitchTarget {
  let ax: AXUIElement
  let info: PreviewPlan.Target

  static func list(_ app: NSRunningApplication) -> [SwitchTarget] {
    guard AXIsProcessTrusted(), !app.isTerminated else { return [] }
    let root = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(root, 0.15)
    let items = root.get(kAXWindowsAttribute) as? [AXUIElement] ?? []
    var result = [SwitchTarget]()
    for ax in items.prefix(128) {
      guard !Task.isCancelled else { break }
      var pid: pid_t = 0
      guard AXUIElementGetPid(ax, &pid) == .success, pid == app.processIdentifier,
        ax.get(kAXRoleAttribute) as? String == kAXWindowRole,
        let mini = ax.get(kAXMinimizedAttribute) as? Bool
      else { continue }
      let sub = ax.get(kAXSubroleAttribute) as? String
      guard sub == kAXStandardWindowSubrole || ((mini || app.isHidden) && sub == kAXDialogSubrole)
      else { continue }
      var origin = CGPoint.zero
      var size = CGSize.zero
      _ = ax.read(kAXPositionAttribute, type: .cgPoint, into: &origin)
      _ = ax.read(kAXSizeAttribute, type: .cgSize, into: &size)
      let title = ax.get(kAXTitleAttribute) as? String ?? ""
      let info = PreviewPlan.Target(
        title: title, frame: CGRect(origin: origin, size: size), minimized: mini)
      result.append(SwitchTarget(ax: ax, info: info))
    }
    return result
  }
}

// Only retain successful previews the user actually requested. Never sample
// applications on hide/minimize notifications, and never write pixels to disk.
final class RecentPictures {
  private struct Entry {
    let target: AXUIElement
    let title: String
    let pid: pid_t
    let image: CGImage
    let expires: TimeInterval
  }
  private var entries = [Entry]()
  private var expiry: Timer?
  func clear(pid: pid_t? = nil) {
    if let pid { entries.removeAll { $0.pid == pid } } else { entries.removeAll() }
    if entries.isEmpty {
      expiry?.invalidate()
      expiry = nil
    }
  }
  private func prune() {
    let now = ProcessInfo.processInfo.systemUptime
    entries.removeAll { $0.expires <= now }
    expiry?.invalidate()
    expiry = nil
    if let next = entries.first {
      expiry = Timer.scheduledTimer(withTimeInterval: max(0.01, next.expires - now), repeats: false)
      {
        [weak self] _ in self?.prune()
      }
    }
  }
  func remember(_ image: CGImage, for w: SwitchTarget, pid: pid_t) {
    entries.removeAll { CFEqual($0.target, w.ax) }
    entries.append(
      Entry(
        target: w.ax, title: w.info.title, pid: pid, image: image,
        expires: ProcessInfo.processInfo.systemUptime + 120))
    if entries.count > 24 { entries.removeFirst() }
    prune()
  }
  func last(_ w: SwitchTarget, pid: pid_t) -> CGImage? {
    entries.first {
      $0.pid == pid && CFEqual($0.target, w.ax) && $0.title == w.info.title
        && $0.expires > ProcessInfo.processInfo.systemUptime
    }?.image
  }
}

enum WindowSnapshots {
  static func titles(_ app: NSRunningApplication) async -> [Thumb] {
    let targets = SwitchTarget.list(app)
    let hidden = app.isHidden
    let plan = PreviewPlan.entries(surfaces: [], targets: targets.map(\.info), hidden: hidden)
    return plan.compactMap { entry in
      guard let i = entry.target else { return nil }
      let w = targets[i]
      return Thumb(
        title: w.info.title, frame: w.info.frame, image: nil, target: w.ax, hidden: hidden,
        minimized: w.info.minimized)
    }
  }

  private static func picture(_ w: SCWindow) async -> CGImage? {
    let filter = SCContentFilter(desktopIndependentWindow: w)
    let config = SCStreamConfiguration()
    let scale = min(2, min(520 / w.frame.width, 340 / w.frame.height))
    config.width = max(2, Int(w.frame.width * scale))
    config.height = max(2, Int(w.frame.height * scale))
    config.showsCursor = false
    config.capturesAudio = false
    config.ignoreShadowsSingleWindow = true
    guard
      let image = try? await SCScreenshotManager.captureImage(
        contentFilter: filter, configuration: config)
    else { return nil }
    // Some applications return a transparent or solid black surface offscreen.
    guard !w.isOnScreen else { return image }
    var pixels = [UInt8](repeating: 0, count: 16 * 10 * 4)
    let hasPicture = pixels.withUnsafeMutableBytes { raw -> Bool in
      guard
        let ctx = CGContext(
          data: raw.baseAddress, width: 16, height: 10, bitsPerComponent: 8,
          bytesPerRow: 64, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { return true }
      ctx.draw(image, in: CGRect(x: 0, y: 0, width: 16, height: 10))
      return stride(from: 0, to: raw.count, by: 4).contains { i in
        raw[i + 3] > 0 && max(raw[i], raw[i + 1], raw[i + 2]) > 2
      }
    }
    return hasPicture ? image : nil
  }

  // Run cross-process lookups outside the UI event loop. Request only the
  // selected process's windows, even when enumerating offscreen metadata.
  static func take(_ app: NSRunningApplication, recent: RecentPictures) async throws -> [Thumb] {
    let pid = app.processIdentifier
    let hidden = app.isHidden
    let targets = SwitchTarget.list(app)
    try Task.checkCancellation()
    let content = try? await SCShareableContent.excludingDesktopWindows(
      true, onScreenWindowsOnly: false)
    try Task.checkCancellation()
    guard !app.isTerminated, CGPreflightScreenCaptureAccess() else { throw CancellationError() }
    let sources = (content?.windows ?? []).filter {
      $0.owningApplication?.processID == pid && $0.windowLayer == 0 && $0.frame.width >= 64
        && $0.frame.height >= 48
    }
    let plan = PreviewPlan.entries(
      surfaces: sources.map {
        .init(title: $0.title ?? "", frame: $0.frame, onScreen: $0.isOnScreen)
      }, targets: targets.map(\.info), hidden: hidden)
    if content == nil && plan.isEmpty { throw CocoaError(.fileReadUnknown) }
    var cards = [Thumb]()
    for entry in plan {
      try Task.checkCancellation()
      guard !app.isTerminated else { throw CancellationError() }
      let target = entry.target.map { targets[$0] }
      let source = entry.surface.map { sources[$0] }
      let mini = target?.info.minimized == true
      let title =
        source?.title?.isEmpty == false ? (source?.title ?? "") : (target?.info.title ?? "")
      var image: CGImage?
      if let source { image = await picture(source) }
      try Task.checkCancellation()
      let liveImage = image
      let saved = await MainActor.run { () -> CGImage? in
        guard let target, !Task.isCancelled, !app.isTerminated,
          CGPreflightScreenCaptureAccess()
        else { return nil }
        if let liveImage {
          recent.remember(liveImage, for: target, pid: pid)
        } else if hidden || mini {
          return recent.last(target, pid: pid)
        }
        return nil
      }
      cards.append(
        Thumb(
          title: title, frame: source?.frame ?? target?.info.frame ?? .zero,
          image: liveImage ?? saved, target: target?.ax, hidden: hidden, minimized: mini,
          cached: saved != nil))
    }
    return cards
  }
}

final class WindowPreview {
  private let windows: Windows
  private var activation = UUID()
  let recent = RecentPictures()

  func permits(_ app: NSRunningApplication) -> Bool {
    !app.isTerminated && switchable.contains { $0.isEqual(app) }
  }
  private var capture: Task<Void, Never>?
  private var token = UUID()
  private var showing: pid_t?
  private var enabled = false
  private var outsideClick: Any?
  private var localClick: Any?
  var report: ((String) -> Void)?
  private lazy var panel: NSPanel = {
    let p = NSPanel(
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
  init(_ windows: Windows) {
    self.windows = windows
    let center = NSWorkspace.shared.notificationCenter
    center.addObserver(
      self, selector: #selector(terminated(_:)),
      name: NSWorkspace.didTerminateApplicationNotification, object: nil)
    for name in [
      NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidSleepNotification,
      NSWorkspace.sessionDidResignActiveNotification,
    ] {
      center.addObserver(self, selector: #selector(hideOnTransition), name: name, object: nil)
    }
  }
  @objc private func hideOnTransition() {
    close()
    recent.clear()
  }
  @objc private func terminated(_ note: Notification) {
    if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
      recent.clear(pid: app.processIdentifier)
      if showing == app.processIdentifier { close() }
    }
  }
  deinit {
    NSWorkspace.shared.notificationCenter.removeObserver(self)
  }
  func configure(enabled: Bool) {
    close()
    if !enabled || windows.demoOnly { recent.clear() }
    self.enabled = enabled
  }
  var beforeShow: (() -> Void)?

  var apps: [NSRunningApplication] { switchable }
  var switchable: [NSRunningApplication] {
    NSWorkspace.shared.runningApplications.filter {
      $0.activationPolicy == .regular && $0.processIdentifier != getpid() && !$0.isTerminated
        && $0.bundleIdentifier != "tw.local.MacFlow"
        && windows.includes($0)
    }.sorted {
      ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending
    }
  }

  func close() {
    activation = UUID()
    token = UUID()
    capture?.cancel()
    capture = nil
    if let outsideClick {
      NSEvent.removeMonitor(outsideClick)
      self.outsideClick = nil
    }
    if let localClick {
      NSEvent.removeMonitor(localClick)
      self.localClick = nil
    }
    if showing != nil {
      panel.orderOut(nil)
      panel.contentView = nil
    }
    showing = nil
  }

  func show(_ app: NSRunningApplication) {
    guard enabled, permits(app), !app.isTerminated, CGPreflightScreenCaptureAccess() else {
      report?("請先啟用預覽並確認螢幕錄影權限")
      return
    }
    close()
    let current = token
    let pid = app.processIdentifier
    let cache = recent
    beforeShow?()
    showing = pid

    let area =
      NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })?.visibleFrame
      ?? NSScreen.main?.visibleFrame ?? .zero
    guard !area.isEmpty else {
      close()
      return
    }
    func render(_ items: [Thumb], _ hint: String) {
      let layout = PreviewLayout(area: area, anchor: nil, count: max(items.count, 1))
      let view = PreviewStrip(
        appName: app.localizedName ?? "視窗預覽", icon: app.icon, layout: layout,
        items: items, hint: hint, select: { [weak self] thumb in self?.activate(app, thumb) },
        close: { [weak self] in
          self?.close()
        })
      let opening = !self.panel.isVisible
      self.panel.contentView = NSHostingView(rootView: view)
      self.panel.setFrame(layout.frame, display: true)
      if opening {
        self.panel.alphaValue = 0
        self.panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
          ctx.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.14
          self.panel.animator().alphaValue = 1
        }
      }
    }
    render([], "正在取得視窗…")
    outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
      [weak self] _ in self?.close()
    }
    localClick = NSEvent.addLocalMonitorForEvents(matching: [
      .leftMouseDown, .rightMouseDown, .keyDown,
    ]) { [weak self] e in
      if e.type == .keyDown {
        if e.keyCode == 53 {
          self?.close()
          return nil
        }
      } else if e.window !== self?.panel {
        self?.close()
      }
      return e
    }
    capture = Task { @MainActor [weak self] in
      do {
        let items = try await WindowSnapshots.take(app, recent: cache)
        guard let self, self.token == current, !Task.isCancelled else { return }
        guard !app.isTerminated, self.permits(app) else {
          self.close()
          return
        }
        render(items, "找不到可預覽的視窗")
        self.report?("已取得 \(items.compactMap(\.image).count) / \(items.count) 張縮圖")
      } catch {
        guard let self, self.token == current, !Task.isCancelled else { return }
        self.report?("無法取得預覽，請檢查螢幕錄影權限")
        render([], "無法取得預覽，請檢查螢幕錄影權限")
      }
    }
  }

  private func activate(_ app: NSRunningApplication, _ thumb: Thumb) {
    guard showing == app.processIdentifier, !app.isTerminated, permits(app) else {
      close()
      return
    }
    close()
    switchWindow(app, thumb)
  }

  func switchWindow(_ app: NSRunningApplication, _ thumb: Thumb?) {
    activation = UUID()
    guard permits(app) else { return }
    // Commit only on confirmation. Esc, hovering and moving between icons never
    // unhide an application or change AXMinimized.
    if app.isHidden { app.unhide() }
    guard app.activate() else {
      report?("無法啟用所選 App")
      return
    }
    guard AXIsProcessTrusted() else {
      if thumb != nil { report?("已切換 App，指定視窗需要輔助使用權限") }
      return
    }
    let targets = SwitchTarget.list(app)
    let index: Int?
    if let thumb {
      if let exact = thumb.target {
        index = targets.firstIndex { CFEqual($0.ax, exact) }
      } else {
        index = PreviewLayout.match(
          title: thumb.title, frame: thumb.frame,
          candidates: targets.map { ($0.info.title, $0.info.frame) })
      }
    } else {
      // Quick release before capture, or selection on the App row. Prefer the
      // focused window and only unminimize if no normal window is available.
      let root = windows.root(app)
      let main = root.element(kAXFocusedWindowAttribute) ?? root.element(kAXMainWindowAttribute)
      let preferred = main.flatMap { ax in targets.firstIndex { CFEqual($0.ax, ax) } }
      index = PreviewPlan.defaultRestore(
        minimized: targets.map { $0.info.minimized }, preferred: preferred)
      if index == nil { return }
    }
    guard let index else {
      report?("已切換 App，視窗已關閉、無法唯一辨識或未獲控制權")
      return
    }
    let target = targets[index]
    if target.info.minimized && !target.ax.set(kAXMinimizedAttribute, kCFBooleanFalse) {
      report?("已切換 App，無法還原所選視窗")
      return
    }
    let raised = AXUIElementPerformAction(target.ax, kAXRaiseAction as CFString) == .success
    if target.info.minimized || !raised {
      // Some apps animate deminiaturization. Never steal focus back after a
      // subsequent switch, a new preview, or a change of active application.
      let ticket = activation
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { [weak self] in
        guard let self, self.activation == ticket, app.isActive, !app.isHidden,
          self.permits(app), target.ax.get(kAXMinimizedAttribute) as? Bool == false
        else { return }
        let ok = AXUIElementPerformAction(target.ax, kAXRaiseAction as CFString) == .success
        self.report?(ok ? "已切換到所選視窗" : "已切換 App，無法將視窗帶到前方")
      }
    }
    report?(raised ? "已切換到所選視窗" : "正在顯示所選視窗")
  }
}
