import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
  let key: UInt32
  let flags: UInt32
  let label: String
  var enabled = true

  static let defaults: [String: Shortcut] = {
    var map = [String: Shortcut]()
    for (action, key, title) in [
      (Action.left, 123, "←"), (.right, 124, "→"), (.top, 126, "↑"), (.bottom, 125, "↓"),
      (.maximize, 36, "↩"), (.restore, 51, "⌫"), (.center, 8, "C"),
    ] {
      map[action.id] = Shortcut(
        key: UInt32(key), flags: UInt32(controlKey | optionKey), label: "⌃⌥" + title)
    }
    return map
  }()
  // Registration uses hardware codes. Keep the key cap consistent with the defaults
  // when a phonetic input method maps the C key to ㄏ or Shift+7 produces &.
  static func keyLabel(_ code: UInt16, translated: String?) -> String? {
    if let translated, translated.count == 1, let c = translated.first,
      c.isASCII && (c.isLetter || c.isNumber)
    {
      return translated.uppercased()
    }
    let caps: [UInt16: String] = [
      0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
      11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2",
      20: "3", 21: "4", 22: "6", 23: "5", 25: "9", 26: "7", 28: "8", 29: "0", 31: "O",
      32: "U", 34: "I", 35: "P", 37: "L", 38: "J", 40: "K", 45: "N", 46: "M",
    ]
    return caps[code] ?? translated?.uppercased()
  }
  static func parse(_ event: NSEvent) -> Shortcut? {
    let m = event.modifierFlags
    guard m.contains(.control) || m.contains(.option) || m.contains(.command) else { return nil }
    let symbols: [UInt16: String] = [
      123: "←", 124: "→", 125: "↓", 126: "↑", 36: "↩", 51: "⌫", 48: "⇥", 49: "空白鍵",
    ]
    guard
      let title = symbols[event.keyCode]
        ?? keyLabel(
          event.keyCode,
          translated: event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers
        ),
      !title.isEmpty
    else { return nil }
    var flags: UInt32 = 0
    var label = ""
    for (mask, bit, sign) in [
      (NSEvent.ModifierFlags.control, controlKey, "⌃"), (.option, optionKey, "⌥"),
      (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘"),
    ] where m.contains(mask) {
      flags |= UInt32(bit)
      label += sign
    }
    return Shortcut(key: UInt32(event.keyCode), flags: flags, label: label + title)
  }
}

final class HotKeys {
  private var refs: [EventHotKeyRef] = []
  private var handler: EventHandlerRef?
  var fire: ((Action) -> Void)?
  init() {
    var spec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, context in
        guard let context, let event else { return OSStatus(eventNotHandledErr) }
        var id = EventHotKeyID()
        guard
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
            nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
          id.signature == 0x4D46_4C57, Int(id.id) < Action.allCases.count
        else { return OSStatus(eventNotHandledErr) }
        let keys = Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue()
        keys.fire?(Action.allCases[Int(id.id)])
        return noErr
      }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
  }
  func clear() {
    for ref in refs { UnregisterEventHotKey(ref) }
    refs.removeAll()
  }
  func register(_ map: [String: Shortcut]) -> Set<Action> {
    clear()
    var failed = Set<Action>()
    for (index, action) in Action.allCases.enumerated() {
      guard let s = map[action.id], s.enabled else { continue }
      var ref: EventHotKeyRef?
      let id = EventHotKeyID(signature: 0x4D46_4C57, id: UInt32(index))
      let status = RegisterEventHotKey(s.key, s.flags, id, GetApplicationEventTarget(), 0, &ref)
      if handler == nil, let ref { UnregisterEventHotKey(ref) }
      if status != noErr || handler == nil {
        print("Hot key registration", status, "handler installed", handler != nil)
      }
      if handler != nil, status == noErr, let ref {
        refs.append(ref)
      } else {
        failed.insert(action)
      }
    }
    return failed
  }
  deinit {
    clear()
    if let handler { RemoveEventHandler(handler) }
  }
}
