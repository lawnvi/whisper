import ApplicationServices
import Cocoa
import CoreGraphics
import FlutterMacOS
import IOKit
import IOKit.hid

/// Replaying another device's keyboard and mouse here: posting the events,
/// clicks, scrolling, and leaving again across the edge it came in by.
extension RemoteInputPlugin {
  func injectEvent(
    sessionId: String,
    eventType: String,
    payload: Data,
    timestampMicros: Int64 = 0
  ) {
    guard sessionId == injectionSessionId else {
      traceRemoteInput(.eventDroppedSessionMismatch)
      return
    }
    guard let object = try? JSONSerialization.jsonObject(with: payload),
          let data = object as? [String: Any] else {
      traceRemoteInput(.eventDroppedInvalidData)
      return
    }
    emitInjectedDiagnostic()

    switch eventType {
    case "mouseMove":
      let deltaX = doubleValue(data["deltaX"])
      let deltaY = doubleValue(data["deltaY"])
      let fallbackPoint = CGPoint(
        x: doubleValue(data["x"]),
        y: doubleValue(data["y"]))
      let entryPoint = manualInjection ? nil : entryPointIfNeeded(data)
      if entryPoint != nil {
        injectedMouseEnteredInterior = false
      }
      let currentPoint =
        entryPoint ??
        injectedMousePoint ??
        CGEvent(source: nil)?.location ??
        fallbackPoint
      if !manualInjection && entryPoint == nil && injectedMouseEnteredInterior && injectedMouseButtons == 0 {
        if let releaseRoute = reverseInjectionSourceEdgeUnit(
          currentPoint: currentPoint,
          deltaX: deltaX,
          deltaY: deltaY) {
          emitInjectionRelease(
            reason: "edge",
            edgeUnit: releaseRoute.edgeUnit,
            sourceEdgeUnit: true,
            routeId: releaseRoute.routeId,
            sourceDisplayId: releaseRoute.sourceDisplayId,
            sourceEdge: releaseRoute.sourceEdge,
            sourceSegmentStart: releaseRoute.sourceSegmentStart,
            sourceSegmentEnd: releaseRoute.sourceSegmentEnd)
          return
        }
        if isReverseInjectionRelease(
          data,
          currentPoint: currentPoint,
          deltaX: deltaX,
          deltaY: deltaY
        ) {
          emitInjectionRelease(reason: "edge")
          return
        }
      }
      let shouldMove = entryPoint != nil || deltaX != 0 || deltaY != 0
      let requestedPoint = shouldMove
        ? CGPoint(x: currentPoint.x + deltaX, y: currentPoint.y + deltaY)
        : currentPoint
      let point = clampedInjectedMousePoint(requestedPoint)
      if entryPoint != nil {
        showCursorForRemoteInjection(at: point)
      }
      if data["buttons"] != nil {
        syncInjectedMouseButtons(intValue(data["buttons"]), at: point)
      }
      updateInjectedMouseInteriorState(data, point: point)
      let drag = injectedMouseDragEvent()
      guard shouldMove else {
        injectedMousePoint = point
        return
      }
      CGEvent(mouseEventSource: nil, mouseType: drag.type, mouseCursorPosition: point, mouseButton: drag.button)?.post(tap: .cghidEventTap)
      injectedMousePoint = point
    case "mouseButton":
      let point = injectedMousePoint ?? CGEvent(source: nil)?.location ?? CGPoint(
        x: doubleValue(data["x"]),
        y: doubleValue(data["y"]))
      let buttonValue = intValue(data["button"])
      let down = boolValue(data["down"])
      let button = cgMouseButton(buttonValue)
      let mouseType: CGEventType
      if button == .right {
        mouseType = down ? .rightMouseDown : .rightMouseUp
      } else if button == .center {
        mouseType = down ? .otherMouseDown : .otherMouseUp
      } else {
        mouseType = down ? .leftMouseDown : .leftMouseUp
      }
      let clickState = injectedClickState(
        button: buttonValue,
        down: down,
        point: point,
        payloadClickCount: intValue(data["clickCount"]),
        timestampMicros: timestampMicros)
      if let event = CGEvent(
        mouseEventSource: nil,
        mouseType: mouseType,
        mouseCursorPosition: point,
        mouseButton: button) {
        event.setIntegerValueField(.mouseEventClickState, value: clickState)
        event.post(tap: .cghidEventTap)
      }
      setInjectedMouseButton(buttonValue, down: down)
      injectedMousePoint = point
    case "mouseWheel":
      postInjectedScrollEvent(data)
    case "key":
      let nativeKeyCode = nativeMacKeyCode(data)
      guard let keyCode = CGKeyCode(exactly: nativeKeyCode) else { return }  // From the peer.
      let down = boolValue(data["down"])
      let semantic =
        data["modifierSemantic"] as? String ?? data["keySemantic"] as? String ?? ""
      if isCapsLockKey(nativeKeyCode: nativeKeyCode, semantic: semantic) {
        let rawCapsLockKeyCode = data["macCapsLockKeyCode"] == nil
          ? nativeKeyCode
          : intValue(data["macCapsLockKeyCode"])
        let sourcePlatform = (data["sourcePlatform"] as? String)?.lowercased() ?? ""
        let isMacCapsToggle = sourcePlatform == "macos" || sourcePlatform == "mac"
        if isMacCapsToggle && shouldSkipInjectedCapsLockCompanionEvent(
            rawKeyCode: rawCapsLockKeyCode,
            timestampMicros: timestampMicros) {
          return
        }
        traceRemoteInput(.injectionSignal, count: rawCapsLockKeyCode)
        if down || isMacCapsToggle {
          postVirtualCapsLockTap()
        }
        return
      }
      updateInjectedModifierFlags(macKeyCode: nativeKeyCode, down: down)
      if handleAppCommandTextShortcut(keyCode: keyCode, down: down) {
        return
      }
      postKeyboardEvent(keyCode: keyCode, down: down)
      setInjectedKey(nativeKeyCode, down: down)
    default:
      break
    }
  }

  func injectUnicodeText(_ text: String) -> Bool {
    var units: [UniChar] = []
    func flush() -> Bool {
      guard !units.isEmpty else { return true }
      guard let down = CGEvent(keyboardEventSource: keyboardEventSource, virtualKey: 0, keyDown: true),
            let up = CGEvent(keyboardEventSource: keyboardEventSource, virtualKey: 0, keyDown: false) else { return false }
      for event in [down, up] {
        event.flags = []
        units.withUnsafeBufferPointer { buffer in
          event.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress!)
        }
        event.post(tap: .cghidEventTap)
      }
      units.removeAll(keepingCapacity: true)
      return true
    }
    let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    for scalar in normalized.unicodeScalars {
      if scalar.value == 10 {
        if !flush() { return false }
        postKeyboardEvent(keyCode: 36, down: true)
        postKeyboardEvent(keyCode: 36, down: false)
      } else {
        let next = Array(String(scalar).utf16)
        if units.count + next.count > 20 && !flush() { return false }
        units.append(contentsOf: next)
      }
    }
    return flush()
  }

  func postInjectedScrollEvent(_ data: [String: Any]) {
    let deltaX = doubleValue(data["deltaX"])
    let deltaY = doubleValue(data["deltaY"])
    let scrollPhase = intValue(data["scrollPhase"])
    let momentumPhase = intValue(data["momentumPhase"])
    let isPixel = (data["targetScrollUnit"] as? String ?? "pixel") == "pixel"
    var emittedX = consumeInjectedScrollDelta(
      deltaX,
      remainder: &injectedScrollRemainderX)
    var emittedY = consumeInjectedScrollDelta(
      deltaY,
      remainder: &injectedScrollRemainderY)
    let isEnding = scrollPhase == 4 || scrollPhase == 8 || momentumPhase == 3
    if isEnding {
      emittedX += flushInjectedScrollRemainder(&injectedScrollRemainderX)
      emittedY += flushInjectedScrollRemainder(&injectedScrollRemainderY)
    }
    guard emittedX != 0 || emittedY != 0 || scrollPhase != 0 || momentumPhase != 0 else {
      return
    }
    let unit: CGScrollEventUnit = isPixel ? .pixel : .line
    guard let scrollEvent = CGEvent(
      scrollWheelEvent2Source: nil,
      units: unit,
      wheelCount: 2,
      wheel1: Int32(clamping: emittedY),
      wheel2: Int32(clamping: emittedX),
      wheel3: 0
    ) else {
      return
    }
    if isPixel {
      scrollEvent.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
      scrollEvent.setDoubleValueField(
        .scrollWheelEventFixedPtDeltaAxis1,
        value: Double(deltaY))
      scrollEvent.setDoubleValueField(
        .scrollWheelEventFixedPtDeltaAxis2,
        value: Double(deltaX))
      scrollEvent.setIntegerValueField(
        .scrollWheelEventPointDeltaAxis1,
        value: Int64(emittedY))
      scrollEvent.setIntegerValueField(
        .scrollWheelEventPointDeltaAxis2,
        value: Int64(emittedX))
    }
    if scrollPhase != 0 {
      scrollEvent.setIntegerValueField(
        .scrollWheelEventScrollPhase,
        value: Int64(scrollPhase))
    }
    if momentumPhase != 0 {
      scrollEvent.setIntegerValueField(
        .scrollWheelEventMomentumPhase,
        value: Int64(momentumPhase))
    }
    scrollEvent.post(tap: .cghidEventTap)
  }

  func consumeInjectedScrollDelta(
    _ delta: CGFloat,
    remainder: inout CGFloat
  ) -> Int {
    remainder += delta.isFinite ? min(max(delta, -1e6), 1e6) : 0  // Int() would trap.
    let integral = remainder.rounded(.towardZero)
    remainder -= integral
    return Int(integral)
  }

  func flushInjectedScrollRemainder(_ remainder: inout CGFloat) -> Int {
    let integral = Int(remainder.rounded())
    remainder = 0
    return integral
  }

  func resetInjectedScrollState() {
    injectedScrollRemainderX = 0
    injectedScrollRemainderY = 0
  }

  func nativeMacKeyCode(_ data: [String: Any]) -> Int {
    let nativeKeyCode = intValue(data["macKeyCode"])
    if nativeKeyCode > 0 || data["macKeyCode"] != nil {
      return nativeKeyCode
    }
    let windowsKeyCode = intValue(data["windowsKeyCode"])
    if windowsKeyCode > 0 {
      return macKeyCode(forWindowsVirtualKey: windowsKeyCode)
    }
    return intValue(data["keyCode"])
  }

  func entryPointIfNeeded(_ data: [String: Any]) -> CGPoint? {
    guard boolValue(data["activeStart"]) else {
      return nil
    }
    updateInjectionRoute(from: data)
    if hasInjectionSegment(),
       !injectionEdge.isEmpty,
       data["edgeUnit"] != nil {
      let edgeUnit = clampedUnit(doubleValue(data["edgeUnit"]))
      return edgePoint(
        bounds: injectionBounds(),
        edge: injectionEdge,
        edgeUnit: edgeUnit,
        segmentStart: injectionSegmentStart,
        segmentEnd: injectionSegmentEnd)
    }
    let bounds = virtualDisplayBounds()
    let edge = data["edge"] as? String ?? "right"
    let unitX = clampedUnit(doubleValue(data["unitX"]))
    let unitY = clampedUnit(doubleValue(data["unitY"]))
    let inset: CGFloat = 2
    let mappedX = min(bounds.maxX - inset, max(bounds.minX + inset, bounds.minX + bounds.width * unitX))
    let mappedY = min(bounds.maxY - inset, max(bounds.minY + inset, bounds.minY + bounds.height * unitY))
    switch edge {
    case "left":
      return CGPoint(x: bounds.maxX - inset, y: mappedY)
    case "top":
      return CGPoint(x: mappedX, y: bounds.maxY - inset)
    case "bottom":
      return CGPoint(x: mappedX, y: bounds.minY + inset)
    case "right":
      fallthrough
    default:
      return CGPoint(x: bounds.minX + inset, y: mappedY)
    }
  }

  func updateInjectionRoute(from data: [String: Any]) {
    guard let sinkEdge = data["sinkEdge"] as? String,
          !sinkEdge.isEmpty else {
      return
    }
    injectionDisplayId = data["sinkDisplayId"] as? String ?? injectionDisplayId
    injectionEdge = sinkEdge
    injectionRouteId = data["routeId"] as? String ?? injectionRouteId
    injectionSegmentStart = doubleValue(data["sinkSegmentStart"])
    injectionSegmentEnd = doubleValue(data["sinkSegmentEnd"])
  }

  /// Keeps the pointer on the displays, up to their last pixel like the
  /// system does with a real mouse: a full-screen app's menu bar, a hidden
  /// Dock and hot corners only answer at the very edge.
  func clampedInjectedMousePoint(_ point: CGPoint) -> CGPoint {
    if manualInjection {
      let displays = deskDisplayBounds()
      if displays.contains(where: { $0.contains(point) }) { return point }
      let candidates = displays.map { clamped(point, to: $0) }
      if let closest = candidates.min(by: {
        hypot($0.x - point.x, $0.y - point.y) < hypot($1.x - point.x, $1.y - point.y)
      }) { return closest }
    }
    return clamped(point, to: virtualDisplayBounds())
  }

  private func clamped(_ point: CGPoint, to bounds: CGRect) -> CGPoint {
    return CGPoint(
      x: min(bounds.maxX - 1, max(bounds.minX, point.x)),
      y: min(bounds.maxY - 1, max(bounds.minY, point.y)))
  }

  func cgMouseButton(_ button: Int) -> CGMouseButton {
    switch button {
    case 1:
      return .right
    case 2:
      return .center
    default:
      return .left
    }
  }

  func mouseButtonBit(_ button: Int) -> Int {
    switch button {
    case 1:
      return 2
    case 2:
      return 4
    default:
      return 1
    }
  }

  func updateInjectedModifierFlags(macKeyCode: Int, down: Bool) {
    guard macKeyCode != 57,
          let flag = modifierFlag(forMacKeyCode: macKeyCode) else {
      return
    }
    if down {
      injectedModifierFlags.insert(flag)
    } else {
      injectedModifierFlags.remove(flag)
    }
  }

  func isInjectedModifierKey(_ keyCode: Int) -> Bool {
    return keyCode != 57 && modifierFlag(forMacKeyCode: keyCode) != nil
  }

  func handleAppCommandTextShortcut(keyCode: CGKeyCode, down: Bool) -> Bool {
    let key = Int(keyCode)
    if let index = suppressedAppCommandShortcutKeyCodes.firstIndex(of: key) {
      if !down {
        suppressedAppCommandShortcutKeyCodes.remove(at: index)
      }
      return true
    }

    let usesCommand = injectedModifierFlags.contains(.maskCommand)
      && !injectedModifierFlags.contains(.maskControl)
    let usesControlForUndo = key == 6
      && injectedModifierFlags.contains(.maskControl)
      && !injectedModifierFlags.contains(.maskCommand)
    guard down,
          // Thread-safe, unlike NSApp: injection may run off the main thread.
          NSRunningApplication.current.isActive,
          usesCommand || usesControlForUndo,
          !injectedModifierFlags.contains(.maskAlternate),
          let shortcut = appCommandTextShortcut(
            for: key,
            shift: injectedModifierFlags.contains(.maskShift)
          ) else {
      return false
    }

    suppressedAppCommandShortcutKeyCodes.append(key)
    sendFlutterTextShortcut(shortcut)
    return true
  }

  func appCommandTextShortcut(for keyCode: Int, shift: Bool) -> String? {
    switch keyCode {
    case 0:
      return shift ? nil : "selectAll"
    case 8:
      return shift ? nil : "copy"
    case 7:
      return shift ? nil : "cut"
    case 9:
      return shift ? nil : "paste"
    case 6:
      return shift ? "redo" : "undo"
    default:
      return nil
    }
  }

  func sendFlutterTextShortcut(_ shortcut: String) {
    let arguments: [String: Any] = [
      "shortcut": shortcut
    ]
    DispatchQueue.main.async { [channel] in
      channel.invokeMethod("onTextShortcut", arguments: arguments)
    }
  }

  func isCapsLockKey(nativeKeyCode: Int, semantic: String) -> Bool {
    return nativeKeyCode == 57 || semantic == "capsLock"
  }

  func shouldSkipInjectedCapsLockCompanionEvent(
    rawKeyCode: Int,
    timestampMicros: Int64
  ) -> Bool {
    let eventTimeMicros =
      timestampMicros > 0 ? timestampMicros : currentTimeMicros()
    if rawKeyCode == 57 {
      lastInjectedPrimaryCapsLockTimeMicros = eventTimeMicros
      return false
    }
    guard rawKeyCode == 255 else {
      return false
    }
    let primaryTimeMicros = lastInjectedPrimaryCapsLockTimeMicros
    lastInjectedPrimaryCapsLockTimeMicros = 0
    guard primaryTimeMicros > 0,
          eventTimeMicros >= primaryTimeMicros,
          eventTimeMicros - primaryTimeMicros <= 250_000 else {
      return false
    }
    traceRemoteInput(
      .injectionCompanion,
      count: Int((eventTimeMicros - primaryTimeMicros) / 1_000))
    return true
  }

  func postKeyboardEvent(keyCode: CGKeyCode, down: Bool) {
    if let keyEvent = CGEvent(keyboardEventSource: keyboardEventSource, virtualKey: keyCode, keyDown: down) {
      let isModifier = isInjectedModifierKey(Int(keyCode))
      let nativeFlags = nativeFlagsForRemoteKey(keyCode: Int(keyCode))
      if isModifier {
        keyEvent.type = .flagsChanged
        keyEvent.flags = nativeFlags.union(injectedModifierFlags)
      } else {
        keyEvent.flags = nativeFlags.union(injectedModifierFlags)
      }
      keyEvent.post(tap: .cghidEventTap)
    }
  }

  func nativeFlagsForRemoteKey(keyCode: Int) -> CGEventFlags {
    switch keyCode {
    case 123, 124, 125, 126:
      return [.maskSecondaryFn, .maskNumericPad]
    default:
      return CGEventFlags()
    }
  }

  func setInjectedKey(_ keyCode: Int, down: Bool) {
    if down {
      if !injectedKeyCodes.contains(keyCode) {
        injectedKeyCodes.append(keyCode)
      }
    } else {
      injectedKeyCodes.removeAll { $0 == keyCode }
    }
  }

  func releaseInjectedKeys() {
    guard !injectedKeyCodes.isEmpty else {
      return
    }
    let keyCodes = injectedKeyCodes.reversed()
    injectedKeyCodes.removeAll()
    for keyCode in keyCodes {
      updateInjectedModifierFlags(macKeyCode: keyCode, down: false)
      postKeyboardEvent(keyCode: CGKeyCode(keyCode), down: false)
    }
    injectedModifierFlags = []
  }

  func releaseCommonModifierKeys() {
    for keyCode in [54, 55, 56, 60, 58, 61, 59, 62] {
      updateInjectedModifierFlags(macKeyCode: keyCode, down: false)
      postKeyboardEvent(keyCode: CGKeyCode(keyCode), down: false)
    }
    injectedModifierFlags = []
  }

  func setInjectedMouseButton(_ button: Int, down: Bool) {
    let bit = mouseButtonBit(button)
    if down {
      injectedMouseButtons |= bit
    } else {
      injectedMouseButtons &= ~bit
    }
  }

  func resetInjectedClickState() {
    injectedLastClickButton = -1
    injectedLastClickTimeMicros = 0
    injectedLastClickPoint = CGPoint.zero
    injectedCurrentClickCount = 1
  }

  func injectedClickState(
    button: Int,
    down: Bool,
    point: CGPoint,
    payloadClickCount: Int,
    timestampMicros: Int64
  ) -> Int64 {
    if !down {
      if button == injectedLastClickButton {
        return Int64(max(1, injectedCurrentClickCount))
      }
      return 1
    }

    let eventTimeMicros =
      timestampMicros > 0 ? timestampMicros : currentTimeMicros()
    let payloadState = max(0, payloadClickCount)
    let clickCount: Int
    if payloadState > 0 {
      clickCount = min(payloadState, 2)
    } else if isInjectedDoubleClickCandidate(
      button: button,
      point: point,
      timestampMicros: eventTimeMicros) {
      clickCount = min(injectedCurrentClickCount + 1, 2)
    } else {
      clickCount = 1
    }

    injectedLastClickButton = button
    injectedLastClickTimeMicros = eventTimeMicros
    injectedLastClickPoint = point
    injectedCurrentClickCount = clickCount
    return Int64(clickCount)
  }

  func isInjectedDoubleClickCandidate(
    button: Int,
    point: CGPoint,
    timestampMicros: Int64
  ) -> Bool {
    guard button == injectedLastClickButton,
          injectedLastClickTimeMicros > 0 else {
      return false
    }
    let elapsedSeconds =
      Double(timestampMicros - injectedLastClickTimeMicros) / 1_000_000.0
    guard elapsedSeconds >= 0 &&
          elapsedSeconds <= NSEvent.doubleClickInterval else {
      return false
    }
    let distanceX = point.x - injectedLastClickPoint.x
    let distanceY = point.y - injectedLastClickPoint.y
    return distanceX * distanceX + distanceY * distanceY <= 64
  }

  func syncInjectedMouseButtons(_ desired: Int, at point: CGPoint) {
    syncInjectedMouseButton(button: 0, desired: desired, at: point)
    syncInjectedMouseButton(button: 1, desired: desired, at: point)
    syncInjectedMouseButton(button: 2, desired: desired, at: point)
  }

  func syncInjectedMouseButton(button: Int, desired: Int, at point: CGPoint) {
    let bit = mouseButtonBit(button)
    let shouldBeDown = (desired & bit) != 0
    let isDown = (injectedMouseButtons & bit) != 0
    guard shouldBeDown != isDown else {
      return
    }
    let cgButton = cgMouseButton(button)
    let eventType: CGEventType
    if cgButton == .right {
      eventType = shouldBeDown ? .rightMouseDown : .rightMouseUp
    } else if cgButton == .center {
      eventType = shouldBeDown ? .otherMouseDown : .otherMouseUp
    } else {
      eventType = shouldBeDown ? .leftMouseDown : .leftMouseUp
    }
    CGEvent(mouseEventSource: nil, mouseType: eventType, mouseCursorPosition: point, mouseButton: cgButton)?.post(tap: .cghidEventTap)
    setInjectedMouseButton(button, down: shouldBeDown)
  }

  func injectedMouseDragEvent() -> (type: CGEventType, button: CGMouseButton) {
    if (injectedMouseButtons & 1) != 0 {
      return (.leftMouseDragged, .left)
    }
    if (injectedMouseButtons & 2) != 0 {
      return (.rightMouseDragged, .right)
    }
    if (injectedMouseButtons & 4) != 0 {
      return (.otherMouseDragged, .center)
    }
    return (.mouseMoved, .left)
  }

  func releaseInjectedMouseButtons() {
    guard injectedMouseButtons != 0 else {
      return
    }
    let point = injectedMousePoint ?? CGEvent(source: nil)?.location ?? CGPoint.zero
    syncInjectedMouseButtons(0, at: point)
  }

  func showCursorForRemoteInjection(at point: CGPoint?) {
    // Not with the rest on the main thread: by the time that is free, later
    // moves are already past [point], and the pointer would be pulled back.
    if let point = point {
      CGWarpMouseCursorPosition(point)
    }
    CGAssociateMouseAndMouseCursorPosition(boolean_t(1))
    let showCursor = { [weak self] in
      guard let self = self else {
        return
      }
      if self.captureCursorHidden {
        self.captureCursorHidden = false
      }
      for _ in 0..<8 {
        NSCursor.unhide()
      }
      NSCursor.setHiddenUntilMouseMoves(false)
      _ = CGDisplayShowCursor(CGMainDisplayID())
    }
    if Thread.isMainThread {
      showCursor()
    } else {
      DispatchQueue.main.async(execute: showCursor)
    }
  }

  func updateInjectedMouseInteriorState(_ data: [String: Any], point: CGPoint) {
    if boolValue(data["activeStart"]) {
      injectedMouseEnteredInterior = false
    }
    guard !injectedMouseEnteredInterior else {
      return
    }
    let usingConfiguredEdge = hasInjectionSegment() && !injectionEdge.isEmpty
    let bounds = usingConfiguredEdge ? injectionBounds() : virtualDisplayBounds()
    let distance: CGFloat = 32
    let edge = usingConfiguredEdge
      ? injectionEdge
      : (data["edge"] as? String ?? "right")
    let isInterior: Bool
    if usingConfiguredEdge {
      switch edge {
      case "left":
        isInterior = point.x >= bounds.minX + distance
      case "right":
        isInterior = point.x <= bounds.maxX - distance
      case "top":
        isInterior = point.y >= bounds.minY + distance
      case "bottom":
        isInterior = point.y <= bounds.maxY - distance
      default:
        isInterior = point.x >= bounds.minX + distance
      }
    } else {
      switch edge {
      case "left":
        isInterior = point.x <= bounds.maxX - distance
      case "top":
        isInterior = point.y <= bounds.maxY - distance
      case "bottom":
        isInterior = point.y >= bounds.minY + distance
      case "right":
        fallthrough
      default:
        isInterior = point.x >= bounds.minX + distance
      }
    }
    if isInterior {
      injectedMouseEnteredInterior = true
    }
  }

  func isReverseInjectionRelease(
    _ data: [String: Any],
    currentPoint: CGPoint,
    deltaX: CGFloat,
    deltaY: CGFloat
  ) -> Bool {
    guard !boolValue(data["activeStart"]) else {
      return false
    }
    let threshold: CGFloat = 6
    if hasInjectionSegment() && !injectionEdge.isEmpty {
      let bounds = injectionBounds()
      guard pointWithinSegment(
        currentPoint,
        edge: injectionEdge,
        segmentStart: injectionSegmentStart,
        segmentEnd: injectionSegmentEnd,
        tolerance: threshold) else {
        return false
      }
      switch injectionEdge {
      case "left":
        return currentPoint.x <= bounds.minX + threshold && deltaX < 0
      case "right":
        return currentPoint.x >= bounds.maxX - threshold && deltaX > 0
      case "top":
        return currentPoint.y <= bounds.minY + threshold && deltaY < 0
      case "bottom":
        return currentPoint.y >= bounds.maxY - threshold && deltaY > 0
      default:
        return currentPoint.x <= bounds.minX + threshold && deltaX < 0
      }
    }
    let bounds = virtualDisplayBounds()
    let edge = data["edge"] as? String ?? "right"
    switch edge {
    case "left":
      return currentPoint.x >= bounds.maxX - threshold && deltaX > 0
    case "top":
      return currentPoint.y >= bounds.maxY - threshold && deltaY > 0
    case "bottom":
      return currentPoint.y <= bounds.minY + threshold && deltaY < 0
    case "right":
      fallthrough
    default:
      return currentPoint.x <= bounds.minX + threshold && deltaX < 0
    }
  }

  func reverseInjectionSourceEdgeUnit(
    currentPoint: CGPoint,
    deltaX: CGFloat,
    deltaY: CGFloat
  ) -> InjectionReleaseRoute? {
    guard !injectionRoutes.isEmpty else {
      return nil
    }
    let nextPoint = CGPoint(
      x: currentPoint.x + deltaX,
      y: currentPoint.y + deltaY)
    guard let crossing = resolveInjectionReleaseCrossing(
      previousPoint: currentPoint,
      currentPoint: nextPoint) else {
      return nil
    }
    return InjectionReleaseRoute(
      routeId: crossing.route.routeId,
      sourceDisplayId: crossing.route.sourceDisplayId,
      sourceEdge: crossing.route.sourceEdge,
      sourceSegmentStart: crossing.route.sourceSegmentStart,
      sourceSegmentEnd: crossing.route.sourceSegmentEnd,
      edgeUnit: crossing.edgeUnit)
  }

  func resolveInjectionReleaseCrossing(
    previousPoint: CGPoint,
    currentPoint: CGPoint
  ) -> InjectionReleaseCrossing? {
    let candidates = injectionRoutes.compactMap { route in
      injectionReleaseCrossing(
        route: route,
        previousPoint: previousPoint,
        currentPoint: currentPoint)
    }
    return rankedInjectionReleaseCrossing(candidates)
  }

  func injectionReleaseCrossing(
    route: InjectionRoute,
    previousPoint: CGPoint,
    currentPoint: CGPoint
  ) -> InjectionReleaseCrossing? {
    let bounds = screenBounds(displayId: route.sinkDisplayId) ??
      virtualDisplayBounds()
    let line = edgeLine(bounds: bounds, edge: route.sinkEdge)
    let deltaX = currentPoint.x - previousPoint.x
    let deltaY = currentPoint.y - previousPoint.y
    guard deltaX != 0 || deltaY != 0,
          let t = intersectionParameter(
            edge: route.sinkEdge,
            line: line,
            previousPoint: previousPoint,
            deltaX: deltaX,
            deltaY: deltaY),
          t >= 0,
          t <= 1 else {
      return nil
    }
    let normalMotion = edgeNormalMotion(
      edge: route.sinkEdge,
      deltaX: deltaX,
      deltaY: deltaY)
    guard normalMotion > 0 else {
      return nil
    }
    let intersection = CGPoint(
      x: previousPoint.x + deltaX * t,
      y: previousPoint.y + deltaY * t)
    let coordinate = axisCoordinate(point: intersection, edge: route.sinkEdge)
    guard segmentContains(
      coordinate: coordinate,
      start: route.sinkSegmentStart,
      end: route.sinkSegmentEnd,
      displayId: route.sinkDisplayId,
      edge: route.sinkEdge,
      injectionRoutes: injectionRoutes) else {
      return nil
    }
    let length = route.sinkSegmentEnd - route.sinkSegmentStart
    guard length > 0 else {
      return nil
    }
    let edgeUnit = min(1, max(0, (coordinate - route.sinkSegmentStart) / length))
    return InjectionReleaseCrossing(
      route: route,
      edgeUnit: edgeUnit,
      strictSegmentHit: coordinate > route.sinkSegmentStart &&
        coordinate < route.sinkSegmentEnd,
      normalMotion: normalMotion,
      travelToIntersection: hypot(
        intersection.x - previousPoint.x,
        intersection.y - previousPoint.y))
  }

  func rankedInjectionReleaseCrossing(
    _ candidates: [InjectionReleaseCrossing]
  ) -> InjectionReleaseCrossing? {
    return candidates.sorted { lhs, rhs in
      if lhs.strictSegmentHit != rhs.strictSegmentHit {
        return lhs.strictSegmentHit
      }
      if abs(lhs.normalMotion) != abs(rhs.normalMotion) {
        return abs(lhs.normalMotion) > abs(rhs.normalMotion)
      }
      if lhs.travelToIntersection != rhs.travelToIntersection {
        return lhs.travelToIntersection < rhs.travelToIntersection
      }
      if !injectionRouteId.isEmpty &&
          (lhs.route.routeId == injectionRouteId) !=
          (rhs.route.routeId == injectionRouteId) {
        return lhs.route.routeId == injectionRouteId
      }
      return lhs.route.routeId < rhs.route.routeId
    }.first
  }

  func segmentContains(
    coordinate: CGFloat,
    start: CGFloat,
    end: CGFloat,
    displayId: String,
    edge: String,
    injectionRoutes routes: [InjectionRoute]
  ) -> Bool {
    if coordinate < start {
      return false
    }
    if coordinate < end {
      return true
    }
    if coordinate != end {
      return false
    }
    return !routes.contains { other in
      other.sinkDisplayId == displayId &&
        other.sinkEdge == edge &&
        other.sinkSegmentStart <= end &&
        other.sinkSegmentEnd > end
    }
  }

  func emitInjectionRelease(
    reason: String,
    edgeUnit: CGFloat? = nil,
    sourceEdgeUnit: Bool = false,
    routeId: String = "",
    sourceDisplayId: String = "",
    sourceEdge: String = "",
    sourceSegmentStart: CGFloat = 0,
    sourceSegmentEnd: CGFloat = 0
  ) {
    let sessionId = injectionSessionId
    let resolvedEdgeUnit = edgeUnit ?? injectionEdgeUnitForCurrentPoint()
    guard !sessionId.isEmpty else {
      return
    }
    emitDiagnostic(event: .injectionReleased)
    releaseInjectedMouseButtons()
    releaseInjectedKeys()
    releaseCommonModifierKeys()
    injectedMousePoint = nil
    injectedMouseEnteredInterior = false
    resetInjectedScrollState()
    resetInjectedClickState()
    emitRelease(
      sessionId: sessionId,
      reason: reason,
      edgeUnit: resolvedEdgeUnit,
      sourceEdgeUnit: sourceEdgeUnit,
      routeId: routeId,
      sourceDisplayId: sourceDisplayId,
      sourceEdge: sourceEdge,
      sourceSegmentStart: sourceSegmentStart,
      sourceSegmentEnd: sourceSegmentEnd)
  }

  func injectionEdgeUnitForCurrentPoint() -> CGFloat {
    guard hasInjectionSegment(), !injectionEdge.isEmpty else {
      return 0
    }
    let point = injectedMousePoint ?? CGEvent(source: nil)?.location ?? CGPoint.zero
    return edgeUnitForPoint(
      point,
      edge: injectionEdge,
      segmentStart: injectionSegmentStart,
      segmentEnd: injectionSegmentEnd)
  }
}
