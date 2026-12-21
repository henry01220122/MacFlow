import AppKit
import CoreGraphics
import Foundation

var checks = 0
func check(_ ok: Bool, _ label: String = #function, line: Int = #line) {
  precondition(ok, "\(label) line \(line)")
  checks += 1
}
let frames = [
  CGRect(x: 0, y: 38, width: 1512, height: 901),
  CGRect(x: -2560, y: 25, width: 2560, height: 1395),
  CGRect(x: 630, y: -1060, width: 1920, height: 1030),
  CGRect(x: 1512, y: 355, width: 1351, height: 769),
]
let screens = frames.enumerated().map {
  Display(id: "\($0.offset)", name: "Test", area: $0.element, bounds: $0.element)
}
for screen in screens {
  let f = screen.area
  let initial = CGRect(x: f.minX + 30, y: f.minY + 50, width: 640, height: 400)
  func box(_ a: Action) -> CGRect { a.target(initial, in: f)! }
  for a in Action.allCases where a.unit != nil || a == .center {
    let r = box(a)
    check(f.contains(r))
    check(r.flipped(982).flipped(982) == r)
    check(Display.best(r, in: screens)?.id == screen.id)
    let p = Placement(r, on: screen)
    check(p.resolve(screens) == r)
    check(frames[0].contains(p.resolve([screens[0]])!))
    check(p.resolve([]) == nil)
  }
  check(box(.left).maxX == box(.right).minX)
  check(box(.top).maxY == box(.bottom).minY)
  check(box(.first).maxX == box(.middle).minX)
  check(box(.middle).maxX == box(.last).minX)
  check(box(.wideL) == box(.first).union(box(.middle)))
  check(box(.wideR) == box(.last).union(box(.middle)))
  check(box(.tl).union(box(.tr)) == box(.top))
  check(box(.bl).union(box(.br)) == box(.bottom))
  check(box(.maximize) == f)
  check(box(.center).size == initial.size)
}
print("PASS \(checks) checks")

for d in screens {
  let snap = Snap(screen: d)
  let f = d.area
  check(f.contains(snap.panel))
  check(snap.edge(CGPoint(x: f.minX, y: f.midY)) == .left)
  check(snap.edge(CGPoint(x: f.maxX - 1, y: f.midY)) == .right)
  check(snap.edge(CGPoint(x: f.minX, y: f.minY)) == .tl)
  check(snap.edge(CGPoint(x: f.maxX - 1, y: f.maxY - 1)) == .br)
  check(snap.edge(CGPoint(x: f.midX, y: f.midY)) == nil)
  check(snap.inPalette(CGPoint(x: f.midX, y: f.minY), open: false))
  check(!snap.inPalette(CGPoint(x: f.midX, y: f.midY), open: true))
  for (a, r) in snap.tiles.joined() {
    check(snap.choice(CGPoint(x: snap.panel.minX + r.midX, y: snap.panel.minY + r.midY)) == a)
  }
  let p = CGPoint(x: 50, y: 25)
  check(!Snap.translated(f, f, .zero, p))
  check(!Snap.translated(f, f.insetBy(dx: 10, dy: 10), .zero, p))
  check(Snap.translated(f, f.offsetBy(dx: 50, dy: 25), .zero, p))
  check(!Snap.translated(f, f.offsetBy(dx: -50, dy: 25), .zero, p))
}
print("PASS \(checks) total")

func key(_ flags: NSEvent.ModifierFlags, code: UInt16 = 8) -> NSEvent {
  NSEvent.keyEvent(
    with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
    context: nil, characters: "c", charactersIgnoringModifiers: "c", isARepeat: false, keyCode: code
  )!
}
check(Shortcut.parse(key([])) == nil)
check(Shortcut.parse(key(.shift)) == nil)
check(Shortcut.parse(key([.control, .option])) == Shortcut.defaults[Action.center.id])
check(Shortcut.parse(key([.control, .option], code: 123)) == Shortcut.defaults[Action.left.id])
check(Shortcut.parse(key([.shift, .command]))?.label == "⇧⌘C")
let encoded = try JSONEncoder().encode(Shortcut.defaults)
let decoded = try JSONDecoder().decode([String: Shortcut].self, from: encoded)
check(decoded == Shortcut.defaults)
let entries = screens.map { d in
  Profile.Entry(
    id: UUID(), fingerprint: "test",
    place: Placement(Action.right.unit!.expanded(in: d.area), on: d))
}
let source = Profile(id: UUID(), name: "報告撰寫", entries: entries)
let saved = try JSONEncoder().encode(source)
let restored = try JSONDecoder().decode(Profile.self, from: saved)
check(source.id == restored.id && source.name == restored.name)
check(restored.entries.count == 4)
for (e, d) in zip(restored.entries, screens) {
  check(e.place.resolve(screens.reversed()) == Action.right.unit!.expanded(in: d.area))
  // Preserve the actual captured ratio. 676/1351 maps to 757/1512.
  let fallback = e.place.resolve([screens[0]])!
  let expectedX: CGFloat = d.area.width == 1351 ? 757 : 756
  check(fallback == CGRect(x: expectedX, y: 38, width: 1512 - expectedX, height: 901))
}
print("PASS \(checks) including shortcut and profile tests")

let desktop = CGRect(x: 0, y: 30, width: 1920, height: 1050)
let sampleWindow = CGRect(x: 40, y: 403, width: 460, height: 352)
check(
  Action.center.target(sampleWindow, in: desktop) == CGRect(x: 730, y: 379, width: 460, height: 352)
)
check(Action.center.target(desktop, in: desktop) == desktop)
print("PASS \(checks) including center before and after maximize")
check(Shortcut.keyLabel(8, translated: "ㄏ") == "C")
check(Shortcut.keyLabel(26, translated: "&") == "7")
check(Shortcut.keyLabel(8, translated: "c") == "C")
print("PASS \(checks) including phonetic and shifted key labels")
var grow = PlacementPlan()
let third = CGRect(x: 640, y: 30, width: 640, height: 1050)
check(grow.next(current: sampleWindow, target: third) == .position)
check(
  grow.next(current: CGRect(origin: third.origin, size: sampleWindow.size), target: third) == .size)
check(grow.next(current: third, target: third) == .done)
var shrink = PlacementPlan()
check(shrink.next(current: desktop, target: sampleWindow) == .size)
check(shrink.next(current: desktop, target: sampleWindow) == .position)
check(
  shrink.next(
    current: CGRect(origin: desktop.origin, size: sampleWindow.size), target: sampleWindow)
    == .position)
check(shrink.next(current: sampleWindow, target: sampleWindow) == .done)
var blocked = PlacementPlan()
for _ in 0..<5 { check(blocked.next(current: sampleWindow, target: desktop) != .failed) }
check(blocked.next(current: sampleWindow, target: desktop) == .failed)
print("PASS \(checks) including staged window changes")

var animated = PlacementPlan()
check(animated.next(current: sampleWindow, target: desktop) == .position)
animated.didWrite(at: 0)
let positioned = CGRect(origin: desktop.origin, size: sampleWindow.size)
check(animated.waiting(current: positioned, target: desktop, at: 0.04))
check(abs(animated.pollDelay(at: 0.04) - 0.30) < 0.001)
check(animated.pollDelay(at: 0.60) == 0.06)
for i in 1...10 {
  let partial = sampleWindow.offsetBy(dx: CGFloat(i), dy: 0)
  check(animated.waiting(current: partial, target: desktop, at: Double(i) * 0.06))
}
check(!animated.waiting(current: positioned, target: desktop, at: 0.66))
check(animated.next(current: positioned, target: desktop) == .size)
animated.didWrite(at: 0.66)
check(animated.waiting(current: positioned, target: desktop, at: 0.70))
check(animated.waiting(current: positioned, target: desktop, at: 0.88))
check(animated.waiting(current: positioned, target: desktop, at: 1.02))
check(!animated.waiting(current: positioned, target: desktop, at: 1.2))
check(animated.next(current: positioned, target: desktop) == .size)
animated.didWrite(at: 1.2)
check(!animated.waiting(current: desktop, target: desktop, at: 1.24))
check(animated.next(current: desktop, target: desktop) == .done)
var timeout = PlacementPlan()
check(timeout.next(current: desktop, target: sampleWindow) == .size)
timeout.didWrite(at: 0)
check(timeout.waiting(current: desktop, target: sampleWindow, at: 0.9))
check(!timeout.waiting(current: third, target: sampleWindow, at: 0.96))
print("PASS \(checks) including intermediate frames, bounded waits and constrained windows")

func shakeCount(_ points: [CGFloat], step: Double = 0.11, dy: CGFloat = 0) -> Int {
  var shake = Shake()
  var count = 0
  for (i, x) in points.enumerated() {
    if shake.feed(CGPoint(x: x, y: CGFloat(i) * dy), at: Double(i) * step) { count += 1 }
  }
  return count
}
let shakePath: [CGFloat] = [0, 60, -30, 65, -35, 90, -30, 50, -10]
check(shakeCount(shakePath) == 1)
check(shakeCount(shakePath.map { -$0 }) == 1)
check(shakeCount(shakePath, step: 0.45) == 0)
check(shakeCount(shakePath, dy: 50) == 0)
check(shakeCount([0, 2, -3, 4, -1, 2, -2, 5, -3]) == 0)
check(shakeCount([0, 60, 120, 180, 240, 300, 360]) == 0)
check(shakeCount([0, 60, -35, 80]) == 0)
check(shakeCount([0, 55, 50, 57, 59, 53, 60, 59, 56]) == 0)
check(shakeCount([0, 80, -70, 80, -90], step: 0.01) == 0)
var dwell = Dwell()
check(!dwell.ready(1, now: 0))
check(!dwell.ready(1, now: 0.29))
check(dwell.ready(1, now: 0.31))
check(!dwell.ready(2, now: 0.33))
check(!dwell.ready(nil, now: 0.8))
check(!dwell.ready(2, now: 0.9))
let f1 = CGRect(x: 0, y: 20, width: 500, height: 310)
let f2 = f1.offsetBy(dx: 20, dy: 50)
let titles = [("Notes", f1), ("Notes", f2)]
check(PreviewLayout.match(title: "Notes", frame: f1, candidates: titles) == 0)
check(PreviewLayout.match(title: "Notes", frame: f2, candidates: titles) == 1)
check(
  PreviewLayout.match(title: "Notes", frame: f1, candidates: [("Notes", f1), ("Notes", f1)]) == nil)
check(PreviewLayout.match(title: "", frame: f2, candidates: titles) == 1)
check(PreviewLayout.match(title: "Gone", frame: f2, candidates: titles) == nil)
check(PreviewLayout.eligible(pid: 21, owner: 21, layer: 0, onScreen: true, frame: f1))
check(!PreviewLayout.eligible(pid: 21, owner: 22, layer: 0, onScreen: true, frame: f1))
check(!PreviewLayout.eligible(pid: 21, owner: 21, layer: 1, onScreen: true, frame: f1))
check(!PreviewLayout.eligible(pid: 21, owner: 21, layer: 0, onScreen: false, frame: f1))
check(!PreviewLayout.eligible(pid: 21, owner: 21, layer: 0, onScreen: true, frame: .zero))
for area in frames + [CGRect(x: 0, y: 0, width: 640, height: 480)] {
  let anchors: [CGRect?] = [
    nil, CGRect(x: area.midX - 28, y: area.minY - 56, width: 56, height: 56),
    CGRect(x: area.minX - 56, y: area.midY, width: 56, height: 56),
    CGRect(x: area.maxX, y: area.midY, width: 56, height: 56),
  ]
  for (i, anchor) in anchors.enumerated() {
    for n in [0, 1, 2, 4, 8, 16] {
      let layout = PreviewLayout(area: area, anchor: anchor, count: n)
      check(area.contains(layout.frame))
      check(layout.side == [PreviewLayout.Side.manual, .bottom, .left, .right][i])
      check((1...4).contains(layout.columns))
    }
  }
}
print("PASS \(checks) including preview and shake")

check(SwitchSelection(available: [], recent: [1], front: 1, step: 1) == nil)
var route = SwitchSelection(available: [1, 2, 3, 4], recent: [8, 3, 3, 2, 1], front: 1, step: 1)!
check(route.apps == [1, 3, 2, 4])
check(route.current == 3)
route.move(-1)
check(route.current == 1)
route.move(-1)
check(route.current == 4)
route.moveWindow(-1, count: 3)
check(route.window == 2)
route.moveWindow(1, count: 3)
check(route.window == 0)
route.move(1)
check(route.window == nil && route.current == 1)
route.point(at: 3)
check(route.current == 3)
route.point(at: 133)
check(route.current == 3)
route.moveWindow(1, count: 0)
check(route.window == nil)
check(SwitchSelection(available: [2, 3], recent: [3], front: 4, step: 1)?.current == 3)
check(SwitchSelection(available: [2, 3], recent: [], front: 2, step: -1)?.current == 3)
check(SwitchSelection(available: [2], recent: [], front: 2, step: 1)?.current == 2)
check(SwitchSelection(available: [2, 3], recent: [3], front: 2, step: 0)?.current == 2)
for code in 0..<128 {
  check(SwitchInput.key(code, shift: false, active: false) == (code == 48 ? .cycle(1) : nil))
  check(SwitchInput.key(code, shift: true, active: false) == (code == 48 ? .cycle(-1) : nil))
}
check(SwitchInput.key(53, shift: false, active: true) == .cancel)
check(SwitchInput.key(36, shift: false, active: true) == .accept)
check(SwitchInput.key(123, shift: false, active: true) == .horizontal(-1))
check(SwitchInput.key(124, shift: false, active: true) == .horizontal(1))
for n in 1...32 {
  let group = (0..<n).map(Int32.init)
  var next = SwitchSelection(available: group, recent: [], front: 0, step: 0)!
  for index in 1...n {
    next.move(1)
    check(next.index == index % n)
  }
  for index in 1...n {
    next.move(-1)
    check(next.index == (n - index) % n)
  }
}
print("PASS \(checks) including Cmd-Tab selection, reversal, wrap and non-switcher keys")

check(SwitchInput.key(126, shift: false, active: true) == .enterWindows)
check(SwitchInput.key(125, shift: false, active: true) == .leaveWindows)
var navigation = SwitchSelection(available: [11, 12, 13], recent: [], front: 11, step: 0)!
navigation.horizontal(-1, count: 3)
check(navigation.current == 13 && navigation.window == nil)
navigation.horizontal(1, count: 3)
check(navigation.current == 11 && navigation.window == nil)
navigation.enterWindows(count: 0)
check(navigation.window == nil)
navigation.enterWindows(count: 3)
check(navigation.window == 0)
navigation.horizontal(-1, count: 3)
check(navigation.current == 11 && navigation.window == 2)
navigation.horizontal(1, count: 3)
check(navigation.current == 11 && navigation.window == 0)
navigation.leaveWindows()
navigation.horizontal(1, count: 3)
check(navigation.current == 12 && navigation.window == nil)
var hold = SwitchRepeat()
check(hold.tick(now: 0) == nil)
check(hold.press(.cycle(1), now: 0))
check(!hold.press(.cycle(1), now: 0.31))
check(hold.tick(now: 0.359) == nil)
check(hold.tick(now: 0.36) == .cycle(1))
check(hold.tick(now: 0.41) == nil)
check(hold.tick(now: 0.46) == .cycle(1))
check(hold.tick(now: 0.97) == .cycle(1))
check(hold.tick(now: 0.971) == nil)
hold.release()
check(hold.tick(now: 2) == nil)
check(hold.press(.cycle(-1), now: 2))
check(hold.tick(now: 2.37) == .cycle(-1))
hold.release()
check(hold.press(.cycle(1), now: 2.4))
hold.release()
check(hold.tick(now: 5) == nil)
print("PASS \(checks) including horizontal navigation, focus and held Tab")

for direction in [-1, 1] {
  let arrow = SwitchInput.horizontal(direction)
  let opposite = SwitchInput.horizontal(-direction)
  let code = direction < 0 ? 123 : 124
  var repeating = SwitchRepeat()
  check(repeating.press(arrow, now: 0))
  check(!repeating.press(arrow, now: 0.30))
  check(repeating.tick(now: 0.35) == nil)
  check(repeating.tick(now: 0.36) == arrow)
  check(repeating.tick(now: 0.46) == arrow)
  check(repeating.press(opposite, now: 0.47))
  repeating.release(code)
  repeating.release(48)
  check(repeating.tick(now: 0.50) == nil)
  check(repeating.tick(now: 0.84) == opposite)
  repeating.release(247 - code)
  check(repeating.tick(now: 1.1) == nil)
  check(repeating.press(arrow, now: 1.2))
  check(repeating.press(.cycle(1), now: 1.25))
  repeating.release(code)
  check(repeating.tick(now: 1.62) == .cycle(1))
  repeating.release(48)
  check(repeating.tick(now: 1.8) == nil)
  check(!repeating.press(.enterWindows, now: 2))
}
print("PASS \(checks) including arrow holds, reversals and out-of-order release")

let beforePreview = checks
let visible = PreviewPlan.Surface(title:"A",frame:f1,onScreen:true)
let offscreen = PreviewPlan.Surface(title:"A",frame:f1,onScreen:false)
let otherSpace = PreviewPlan.Surface(title:"B",frame:f2,onScreen:false)
let normal = PreviewPlan.Target(title:"A",frame:f1,minimized:false)
let minimized = PreviewPlan.Target(title:"A",frame:f1,minimized:true)
let other = PreviewPlan.Target(title:"B",frame:f2,minimized:false)
func plan(_ sources:[PreviewPlan.Surface],_ targets:[PreviewPlan.Target],_ hidden: Bool=false)->[PreviewPlan.Entry] {
  PreviewPlan.entries(surfaces:sources,targets:targets,hidden:hidden)
}
check(plan([visible],[normal]) == [.init(surface:0,target:0)])
check(plan([offscreen],[normal]).isEmpty)
check(plan([offscreen],[normal],true) == [.init(surface:0,target:0)])
check(plan([offscreen,otherSpace],[minimized,other]) == [.init(surface:0,target:0)])
check(plan([offscreen,otherSpace],[minimized,other],true) ==
  [.init(surface:1,target:1),.init(surface:0,target:0)])
check(plan([],[normal,minimized]) == [.init(surface:nil,target:1)])
check(plan([],[normal,minimized],true).count == 2)
check(plan([offscreen],[]).isEmpty)
check(plan([offscreen],[],true) == [.init(surface:0,target:nil)])
check(plan([offscreen],[minimized,minimized]) == [.init(surface:nil,target:0),.init(surface:nil,target:1)])
check(plan([offscreen,offscreen],[minimized]) == [.init(surface:nil,target:0)])
check(plan([visible],[]).count == 1)
check(plan([],Array(repeating:minimized,count:30)).count == 16)
check(PreviewPlan.defaultRestore(minimized:[],preferred:nil) == nil)
check(PreviewPlan.defaultRestore(minimized:[true,false],preferred:0) == nil)
check(PreviewPlan.defaultRestore(minimized:[true],preferred:nil) == 0)
check(PreviewPlan.defaultRestore(minimized:[true,true],preferred:1) == 1)
check(PreviewPlan.defaultRestore(minimized:[true,true],preferred:3) == 0)
print("PASS",checks - beforePreview,"hidden/minimized window plans and quick release checks, total",checks)
