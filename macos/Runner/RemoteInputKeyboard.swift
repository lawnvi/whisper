import ApplicationServices
import Cocoa
import CoreGraphics
import FlutterMacOS
import IOKit
import IOKit.hid

/// The virtual keyboard used for Caps Lock and input-source shortcuts, the
/// tap that keeps our own shortcut events from looping back, and key codes
/// between macOS and Windows.
extension RemoteInputPlugin {
  func modifierFlag(forMacKeyCode keyCode: Int) -> CGEventFlags? {
    switch keyCode {
    case 54, 55:
      return .maskCommand
    case 56, 60:
      return .maskShift
    case 58, 61:
      return .maskAlternate
    case 59, 62:
      return .maskControl
    case 57:
      return .maskAlphaShift
    default:
      return nil
    }
  }

  func ensureVirtualKeyboardDevice() {
    guard virtualKeyboardDevice == nil else {
      return
    }
    let descriptor: [UInt8] = [
      0x05, 0x01, 0x09, 0x06, 0xA1, 0x01,
      0x05, 0x07, 0x19, 0xE0, 0x29, 0xE7,
      0x15, 0x00, 0x25, 0x01, 0x75, 0x01,
      0x95, 0x08, 0x81, 0x02, 0x95, 0x01,
      0x75, 0x08, 0x81, 0x01, 0x95, 0x05,
      0x75, 0x01, 0x05, 0x08, 0x19, 0x01,
      0x29, 0x05, 0x91, 0x02, 0x95, 0x01,
      0x75, 0x03, 0x91, 0x01, 0x95, 0x06,
      0x75, 0x08, 0x15, 0x00, 0x25, 0x65,
      0x05, 0x07, 0x19, 0x00, 0x29, 0x65,
      0x81, 0x00, 0xC0,
    ]
    let properties: [String: Any] = [
      kIOHIDReportDescriptorKey: Data(descriptor),
      kIOHIDVendorIDKey: 0x5750,
      kIOHIDProductIDKey: 0x0001,
      kIOHIDProductKey: "Whisper Virtual Keyboard",
      kIOHIDPrimaryUsagePageKey: 0x01,
      kIOHIDPrimaryUsageKey: 0x06,
    ]
    guard let device = IOHIDUserDeviceCreateWithProperties(
      kCFAllocatorDefault,
      properties as CFDictionary,
      0
    ) else {
      traceRemoteInput(.virtualKeyboardUnavailable)
      return
    }
    IOHIDUserDeviceSetDispatchQueue(device, virtualKeyboardQueue)
    IOHIDUserDeviceActivate(device)
    virtualKeyboardDevice = device
    traceRemoteInput(.virtualKeyboardActivated)
  }

  func postVirtualCapsLockTap() {
    ensureVirtualKeyboardDevice()
    guard let device = virtualKeyboardDevice else {
      if !postInputSourceShortcut() {
        postSyntheticCapsLockTap()
      }
      return
    }
    postVirtualKeyboardReport(
      device: device,
      report: [0, 0, 0x39, 0, 0, 0, 0, 0],
      event: .virtualCapsDown)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
      guard let self else {
        return
      }
      self.injectionLock.lock()
      defer { self.injectionLock.unlock() }
      guard let device = self.virtualKeyboardDevice else {
        return
      }
      self.postVirtualKeyboardReport(
        device: device,
        report: [UInt8](repeating: 0, count: 8),
      event: .virtualCapsUp)
    }
  }

  func postInputSourceShortcut() -> Bool {
    guard ensureShortcutSuppressionTap() else {
      return false
    }
    let controlKey = CGKeyCode(59)
    let spaceKey = CGKeyCode(49)
    let controlFlags: CGEventFlags = [.maskControl]
    guard let controlDown = CGEvent(
            keyboardEventSource: keyboardEventSource,
            virtualKey: controlKey,
            keyDown: true),
          let spaceDown = CGEvent(
            keyboardEventSource: keyboardEventSource,
            virtualKey: spaceKey,
            keyDown: true),
          let spaceUp = CGEvent(
            keyboardEventSource: keyboardEventSource,
            virtualKey: spaceKey,
            keyDown: false),
          let controlUp = CGEvent(
            keyboardEventSource: keyboardEventSource,
            virtualKey: controlKey,
            keyDown: false) else {
      return false
    }

    let events = [controlDown, spaceDown, spaceUp, controlUp]
    for event in events {
      event.setIntegerValueField(
        .eventSourceUserData,
        value: remoteInputShortcutEventMarker)
    }
    controlDown.type = .flagsChanged
    controlDown.flags = controlFlags
    spaceDown.flags = controlFlags
    spaceUp.flags = controlFlags
    controlUp.type = .flagsChanged
    controlUp.flags = []

    controlDown.post(tap: .cghidEventTap)
    spaceDown.post(tap: .cghidEventTap)
    spaceUp.post(tap: .cghidEventTap)
    controlUp.post(tap: .cghidEventTap)
    traceRemoteInput(.shortcutPosted)
    return true
  }

  func ensureShortcutSuppressionTap() -> Bool {
    if let tap = shortcutSuppressionEventTap {
      CGEvent.tapEnable(tap: tap, enable: true)
      return true
    }
    let mask = remoteInputEventMask(for: .keyDown) |
      remoteInputEventMask(for: .keyUp) |
      remoteInputEventMask(for: .flagsChanged)
    guard let tap = CGEvent.tapCreate(
      tap: .cgAnnotatedSessionEventTap,
      place: .headInsertEventTap,
      options: .defaultTap,
      eventsOfInterest: mask,
      callback: remoteInputShortcutSuppressionCallback,
      userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
      return false
    }
    let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
    shortcutSuppressionEventTap = tap
    shortcutSuppressionRunLoopSource = source
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    return true
  }

  func stopShortcutSuppressionTap() {
    if let source = shortcutSuppressionRunLoopSource {
      CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
    }
    if let tap = shortcutSuppressionEventTap {
      CGEvent.tapEnable(tap: tap, enable: false)
    }
    shortcutSuppressionRunLoopSource = nil
    shortcutSuppressionEventTap = nil
  }

  func postSyntheticCapsLockTap() {
    guard let downEvent = CGEvent(
      keyboardEventSource: keyboardEventSource,
      virtualKey: CGKeyCode(57),
      keyDown: true),
      let upEvent = CGEvent(
        keyboardEventSource: keyboardEventSource,
        virtualKey: CGKeyCode(57),
        keyDown: false) else {
      return
    }
    downEvent.type = .flagsChanged
    downEvent.flags = injectedModifierFlags.union(.maskAlphaShift)
    upEvent.type = .flagsChanged
    upEvent.flags = injectedModifierFlags
    downEvent.post(tap: .cghidEventTap)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
      upEvent.post(tap: .cghidEventTap)
    }
  }

  func postVirtualKeyboardReport(
    device: IOHIDUserDevice,
    report: [UInt8],
    event: RemoteInputTraceEvent
  ) {
    let status = report.withUnsafeBytes { bytes in
      IOHIDUserDeviceHandleReportWithTimeStamp(
        device,
        mach_absolute_time(),
        bytes.bindMemory(to: UInt8.self).baseAddress!,
        bytes.count)
    }
    traceRemoteInput(event, count: Int(status))
  }

  func windowsVirtualKey(forMacKeyCode keyCode: Int) -> Int {
    switch keyCode {
    case 0: return 0x41
    case 1: return 0x53
    case 2: return 0x44
    case 3: return 0x46
    case 4: return 0x48
    case 5: return 0x47
    case 6: return 0x5A
    case 7: return 0x58
    case 8: return 0x43
    case 9: return 0x56
    case 11: return 0x42
    case 12: return 0x51
    case 13: return 0x57
    case 14: return 0x45
    case 15: return 0x52
    case 16: return 0x59
    case 17: return 0x54
    case 18: return 0x31
    case 19: return 0x32
    case 20: return 0x33
    case 21: return 0x34
    case 22: return 0x36
    case 23: return 0x35
    case 24: return 0xBB
    case 25: return 0x39
    case 26: return 0x37
    case 27: return 0xBD
    case 28: return 0x38
    case 29: return 0x30
    case 30: return 0xDD
    case 31: return 0x4F
    case 32: return 0x55
    case 33: return 0xDB
    case 34: return 0x49
    case 35: return 0x50
    case 36: return 0x0D
    case 37: return 0x4C
    case 38: return 0x4A
    case 39: return 0xDE
    case 40: return 0x4B
    case 41: return 0xBA
    case 42: return 0xDC
    case 43: return 0xBC
    case 44: return 0xBF
    case 45: return 0x4E
    case 46: return 0x4D
    case 47: return 0xBE
    case 48: return 0x09
    case 49: return 0x20
    case 50: return 0xC0
    case 51: return 0x08
    case 53: return 0x1B
    case 57: return 0x14
    case 54: return 0x5C
    case 55: return 0x5B
    case 59: return 0xA2
    case 62: return 0xA3
    case 56, 60: return 0x10
    case 58, 61: return 0x12
    case 117: return 0x2E
    case 123: return 0x25
    case 124: return 0x27
    case 125: return 0x28
    case 126: return 0x26
    default: return keyCode
    }
  }

  func macKeyCode(forWindowsVirtualKey virtualKey: Int) -> Int {
    switch virtualKey {
    case 0x41: return 0
    case 0x53: return 1
    case 0x44: return 2
    case 0x46: return 3
    case 0x48: return 4
    case 0x47: return 5
    case 0x5A: return 6
    case 0x58: return 7
    case 0x43: return 8
    case 0x56: return 9
    case 0x42: return 11
    case 0x51: return 12
    case 0x57: return 13
    case 0x45: return 14
    case 0x52: return 15
    case 0x59: return 16
    case 0x54: return 17
    case 0x31: return 18
    case 0x32: return 19
    case 0x33: return 20
    case 0x34: return 21
    case 0x36: return 22
    case 0x35: return 23
    case 0xBB: return 24
    case 0x39: return 25
    case 0x37: return 26
    case 0xBD: return 27
    case 0x38: return 28
    case 0x30: return 29
    case 0xDD: return 30
    case 0x4F: return 31
    case 0x55: return 32
    case 0xDB: return 33
    case 0x49: return 34
    case 0x50: return 35
    case 0x0D: return 36
    case 0x4C: return 37
    case 0x4A: return 38
    case 0xDE: return 39
    case 0x4B: return 40
    case 0xBA: return 41
    case 0xDC: return 42
    case 0xBC: return 43
    case 0xBF: return 44
    case 0x4E: return 45
    case 0x4D: return 46
    case 0xBE: return 47
    case 0x09: return 48
    case 0x20: return 49
    case 0xC0: return 50
    case 0x08: return 51
    case 0x1B: return 53
    case 0x14: return 57
    case 0x11, 0xA2: return 59
    case 0xA3: return 62
    case 0x5B: return 55
    case 0x5C: return 54
    case 0x10: return 56
    case 0x12: return 58
    case 0x2E: return 117
    case 0x25: return 123
    case 0x27: return 124
    case 0x28: return 125
    case 0x26: return 126
    default: return virtualKey
    }
  }
}
