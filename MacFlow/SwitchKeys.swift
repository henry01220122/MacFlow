import AppKit
import Carbon.HIToolbox

// Only installed after an explicit shortcut selection. Never request new system privileges.
final class SwitchKeys {
  var deliver: ((SwitchInput) -> Void)?
  var stopped: (() -> Void)?
  private var tap: CFMachPort?
  private var source: CFRunLoopSource?
  private var refs: [EventHotKeyRef] = []
  private var handler: EventHandlerRef?
  private var navigation: [EventHotKeyRef] = []
  private var generation = UUID()
  private var cycling = false
  private(set) var mode = SwitchMode.off

  func install(_ mode: SwitchMode) -> String? {
    clear()
    switch mode {
    case .off: return nil
    case .command:
      // Filtering is not event synthesis. The actual tap decides if filtering is allowed.
      guard AXIsProcessTrusted() else {
        return "目前無法使用輔助使用。可選 ⌥Tab，系統 ⌘Tab 保持原樣。"
      }
      guard installCommand() else {
        clear()
        return "無法建立 ⌘Tab 鍵盤過濾器。可選 ⌥Tab 或手動開啟，無需擴大權限。"
      }
    case .option:
      guard installOption() else {
        clear()
        return "⌥Tab 或 ⇧⌥Tab 已被占用或無法註冊。可手動開啟。"
      }
    }
    self.mode = mode
    return nil
  }

  private func installCommand() -> Bool {
    let context = Unmanaged.passUnretained(self).toOpaque()
    // The callback only classifies key codes. Defer all UI, capture and AX work.
    guard
      let port = CGEvent.tapCreate(
        tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
        eventsOfInterest: (CGEventMask(1) << CGEventType.keyDown.rawValue)
          | (CGEventMask(1) << CGEventType.keyUp.rawValue),
        callback: { _, type, event, ptr in
          let pass = Unmanaged.passUnretained(event)
          guard let ptr else { return pass }
          let keys = Unmanaged<SwitchKeys>.fromOpaque(ptr).takeUnretainedValue()
          if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            let id = keys.generation
            DispatchQueue.main.async { [weak keys] in
              guard let keys, keys.generation == id else { return }
              keys.clear()
              keys.stopped?()
            }
            return pass
          }
          if type == .keyUp {
            guard keys.cycling else { return pass }
            let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
            guard [48, 123, 124].contains(code) else { return pass }
            keys.enqueue(.released(code))
            return nil
          }
          guard type == .keyDown, event.flags.contains(.maskCommand),
            !event.flags.contains(.maskControl), !event.flags.contains(.maskAlternate),
            let action = SwitchInput.key(
              Int(event.getIntegerValueField(.keyboardEventKeycode)),
              shift: event.flags.contains(.maskShift), active: keys.cycling)
          else { return pass }
          if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return nil }
          if case .cycle = action { keys.cycling = true }
          keys.enqueue(action)
          return nil
        }, userInfo: context)
    else { return false }
    tap = port
    guard let input = CFMachPortCreateRunLoopSource(nil, port, 0) else { return false }
    source = input
    CFRunLoopAddSource(CFRunLoopGetMain(), input, .commonModes)
    CGEvent.tapEnable(tap: port, enable: true)
    return CGEvent.tapIsEnabled(tap: port)
  }

  private func enqueue(_ action: SwitchInput) {
    let id = generation
    DispatchQueue.main.async { [weak self] in
      guard let self, id == self.generation else { return }
      self.deliver?(action)
    }
  }

  // Option-Tab is a pair of ordinary Carbon registrations, with no event filter.
  private func installOption() -> Bool {
    var spec = [kEventHotKeyPressed, kEventHotKeyReleased].map {
      EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
    }
    let status = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, ptr in
        guard let ptr, let event else { return OSStatus(eventNotHandledErr) }
        var id = EventHotKeyID()
        guard
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
            nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr, id.signature == 0x4D46_5442
        else { return OSStatus(eventNotHandledErr) }
        let keys = Unmanaged<SwitchKeys>.fromOpaque(ptr).takeUnretainedValue()
        if GetEventKind(event) == UInt32(kEventHotKeyReleased) {
          keys.deliver?(.released(id.id < 2 ? 48 : Int(id.id)))
        } else if id.id < 2 {
          keys.deliver?(.cycle(id.id == 0 ? 1 : -1))
        } else if let action = SwitchInput.key(Int(id.id), shift: false, active: true) {
          keys.deliver?(action)
        }
        return noErr
      }, 2, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    guard status == noErr, handler != nil else { return false }
    for (i, modifiers) in [optionKey, optionKey | shiftKey].enumerated() {
      var ref: EventHotKeyRef?
      let id = EventHotKeyID(signature: 0x4D46_5442, id: UInt32(i))
      guard
        RegisterEventHotKey(
          48, UInt32(modifiers), id, GetApplicationEventTarget(),
          UInt32(kEventHotKeyExclusive), &ref) == noErr, let ref
      else { return false }
      refs.append(ref)
    }
    return true
  }
  // Only claim Option-arrows during an active Option-Tab session.
  func beginNavigation() {
    guard mode == .option, navigation.isEmpty else { return }
    for code: UInt32 in [123, 124, 125, 126, 53, 36] {
      var ref: EventHotKeyRef?
      let id = EventHotKeyID(signature: 0x4D46_5442, id: code)
      if RegisterEventHotKey(
        code, UInt32(optionKey), id, GetApplicationEventTarget(),
        UInt32(kEventHotKeyExclusive), &ref) == noErr, let ref
      {
        navigation.append(ref)
      }
    }
  }
  func finish() {
    cycling = false
    for ref in navigation { UnregisterEventHotKey(ref) }
    navigation.removeAll()
  }
  func clear() {
    finish()
    generation = UUID()
    mode = .off
    if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    if let tap { CFMachPortInvalidate(tap) }
    source = nil
    tap = nil
    for ref in refs { UnregisterEventHotKey(ref) }
    refs.removeAll()
    if let handler { RemoveEventHandler(handler) }
    handler = nil
  }
  deinit { clear() }
}
