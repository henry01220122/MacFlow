import AppKit

final class Sample: NSObject, NSApplicationDelegate {
  var windows: [NSWindow] = []
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSWindow.allowsAutomaticWindowTabbing = false
    let area = NSScreen.main!.visibleFrame
    for (index, name) in ["閱讀筆記", "報告草稿", "固定大小", "已最小化"].enumerated().reversed() {
      var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
      if index != 2 { style.insert(.resizable) }
      let rect = CGRect(
        x: area.minX + 40 + CGFloat(index) * 110, y: area.midY - 200 + CGFloat(index) * 40,
        width: 460, height: 320)
      let w = NSWindow(contentRect: rect, styleMask: style, backing: .buffered, defer: false)
      w.title = "MacFlow 示範 · " + name
      w.isReleasedWhenClosed = false
      let label = NSTextField(
        wrappingLabelWithString: "\(name)\n\n這是 MacFlow 獨立示範視窗 \(index+1)。\n拖曳上方標題列，或在這裡選取文字。")
      label.backgroundColor = .clear
      label.font = .systemFont(ofSize: 20, weight: .medium)
      label.isSelectable = true
      label.frame = CGRect(x: 28, y: 50, width: 400, height: 200)
      w.contentView?.addSubview(label)
      w.backgroundColor = [NSColor.systemTeal, .systemBlue, .systemPurple, .systemOrange][index]
        .blended(withFraction: 0.8, of: .windowBackgroundColor)
      windows.append(w)
      w.makeKeyAndOrderFront(nil)

    }
    NSApp.activate()
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
      self.windows.first?.miniaturize(nil)
    }
    if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--report" {
      let file = URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent(
        "sample-state.txt")
      var last = ""
      var history = [String]()
      Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
        let state = self.windows.map { w in
          "\(w.title) \(w.frame) mini=\(w.isMiniaturized) visible=\(w.isVisible) \(String(describing:w.accessibilitySubrole()))"
        }.joined(separator: "\n")
        if state != last {
          last = state
          if history.count >= 50 { history.removeFirst() }
          history.append("\(Date()) \(self.windows.last!.frame)")
          try? history.suffix(50).joined(separator: "\n").write(
            to: file.deletingLastPathComponent().appendingPathComponent("sample-history.txt"),
            atomically: true, encoding: .utf8)
          try? state.write(to: file, atomically: true, encoding: .utf8)
        }
      }
    }
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
let app = NSApplication.shared
let delegate = Sample()
app.setActivationPolicy(.regular)
app.delegate = delegate
let main = NSMenu()
let submenu = NSMenu()
main.addItem(withTitle: "示範", action: nil, keyEquivalent: "").submenu = submenu
submenu.addItem(
  withTitle: "結束示範", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
app.mainMenu = main
app.run()
