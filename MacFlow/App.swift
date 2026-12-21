import AppKit
import SwiftUI

@main
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
  static func main() {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }
  private var item: NSStatusItem!
  private var model: Model!
  private var window: NSWindow!
  private var timer: Timer?
  func applicationDidFinishLaunching(_ notification: Notification) {
    model = Model()
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    menu.delegate = self
    item.menu = menu
    model.statusChanged = { [weak self] in self?.updateIcon() }
    updateIcon()
    let w = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 860, height: 600),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    w.title = "MacFlow"
    w.titlebarAppearsTransparent = true
    w.titleVisibility = .hidden
    w.isReleasedWhenClosed = false
    w.contentView = NSHostingView(rootView: SettingsView(model: model))
    w.minSize = NSSize(width: 750, height: 520)
    w.center()
    w.delegate = self
    window = w
    let mainMenu = NSMenu()
    let root = mainMenu.addItem(withTitle: "MacFlow", action: nil, keyEquivalent: "")
    let appMenu = NSMenu()
    appMenu.addItem(
      withTitle: "關閉設定", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    appMenu.addItem(
      withTitle: "結束 MacFlow", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    root.submenu = appMenu
    let edit = mainMenu.addItem(withTitle: "編輯", action: nil, keyEquivalent: "")
    let editMenu = NSMenu(title: "編輯")
    for (title, selector, key) in [
      ("剪下", "cut:", "x"), ("拷貝", "copy:", "c"), ("貼上", "paste:", "v"), ("全選", "selectAll:", "a"),
    ] {
      editMenu.addItem(withTitle: title, action: NSSelectorFromString(selector), keyEquivalent: key)
    }
    edit.submenu = editMenu
    NSApp.mainMenu = mainMenu
    timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      self?.model.check()
    }
    #if DEBUG
      if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--check-switch" {
        let output = URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent(
          "switch-result.txt")
        model.paused = true
        Task { @MainActor in
          await SampleCheck(output).checkSwitch()
          NSApp.terminate(nil)
        }
        return
      }
      if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--check-sample" {
        let output = URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent(
          "sample-result.txt")
        model.paused = true
        Task { @MainActor in
          await SampleCheck(output).check()
          NSApp.terminate(nil)
        }
        return
      }
      if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--check-ui" {
        Diagnostics(w, model, output: URL(fileURLWithPath: CommandLine.arguments[2])).start()
        return
      }
    #endif
    if model.otherVersionOpen || !model.trusted || !UserDefaults.standard.bool(forKey: "opened") {
      show()
      UserDefaults.standard.set(true, forKey: "opened")
    }
  }
  func applicationDidChangeScreenParameters(_ notification: Notification) {
    model?.displays = Display.current
    model?.refresh()
  }
  func windowDidResignKey(_ notification: Notification) { model.stopRecording() }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }
  private func updateIcon() {
    let icon = model.paused || model.otherVersionOpen ? "pause.circle" : "macwindow.on.rectangle"
    item.button?.image = NSImage(systemSymbolName: icon, accessibilityDescription: "MacFlow")
    item.button?.toolTip = "MacFlow"
  }
  @objc func show() {
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
  }
  @objc func openSwitcher() { model.openSwitcher() }
  @objc func toggle() { model.paused.toggle() }
  @objc func execute(_ sender: NSMenuItem) {
    if let app = sender.representedObject as? NSRunningApplication { model.previews.show(app) }
    if let a = sender.representedObject as? Action { model.run(a) }
    if let p = sender.representedObject as? Profile { model.recall(p) }
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    menu.autoenablesItems = false
    func add(_ title: String, _ selector: Selector, to parent: NSMenu, data: Any? = nil) {
      let entry = parent.addItem(withTitle: title, action: selector, keyEquivalent: "")
      entry.target = self
      entry.representedObject = data
    }
    add("MacFlow 設定…", #selector(show), to: menu)
    if model.otherVersionOpen {
      menu.addItem(withTitle: "其他版本執行中，已暫停控制", action: nil, keyEquivalent: "").isEnabled = false
    }
    add(model.paused ? "恢復運作" : "暫停運作", #selector(toggle), to: menu)
    if model.canSwitch { add("開啟切換列", #selector(openSwitcher), to: menu) }
    if model.previewActive {
      let submenu = NSMenu(title: "視窗預覽")
      let entry = menu.addItem(withTitle: "視窗預覽", action: nil, keyEquivalent: "")
      entry.submenu = submenu
      for app in model.previewApps {
        add(app.localizedName ?? "App", #selector(execute(_:)), to: submenu, data: app)
      }
      if submenu.items.isEmpty { entry.isEnabled = false }
    }
    if model.active {
      menu.addItem(.separator())
      let layouts = NSMenu(title: "視窗布局")
      let sub = menu.addItem(withTitle: "視窗布局", action: nil, keyEquivalent: "")
      sub.submenu = layouts
      for a in Action.allCases {
        let label = model.windows.hasBatch(a) ? (a == .all ? "還原全部視窗" : "還原其他視窗") : a.id
        let suffix =
          model.shortcuts[a.id].flatMap {
            $0.enabled && !model.conflicts.contains(a)
              ? "    " + $0.label : nil
          } ?? ""
        add(
          label + suffix, #selector(execute(_:)), to: a == .others || a == .all ? menu : layouts,
          data: a)
      }
      if !model.profiles.isEmpty {
        menu.addItem(.separator())
        for p in model.profiles { add("套用 · \(p.name)", #selector(execute(_:)), to: menu, data: p) }
      }
    }
    menu.addItem(.separator())
    menu.addItem(
      withTitle: "結束 MacFlow", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q"
    ).target = NSApp
  }
}
