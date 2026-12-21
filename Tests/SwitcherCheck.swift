import AppKit
import Carbon.HIToolbox
import SwiftUI

// This standalone test only renders the sample icon and explicitly unavailable cards.
// No screenshot API, synthetic key events, real app activation, or access request.
@main
struct SwitcherCheck {
  @MainActor static func main() throws {
    _ = NSApplication.shared
    let windows = Windows()
    windows.demoOnly = true
    let preview = WindowPreview(windows)
    let controller = AppSwitcher(preview)
    // An empty image buffer and inert application elements exercise identity
    // and cache eviction without reading UI contents or the actual screen.
    let cache = preview.recent
    let blank = CGContext(
      data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      .makeImage()!
    let window = AXUIElementCreateApplication(getpid())
    let a = SwitchTarget(ax: window, info: .init(title: "A", frame: .zero, minimized: false))
    let other = SwitchTarget(ax: window, info: .init(title: "B", frame: .zero, minimized: true))
    cache.remember(blank, for: a, pid: getpid())
    precondition(cache.last(a, pid: getpid()) === blank)
    precondition(cache.last(other, pid: getpid()) == nil && cache.last(a, pid: 1) == nil)
    cache.clear(pid: 1)
    precondition(cache.last(a, pid: getpid()) != nil)
    cache.clear(pid: getpid())
    precondition(cache.last(a, pid: getpid()) == nil)
    cache.remember(blank, for: a, pid: getpid())
    preview.configure(enabled: false)
    precondition(cache.last(a, pid: getpid()) == nil)
    let card = Thumb(
      title: "示範", frame: .zero, image: blank, hidden: true, minimized: true, cached: true)
    precondition(card.status == "已隱藏 · 已最小化 · 上次預覽")
    print("PASS preview memory cache identity, PID, title, clearing and status")
    if CommandLine.arguments.contains("--cache-only") { return }
    let keys = SwitchKeys()
    let second = SwitchKeys()
    if let error = keys.install(.option) {
      print("BLOCKED", error)
      exit(2)
    }
    func available(_ code: UInt32) -> Bool {
      var ref: EventHotKeyRef?
      let result = RegisterEventHotKey(
        code, UInt32(optionKey), EventHotKeyID(signature: 0x4D46_5254, id: code),
        GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &ref)
      if let ref { UnregisterEventHotKey(ref) }
      return result == noErr
    }
    let arrows = [UInt32(123), 124, 125, 126].filter(available)
    keys.beginNavigation()
    precondition(arrows.allSatisfy { !available($0) })
    keys.finish()
    precondition(arrows.allSatisfy(available))
    print("PASS temporary navigation registrations and release", arrows.count, "of 4 arrows")
    precondition(second.install(.option) != nil)
    precondition(second.mode == .off)
    keys.clear()
    precondition(second.install(.option) == nil)
    second.clear()
    print("PASS Option-Tab pair, conflict, release, retry")
    controller.open()
    guard controller.apps.count == 1,
      controller.selected?.bundleIdentifier == "tw.local.MacFlow.Sample"
    else {
      print("BLOCKED requires one MacFlowSample")
      exit(2)
    }
    for n in [1, 3, 6] {
      let items = (1...n).map {
        Thumb(title: "版面測試 \($0)", frame: .zero, image: nil)
      }
      controller.showFixtures(items)
      controller.handle(.cycle(1))
      controller.handle(.released(48))
      controller.handle(.horizontal(1))
      precondition(controller.selection?.window == nil)
      controller.handle(.enterWindows)
      precondition(controller.selection?.window == 0)
      controller.handle(.horizontal(-1))
      precondition(controller.selection?.window == n - 1)
      let now = ProcessInfo.processInfo.systemUptime
      controller.advanceRepeat(now: now + 0.4)
      precondition(controller.selection?.window == (2 * n - 2) % n)
      controller.handle(.horizontal(1))
      controller.handle(.released(123))
      controller.advanceRepeat(now: now + 0.8)
      precondition(controller.selection?.window == 0)
      controller.handle(.released(124))
      controller.advanceRepeat(now: now + 1.6)
      precondition(controller.selection?.window == 0)
      for w in [616, 780, 1060] {
        let size = CGSize(width: w, height: 368)
        let host = NSHostingView(rootView: SwitcherView(model: controller, size: size))
        host.appearance = NSAppearance(named: w == 780 ? .darkAqua : .aqua)
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        precondition(host.bounds.size == size)
        try rep.representation(using: .png, properties: [:])!.write(
          to: URL(fileURLWithPath: "build/test-ui/switcher-\(w)-\(n).png"))
      }
    }
    controller.handle(.cancel)
    precondition(controller.selection == nil && controller.cards.isEmpty && controller.apps.isEmpty)
    print("PASS sample scope, switching, 9 layouts, keyboard selection, cancel and cleanup")
  }
}
