#if DEBUG
  import AppKit
  import SwiftUI

  // Only render the app's own NSView. No desktop capture or AX writes.
  final class Diagnostics {
    let window: NSWindow
    let model: Model
    let output: URL
    var cases = Array(Page.allCases)
    init(_ window: NSWindow, _ model: Model, output: URL) {
      self.window = window
      self.model = model
      self.output = output
    }
    func start() {
      print("AX trusted:", model.trusted, "screens:", model.displays.map { $0.area })
      if !model.otherVersionOpen {
        let keys = HotKeys()
        let first = HotKeys()
        let map = [Action.first.id: Shortcut(key: 18, flags: 0x1B00, label: "test")]
        print("Defaults failed:", first.register(Shortcut.defaults))
        let one = first.register(map)
        let two = keys.register(map)
        print("Carbon first failed:", one.count, "duplicate rejected:", two.count)
        first.clear()
        keys.clear()
      }
      model.paused = true
      precondition(!model.active)
      model.record(.left)
      precondition(model.recording == .left)
      model.stopRecording()
      precondition(model.recording == nil)
      print("Pause + recorder cancel PASS")
      next()
    }
    func next() {
      guard !cases.isEmpty else {
        print("UI PASS")
        NSApp.terminate(nil)
        return
      }
      let p = cases.removeFirst()
      let v = NSHostingView(rootView: SettingsView(model: model, initial: p))
      window.appearance = NSAppearance(named: cases.count.isMultiple(of: 2) ? .darkAqua : .aqua)
      window.contentView = v
      window.makeKeyAndOrderFront(nil)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [self] in
        let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
        v.cacheDisplay(in: v.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(
          to: output.appendingPathComponent(p.id + ".png"))
        print(p.id, v.bounds)
        next()
      }
    }
  }
#endif
