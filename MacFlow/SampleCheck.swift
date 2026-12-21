#if DEBUG
  import AppKit

  // A second, isolated controller can see only the sample bundle. The normal controller
  // never receives a test action, even if the user has another app in front.
  @MainActor
  final class SampleCheck {
    let windows = Windows()
    var lines = [String]()
    let output: URL
    init(_ url: URL) {
      output = url
      windows.demoOnly = true
    }
    func log(_ text: String) {
      lines.append(text)
      try? (lines.joined(separator: "\n") + "\n").write(
        to: output, atomically: true, encoding: .utf8)
    }
    func test(_ ok: Bool, _ title: String) { log((ok ? "PASS " : "FAIL ") + title) }
    func settle() async { try? await Task.sleep(nanoseconds: 1_900_000_000) }
    func check() async {
      log("MacFlowSample · \(Date())")
      guard AXIsProcessTrusted() else {
        log("BLOCKED 輔助使用尚未授權")
        return
      }
      let apps = NSRunningApplication.runningApplications(
        withBundleIdentifier: "tw.local.MacFlow.Sample")
      guard apps.count == 1, let app = apps.first, windows.allowed(app),
        let items = windows.root(app).get(kAXWindowsAttribute) as? [AXUIElement]
      else {
        log("BLOCKED 請開啟單一 MacFlowSample")
        return
      }
      let samples = items.compactMap(ManagedWindow.init)
      func find(_ name: String) -> ManagedWindow? {
        samples.first { $0.ax.get(kAXTitleAttribute) as? String == "MacFlow 示範 · " + name }
      }
      // A pre-minimized window can be reported as AXDialog on macOS 27.
      let mini = items.first { $0.get(kAXTitleAttribute) as? String == "MacFlow 示範 · 已最小化" }
      func remainedMinimized() -> Bool { mini?.get(kAXMinimizedAttribute) as? Bool == true }
      guard items.count == 4, let a = find("閱讀筆記"), let b = find("報告草稿"),
        let fixed = find("固定大小"),
        remainedMinimized(), windows.visible().count == 3,
        let original = a.frame, let originalB = b.frame,
        let display = Display.best(original, in: Display.current)
      else {
        log("BLOCKED 請重新啟動示範程式，確認有三個可見視窗和一個最小化視窗")
        return
      }
      test(!fixed.movable, "固定大小")
      guard let profile = windows.capture("自動驗證") else {
        log("FAIL 無法建立情境")
        return
      }
      test(profile.entries.count == 2, "略過固定大小及最小化視窗")
      // Center first, while the original window still has a non-maximized size.
      let actions: [Action] = [.center] + Action.allCases.filter { $0.unit != nil } + [.restore]
      var trace = [String]()
      windows.tracePlacement = { trace.append($0) }
      for action in actions {
        _ = windows.apply(action, window: a)
        await settle()
        let target = action == .restore ? original : action.target(original, in: display.area)
        test(a.frame == target, action.id)
        try? trace.joined(separator: "\n").write(
          to: output.deletingLastPathComponent().appendingPathComponent("sample-moves.txt"),
          atomically: true, encoding: .utf8)
      }
      windows.tracePlacement = nil
      _ = windows.apply(.right, window: b)
      await settle()
      test(b.frame != originalB, "移動第二個視窗")
      _ = windows.recall(profile)
      await settle()
      test(a.frame == original && b.frame == originalB, "還原工作情境")
      app.activate()
      AXUIElementPerformAction(a.ax, kAXRaiseAction as CFString)
      await settle()
      if let front = windows.focused(), CFEqual(front.ax, a.ax) {
        _ = windows.toggle(.others)
        await settle()
        test(a.minimized == false && b.minimized == true, "隱藏其他視窗")
        if windows.hasBatch(.others) { _ = windows.toggle(.others) }
        await settle()
        test(b.minimized == false && remainedMinimized(), "還原其他視窗")
      } else {
        log("SKIP 示範視窗未取得焦點")
      }
      _ = windows.toggle(.all)
      await settle()
      test(a.minimized == true && b.minimized == true, "隱藏全部")
      if windows.hasBatch(.all) { _ = windows.toggle(.all) }
      await settle()
      test(a.minimized == false && b.minimized == false && remainedMinimized(), "保留原本最小化狀態")
      log("DONE")
    }
  }
#endif

#if DEBUG
  extension SampleCheck {
    // This integration test never grants access or changes preferences. It only
    // touches the independent sample app and records counts, never pixels.
    func checkSwitch() async {
      let capture =
        UserDefaults.standard.bool(forKey: "previewsOn") && CGPreflightScreenCaptureAccess()
      log("Capture available: " + String(capture))
      let apps = NSRunningApplication.runningApplications(
        withBundleIdentifier: "tw.local.MacFlow.Sample")
      guard AXIsProcessTrusted(), apps.count == 1, let app = apps.first, windows.allowed(app),
        app.bundleURL?.lastPathComponent == "MacFlowSample.app"
      else {
        log("BLOCKED 需要示範程式與輔助使用權限")
        return
      }
      let initial = SwitchTarget.list(app)
      guard initial.count == 4,
        let a = initial.first(where: { $0.info.title == "MacFlow 示範 · 閱讀筆記" }),
        let b = initial.first(where: { $0.info.title == "MacFlow 示範 · 報告草稿" })
      else {
        log("BLOCKED 示範視窗未就緒，取得 " + String(initial.count) + " 個視窗")
        return
      }
      let preview = WindowPreview(windows)
      preview.configure(enabled: capture)
      preview.report = { [weak self] text in self?.log(text) }
      let switcher = AppSwitcher(preview)
      _ = switcher.configure(.off, snapshots: capture, titles: true)
      func minimized(_ w: SwitchTarget) -> Bool? { w.ax.get(kAXMinimizedAttribute) as? Bool }
      func set(_ w: SwitchTarget, _ mini: Bool) {
        if minimized(w) != mini {
          _ = w.ax.set(kAXMinimizedAttribute, mini ? kCFBooleanTrue : kCFBooleanFalse)
        }
      }
      func focused(_ w: SwitchTarget) -> Bool {
        guard let front = windows.root(app).element(kAXFocusedWindowAttribute) else { return false }
        return app.isActive && CFEqual(w.ax, front)
      }
      func card(_ w: SwitchTarget) -> Thumb {
        Thumb(
          title: w.info.title, frame: w.info.frame, image: nil, target: w.ax, hidden: app.isHidden,
          minimized: minimized(w) == true)
      }
      func pause(_ ms: UInt64 = 720) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
      func show(_ tag: String, _ target: SwitchTarget) async -> Thumb? {
        switcher.open()
        if !capture && tag == "visible" { return nil }
        for _ in 0..<40 {
          await pause(100)
          if !switcher.cards.isEmpty { break }
        }
        let items = switcher.cards
        if app.isHidden {
          let all = windows.root(app).get(kAXWindowsAttribute) as? [AXUIElement] ?? []
          let subroles = all.map { $0.get(kAXSubroleAttribute) as? String ?? "?" }
          log("Sample hidden subroles " + subroles.joined(separator: ", "))
          test(items.filter(\.hidden).count == initial.count, tag + " 隱藏後仍列出全部示範視窗")
        }
        log(
          tag
            + " cards=\(items.count) pictures=\(items.compactMap(\.image).count) hidden=\(items.filter(\.hidden).count) minimized=\(items.filter(\.minimized).count) cached=\(items.filter(\.cached).count)"
        )
        let item = items.first { c in c.target.map { CFEqual($0, target.ax) } == true }
        test(
          item != nil && item?.hidden == app.isHidden && item?.minimized == minimized(target),
          tag + " 卡片與狀態")
        if capture {
          test(item?.image != nil, tag + " 真實或最近畫面")
        } else {
          test(items.allSatisfy { $0.image == nil }, tag + " 無錄影權限時不擷取")
        }
        return item
      }
      set(a, false)
      set(b, false)
      await pause()
      _ = await show("visible", a)
      switcher.handle(.cancel)
      set(a, true)
      await pause()
      let item = await show("minimized", a)
      test(minimized(a) == true, "預覽沒有提早還原")
      switcher.handle(.cancel)
      await pause(160)
      test(minimized(a) == true, "取消維持最小化")
      preview.switchWindow(app, nil)
      await pause()
      test(minimized(a) == true && minimized(b) == false, "選 App 保留其他最小化視窗")
      preview.switchWindow(app, item ?? card(a))
      await pause()
      test(minimized(a) == false && focused(a), "選取最小化視窗後置前")
      _ = app.hide()
      await pause()
      let hiddenCard = await show("hidden", b)
      test(app.isHidden, "選 App 預覽不解除隱藏")
      switcher.handle(.cancel)
      test(app.isHidden, "取消維持隱藏")
      preview.switchWindow(app, hiddenCard ?? card(b))
      await pause()
      test(!app.isHidden && focused(b), "選取隱藏的指定視窗後置前")
      set(a, true)
      await pause()
      _ = app.hide()
      await pause()
      let both = await show("combined", a)
      test(app.isHidden && minimized(a) == true, "隱藏與最小化並存，預覽仍不改變狀態")
      if let both {
        switcher.accept(card: both)
      } else {
        switcher.close()
      }
      await pause()
      test(!app.isHidden && minimized(a) == false && focused(a), "一起解除隱藏與最小化")
      _ = app.hide()
      await pause()
      switcher.open()
      switcher.handle(.accept)
      await pause()
      test(!app.isHidden && app.isActive, "縮圖載入前確認也能回到前台")
      for w in initial { set(w, true) }
      await pause(950)
      test(initial.allSatisfy { minimized($0) == true }, "全部最小化的前置條件")
      switcher.open()
      switcher.handle(.accept)
      await pause()
      test(app.isActive && initial.filter { minimized($0) == false }.count == 1, "快速確認只還原一個視窗")
      for w in initial { set(w, w.info.minimized) }
      await pause(950)
      test(initial.allSatisfy { minimized($0) == $0.info.minimized }, "回復示範視窗原本的最小化狀態")
      log("DONE")
    }
  }
#endif
