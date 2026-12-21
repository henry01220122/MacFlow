import AppKit
import SwiftUI

final class Drag {
  private let windows: Windows
  private var monitor: Any?
  private var escape: Any?
  private var candidate: (ManagedWindow, CGRect, CGPoint)?
  private var confirmed = false
  private var choice: Action?
  private var screen: Display?
  private var shake = Shake()
  private var lastShake = -10.0
  private var group: Int?
  private var last = 0.0
  var edges = true, palette = true, shakeEnabled = false
  var report: ((String) -> Void)?
  private static func overlay(_ level: NSWindow.Level) -> NSPanel {
    let panel = NSPanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    panel.level = level
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.ignoresMouseEvents = true
    panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .fullScreenAuxiliary]
    return panel
  }
  private lazy var bar = Self.overlay(.popUpMenu)
  private lazy var preview: NSPanel = {
    let p = Self.overlay(.floating)
    p.hasShadow = false
    p.contentView = NSHostingView(rootView: SnapHint())
    return p
  }()
  init(_ windows: Windows) { self.windows = windows }
  func listen(_ enabled: Bool) {
    cancel()
    if let monitor {
      NSEvent.removeMonitor(monitor)
      self.monitor = nil
    }
    guard enabled && (edges || palette || shakeEnabled) else { return }
    monitor = NSEvent.addGlobalMonitorForEvents(matching: [
      .leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown,
    ]) { [weak self] e in
      self?.handle(e)
    }
  }
  func cancel() {
    if let escape {
      NSEvent.removeMonitor(escape)
      self.escape = nil
    }
    shake = Shake()
    group = nil
    candidate = nil
    confirmed = false
    choice = nil
    screen = nil
    bar.orderOut(nil)
    preview.orderOut(nil)
  }
  private func handle(_ e: NSEvent) {
    if e.type == .rightMouseDown {
      cancel()
      return
    }
    let mouse = NSEvent.mouseLocation
    let p = e.cgEvent?.location ?? CGPoint(x: mouse.x, y: Display.reference - mouse.y)
    if e.type == .leftMouseDown {
      cancel()
      guard let w = windows.underPointer(p), let f = w.frame, f.contains(p),
        p.y - f.minY <= 86, w.movable
      else { return }
      windows.cancelMove(w)
      candidate = (w, f, p)
      if shakeEnabled { _ = shake.feed(p, at: e.timestamp) }
      return
    }
    guard let (w, start, from) = candidate else { return }
    if e.type == .leftMouseUp {
      defer { cancel() }
      guard confirmed, let screen, screen.bounds.contains(p), let choice else { return }
      let snap = Snap(screen: screen)
      guard (bar.isVisible ? snap.choice(p) : snap.edge(p)) == choice,
        let current = windows.focused(), CFEqual(w.ax, current.ax)
      else { return }
      report?(windows.apply(choice, window: w, start: start, display: screen))
      return
    }
    guard e.timestamp - last >= 1 / 60.0 else { return }
    last = e.timestamp
    if !confirmed {
      guard let f = w.frame, f.size == start.size else {
        cancel()
        return
      }
      guard Snap.translated(start, f, from, p) else { return }
      confirmed = true
      escape = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] key in
        if key.keyCode == 53 { self?.cancel() }
      }
    }
    guard let d = Display.current.first(where: { $0.bounds.contains(p) }) else {
      cancel()
      return
    }
    let snap = Snap(screen: d)
    let same = screen?.id == d.id
    let show = palette && snap.inPalette(p, open: same && bar.isVisible)
    let action = show ? snap.choice(p) : (edges ? snap.edge(p) : nil)
    if shakeEnabled && !show && action == nil && e.timestamp - lastShake > 1.15 {
      if shake.feed(p, at: e.timestamp), let current = windows.focused(), CFEqual(current.ax, w.ax),
        let frame = current.frame, frame.size == start.size,
        frame.insetBy(dx: -20, dy: -15).contains(p)
      {
        lastShake = e.timestamp
        cancel()
        report?(windows.toggle(.others))
        return
      }
    } else {
      shake = Shake()
    }
    let nextGroup = show ? snap.group(p) : nil
    guard !same || show != bar.isVisible || action != choice || group != nextGroup else { return }
    group = nextGroup
    screen = d
    choice = action
    if show {
      let opening = !bar.isVisible
      let view = Palette(layout: snap, selected: action, group: group)
      if let host = bar.contentView as? NSHostingView<Palette> {
        host.rootView = view
      } else {
        bar.contentView = NSHostingView(rootView: view)
      }
      if opening || !same { present(bar, frame: snap.panel.flipped(Display.reference), lift: 10) }
    } else {
      bar.orderOut(nil)
    }
    if let target = action?.target(start, in: d.area) {
      present(preview, frame: target.flipped(Display.reference), lift: 0)
    } else {
      preview.orderOut(nil)
    }
  }

  private func present(_ panel: NSPanel, frame: CGRect, lift: CGFloat) {
    let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    let opening = !panel.isVisible
    if opening {
      panel.alphaValue = reduce ? 1 : 0
      panel.setFrame(reduce ? frame : frame.offsetBy(dx: 0, dy: lift), display: true)
      panel.orderFrontRegardless()
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = reduce ? 0 : (opening ? 0.16 : 0.115)
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      panel.animator().alphaValue = 1
      panel.animator().setFrame(frame, display: true)
    }
  }
}
