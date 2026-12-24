import ApplicationServices
import Cocoa
import CoreGraphics
import FlutterMacOS
import IOKit
import IOKit.hid

/// Capturing this Mac's keyboard and mouse for another device: the event
/// tap, crossing an edge into the other device, and what is sent for each
/// event.
extension RemoteInputPlugin {
  /// macOS turns a tap off when its callback runs late (waking from sleep, a
  /// busy main thread) or for some user input, and says so through the
  /// callback. Left off, the edge was never seen again: the pointer stopped
  /// crossing until something restarted capture, opening the window for one.
  func reenableTap(type: CGEventType, shortcut: Bool) {
    // The shortcut tap is injection's, on the main thread.
    if shortcut { injectionLock.lock() }
    defer { if shortcut { injectionLock.unlock() } }
    guard let tap = shortcut ? shortcutSuppressionEventTap : eventTap else {
      return
    }
    CGEvent.tapEnable(tap: tap, enable: true)
    traceRemoteInput(.tapReenabled, count: Int(type.rawValue))
  }

  func handleEvent(type: CGEventType, event: CGEvent) -> Bool {
    let eventMarker = event.getIntegerValueField(.eventSourceUserData)
    if eventMarker == remoteInputShortcutEventMarker ||
        eventMarker == remoteInputLocalPasteEventMarker {
      return false
    }
    guard !captureSessionId.isEmpty else {
      return false
    }
    if isReleaseHotkey(type: type, event: event) {
      emitCaptureRelease(reason: "hotkey")
      return true
    }
    // Capture stops with it, so the keys let go of after this one cannot start
    // it again at the edge. The sharing goes on.
    if isLockHotkey(type: type, event: event) {
      emitCaptureRelease(reason: "lock")
      return true
    }
    if !captureActive && interceptLocalPasteShortcut(type: type, event: event) {
      return true
    }
    var activeStart = false
    if !captureActive {
      if captureRequiresInteriorRearm {
        if captureRearmMotion(type: type, event: event) {
          captureRequiresInteriorRearm = false
        }
        return false
      }
      guard let crossing = captureActivationCrossing(type: type, event: event) else {
        return false
      }
      applyCaptureRoute(crossing.route)
      captureActivationEdgeUnit = crossing.edgeUnit
      captureActive = true
      activeStart = true
      captureActivationSequence = sequence + 1
      hideCaptureCursorIfNeeded()
    }
    prepareCaptureButtonState(type: type)
    guard let encoded = encodePayload(
      type: type,
      event: event,
      activeStart: activeStart
    ) else {
      return true
    }
    if activeStart {
      captureActivationEdgeUnit = nil
    }
    finishCaptureButtonState(type: type)
    sequence += 1
    let eventType = remoteInputEventType(type)
    let timestampMicros = eventWallMicros(event)
    // Straight to the realtime isolate where it listens; through the main
    // thread otherwise.
    if !RemoteInputFfi.deliver(
      sessionId: captureSessionId,
      sequence: sequence,
      timestampMicros: timestampMicros,
      eventType: eventType,
      payload: encoded
    ) {
      let arguments: [String: Any] = [
        "sessionId": captureSessionId,
        "sequence": sequence,
        "timestampMicros": Int(timestampMicros),
        "eventType": eventType,
        "payload": FlutterStandardTypedData(bytes: encoded)
      ]
      DispatchQueue.main.async { [channel] in
        channel.invokeMethod("onInputEvent", arguments: arguments)
      }
    }
    pinCaptureCursorIfNeeded(type: type)
    return true
  }

  func interceptLocalPasteShortcut(
    type: CGEventType,
    event: CGEvent
  ) -> Bool {
    let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
    guard keyCode == 9 else {
      return false
    }
    if type == .keyUp && suppressLocalPasteKeyUp {
      suppressLocalPasteKeyUp = false
      return true
    }
    let unsupported: CGEventFlags = [.maskControl, .maskAlternate]
    guard type == .keyDown,
          event.getIntegerValueField(.keyboardEventAutorepeat) == 0,
          event.flags.contains(.maskCommand),
          event.flags.intersection(unsupported).isEmpty else {
      return false
    }
    suppressLocalPasteKeyUp = true
    let sessionId = captureSessionId
    DispatchQueue.main.async { [weak self] in
      guard let self = self else {
        return
      }
      let arguments: [String: Any] = [
        "sessionId": sessionId,
        "appActive": NSApp.isActive,
      ]
      self.channel.invokeMethod(
        "onLocalPasteShortcut",
        arguments: arguments
      ) { result in
        let shouldReplay = (result as? Bool) ?? true
        if shouldReplay {
          self.postLocalPasteShortcut()
        }
      }
    }
    return true
  }

  func postLocalPasteShortcut() {
    let commandKey = CGKeyCode(55)
    let pasteKey = CGKeyCode(9)
    let commandFlags: CGEventFlags = [.maskCommand]
    guard let commandDown = CGEvent(
            keyboardEventSource: keyboardEventSource,
            virtualKey: commandKey,
            keyDown: true),
          let pasteDown = CGEvent(
            keyboardEventSource: keyboardEventSource,
            virtualKey: pasteKey,
            keyDown: true),
          let pasteUp = CGEvent(
            keyboardEventSource: keyboardEventSource,
            virtualKey: pasteKey,
            keyDown: false),
          let commandUp = CGEvent(
            keyboardEventSource: keyboardEventSource,
            virtualKey: commandKey,
            keyDown: false) else {
      return
    }
    let events = [commandDown, pasteDown, pasteUp, commandUp]
    for event in events {
      event.setIntegerValueField(
        .eventSourceUserData,
        value: remoteInputLocalPasteEventMarker)
    }
    commandDown.type = .flagsChanged
    commandDown.flags = commandFlags
    pasteDown.flags = commandFlags
    pasteUp.flags = commandFlags
    commandUp.type = .flagsChanged
    commandUp.flags = []
    for event in events {
      event.post(tap: .cghidEventTap)
    }
  }

  func encodePayload(
    type: CGEventType,
    event: CGEvent,
    activeStart: Bool
  ) -> Data? {
    let point = event.location
    var payload: [String: Any] = [:]
    switch remoteInputEventType(type) {
    case "mouseMove":
      let bounds = captureBounds()
      payload = [
        "x": point.x,
        "y": point.y,
        "deltaX": event.getIntegerValueField(.mouseEventDeltaX),
        "deltaY": event.getIntegerValueField(.mouseEventDeltaY),
        "activeStart": activeStart,
        "edge": captureEdge,
        "buttons": captureMouseButtons,
        "unitX": normalized(point.x, start: bounds.minX, length: bounds.width),
        "unitY": normalized(point.y, start: bounds.minY, length: bounds.height)
      ]
      if hasCaptureSegment() {
        let edgeUnit = activeStart
          ? captureActivationEdgeUnit ?? edgeUnitForPoint(
            point,
            edge: captureEdge,
            segmentStart: captureSegmentStart,
            segmentEnd: captureSegmentEnd)
          : edgeUnitForPoint(
            point,
            edge: captureEdge,
            segmentStart: captureSegmentStart,
            segmentEnd: captureSegmentEnd)
        payload["edgeUnit"] = Double(edgeUnit)
      }
      if !captureRouteId.isEmpty {
        payload["routeId"] = captureRouteId
      }
    case "mouseButton":
      payload = [
        "button": buttonNumber(type: type, event: event),
        "down": isButtonDown(type: type),
        "x": point.x,
        "y": point.y,
        "clickCount": max(
          1,
          event.getIntegerValueField(.mouseEventClickState))
      ]
    case "mouseWheel":
      let nativeScrollEvent = NSEvent(cgEvent: event)
      let isPrecise = nativeScrollEvent?.hasPreciseScrollingDeltas ??
        (event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0)
      let fixedDeltaX = event.getDoubleValueField(
        .scrollWheelEventFixedPtDeltaAxis2)
      let fixedDeltaY = event.getDoubleValueField(
        .scrollWheelEventFixedPtDeltaAxis1)
      // AppKit's scrolling delta is the value local applications consume
      // after macOS applies the device's acceleration curve.
      let appKitDeltaX = nativeScrollEvent.map { Double($0.scrollingDeltaX) }
      let appKitDeltaY = nativeScrollEvent.map { Double($0.scrollingDeltaY) }
      let preciseDeltaX = isPrecise
        ? appKitDeltaX ?? fixedDeltaX
        : fixedDeltaX
      let preciseDeltaY = isPrecise
        ? appKitDeltaY ?? fixedDeltaY
        : fixedDeltaY
      payload = [
        "sourcePlatform": "macos",
        "deltaX": event.getIntegerValueField(.scrollWheelEventDeltaAxis2),
        "deltaY": event.getIntegerValueField(.scrollWheelEventDeltaAxis1),
        "pointDeltaX": event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2),
        "pointDeltaY": event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1),
        "fixedDeltaX": fixedDeltaX,
        "fixedDeltaY": fixedDeltaY,
        "preciseDeltaX": preciseDeltaX,
        "preciseDeltaY": preciseDeltaY,
        "isPrecise": isPrecise,
        "isContinuous": event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0,
        "scrollPhase": event.getIntegerValueField(.scrollWheelEventScrollPhase),
        "momentumPhase": event.getIntegerValueField(.scrollWheelEventMomentumPhase)
      ]
    case "key":
      let rawMacKeyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
      if type == .flagsChanged &&
          (rawMacKeyCode == 57 || rawMacKeyCode == 255) {
        traceRemoteInput(.captureSignal, count: rawMacKeyCode)
      }
      if shouldSkipCapturedCapsLockCompanionEvent(
          type: type,
          rawKeyCode: rawMacKeyCode,
          timestamp: event.timestamp) {
        return nil
      }
      let macKeyCode = normalizedCapturedMacKeyCode(
        type: type,
        rawKeyCode: rawMacKeyCode)
      let isCapturedCapsLockEvent = type == .flagsChanged && macKeyCode == 57
      payload = [
        "sourcePlatform": "macos",
        "keyCode": macKeyCode,
        "macKeyCode": macKeyCode,
        "windowsKeyCode": windowsVirtualKey(forMacKeyCode: macKeyCode),
        "down": isCapturedCapsLockEvent
          ? true
          : type == .flagsChanged
          ? modifierKeyDown(macKeyCode, flags: event.flags)
          : type == .keyDown
      ]
      if isCapturedCapsLockEvent {
        payload["modifierSemantic"] = "capsLock"
        payload["macCapsLockKeyCode"] = rawMacKeyCode
        payload["macCapsLockFlags"] = Int64(bitPattern: event.flags.rawValue)
      }
    default:
      payload = [:]
    }
    return try? JSONSerialization.data(withJSONObject: payload, options: [])
  }

  func remoteInputEventType(_ type: CGEventType) -> String {
    switch type {
    case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
      return "mouseMove"
    case .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
         .otherMouseDown, .otherMouseUp:
      return "mouseButton"
    case .scrollWheel:
      return "mouseWheel"
    case .keyDown, .keyUp, .flagsChanged:
      return "key"
    default:
      return "release"
    }
  }

  func buttonNumber(type: CGEventType, event: CGEvent) -> Int64 {
    switch type {
    case .leftMouseDown, .leftMouseUp:
      return 0
    case .rightMouseDown, .rightMouseUp:
      return 1
    default:
      return event.getIntegerValueField(.mouseEventButtonNumber)
    }
  }

  func isButtonDown(type: CGEventType) -> Bool {
    return type == .leftMouseDown || type == .rightMouseDown || type == .otherMouseDown
  }

  func prepareCaptureButtonState(type: CGEventType) {
    switch type {
    case .leftMouseDown, .leftMouseDragged:
      captureMouseButtons |= mouseButtonBit(0)
    case .rightMouseDown, .rightMouseDragged:
      captureMouseButtons |= mouseButtonBit(1)
    case .otherMouseDown, .otherMouseDragged:
      captureMouseButtons |= mouseButtonBit(2)
    default:
      break
    }
  }

  func finishCaptureButtonState(type: CGEventType) {
    switch type {
    case .leftMouseUp:
      captureMouseButtons &= ~mouseButtonBit(0)
    case .rightMouseUp:
      captureMouseButtons &= ~mouseButtonBit(1)
    case .otherMouseUp:
      captureMouseButtons &= ~mouseButtonBit(2)
    default:
      break
    }
  }

  func modifierKeyDown(_ keyCode: Int, flags: CGEventFlags) -> Bool {
    switch keyCode {
    case 54, 55:
      return flags.contains(.maskCommand)
    case 56, 60:
      return flags.contains(.maskShift)
    case 58, 61:
      return flags.contains(.maskAlternate)
    case 59, 62:
      return flags.contains(.maskControl)
    case 57:
      return flags.contains(.maskAlphaShift)
    default:
      return false
    }
  }

  func normalizedCapturedMacKeyCode(type: CGEventType, rawKeyCode: Int) -> Int {
    if type == .flagsChanged && rawKeyCode == 255 {
      return 57
    }
    return rawKeyCode
  }

  func shouldSkipCapturedCapsLockCompanionEvent(
    type: CGEventType,
    rawKeyCode: Int,
    timestamp: CGEventTimestamp
  ) -> Bool {
    guard type == .flagsChanged else {
      return false
    }
    if rawKeyCode == 57 {
      lastCapturedPrimaryCapsLockTimestamp = timestamp
      return false
    }
    guard rawKeyCode == 255 else {
      return false
    }
    let primaryTimestamp = lastCapturedPrimaryCapsLockTimestamp
    lastCapturedPrimaryCapsLockTimestamp = 0
    guard primaryTimestamp > 0,
          timestamp >= primaryTimestamp,
          timestamp - primaryTimestamp <= 250_000_000 else {
      return false
    }
    traceRemoteInput(
      .captureCompanion,
      count: Int((timestamp - primaryTimestamp) / 1_000_000))
    return true
  }

  func isReleaseHotkey(type: CGEventType, event: CGEvent) -> Bool {
    guard releaseHotkey.lowercased() == "ctrl+alt+esc",
          type == .keyDown else {
      return false
    }
    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    let flags = event.flags
    return keyCode == 53 &&
      flags.contains(.maskControl) &&
      flags.contains(.maskAlternate)
  }

  func isLockHotkey(type: CGEventType, event: CGEvent) -> Bool {
    guard type == .keyDown, let lockHotkey else {
      return false
    }
    return lockHotkey.matches(
      keyCode: event.getIntegerValueField(.keyboardEventKeycode),
      flags: event.flags)
  }

  func captureActivationCrossing(
    type: CGEventType,
    event: CGEvent
  ) -> CaptureCrossing? {
    switch type {
    case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
      let point = event.location
      let deltaX = event.getIntegerValueField(.mouseEventDeltaX)
      let deltaY = event.getIntegerValueField(.mouseEventDeltaY)
      let previousPoint = CGPoint(
        x: point.x - CGFloat(deltaX),
        y: point.y - CGFloat(deltaY))
      let routes = captureRoutes.isEmpty ? [CaptureRoute(
        routeId: captureRouteId,
        sourceDisplayId: captureDisplayId,
        sourceEdge: captureEdge,
        sourceSegmentStart: captureSegmentStart,
        sourceSegmentEnd: captureSegmentEnd)] : captureRoutes
      return resolveCaptureCrossing(
        previousPoint: previousPoint,
        currentPoint: point,
        routes: routes)
    default:
      return nil
    }
  }

  func isEdgeActivationEvent(type: CGEventType, event: CGEvent) -> Bool {
    return captureActivationCrossing(type: type, event: event) != nil
  }

  func applyCaptureRoute(_ route: CaptureRoute) {
    captureRouteId = route.routeId
    captureDisplayId = route.sourceDisplayId
    captureEdge = route.sourceEdge
    captureSegmentStart = route.sourceSegmentStart
    captureSegmentEnd = route.sourceSegmentEnd
  }

  func resolveCaptureCrossing(
    previousPoint: CGPoint,
    currentPoint: CGPoint,
    routes: [CaptureRoute]
  ) -> CaptureCrossing? {
    let candidates = routes.compactMap { route in
      captureCrossing(
        route: route,
        previousPoint: previousPoint,
        currentPoint: currentPoint,
        routes: routes)
    }
    return rankedCaptureCrossing(candidates)
  }

  func captureCrossing(
    route: CaptureRoute,
    previousPoint: CGPoint,
    currentPoint: CGPoint,
    routes: [CaptureRoute]
  ) -> CaptureCrossing? {
    let bounds = screenBounds(displayId: route.sourceDisplayId) ??
      virtualDisplayBounds()
    let line = edgeLine(bounds: bounds, edge: route.sourceEdge)
    let deltaX = currentPoint.x - previousPoint.x
    let deltaY = currentPoint.y - previousPoint.y
    guard deltaX != 0 || deltaY != 0,
          let t = intersectionParameter(
            edge: route.sourceEdge,
            line: line,
            previousPoint: previousPoint,
            deltaX: deltaX,
            deltaY: deltaY),
          t >= 0,
          t <= 1 else {
      return nil
    }
    let normalMotion = edgeNormalMotion(
      edge: route.sourceEdge,
      deltaX: deltaX,
      deltaY: deltaY)
    guard normalMotion > 0 else {
      return nil
    }
    let intersection = CGPoint(
      x: previousPoint.x + deltaX * t,
      y: previousPoint.y + deltaY * t)
    let coordinate = axisCoordinate(point: intersection, edge: route.sourceEdge)
    guard segmentContains(
      coordinate: coordinate,
      start: route.sourceSegmentStart,
      end: route.sourceSegmentEnd,
      displayId: route.sourceDisplayId,
      edge: route.sourceEdge,
      captureRoutes: routes) else {
      return nil
    }
    let length = route.sourceSegmentEnd - route.sourceSegmentStart
    guard length > 0 else {
      return nil
    }
    let edgeUnit = min(1, max(0, (coordinate - route.sourceSegmentStart) / length))
    return CaptureCrossing(
      route: route,
      edgeUnit: edgeUnit,
      strictSegmentHit: coordinate > route.sourceSegmentStart &&
        coordinate < route.sourceSegmentEnd,
      normalMotion: normalMotion,
      travelToIntersection: hypot(
        intersection.x - previousPoint.x,
        intersection.y - previousPoint.y))
  }

  func rankedCaptureCrossing(_ candidates: [CaptureCrossing]) -> CaptureCrossing? {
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
      return lhs.route.routeId < rhs.route.routeId
    }.first
  }

  /// The cursor is the main thread's ([captureCursorHidden] too: showing
  /// a remote device's pointer here unhides it there). Capture asks for it
  /// to be hidden and shown in order, so the two stay balanced.
  func hideCaptureCursorIfNeeded() {
    DispatchQueue.main.async { [weak self] in
      guard let self = self, !self.captureCursorHidden else {
        return
      }
      NSCursor.hide()
      self.captureCursorHidden = true
    }
  }

  func showCaptureCursorIfNeeded() {
    // A cursor warp can briefly suppress hardware motion. Resume it before
    // showing the local cursor, even if release raced the queued hide.
    CGAssociateMouseAndMouseCursorPosition(boolean_t(1))
    DispatchQueue.main.async { [weak self] in
      guard let self = self, self.captureCursorHidden else {
        return
      }
      NSCursor.unhide()
      self.captureCursorHidden = false
    }
  }

  func pinCaptureCursorIfNeeded(type: CGEventType) {
    switch type {
    case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
      moveCaptureCursorToLocalEdge()
    default:
      break
    }
  }

  func captureRearmMotion(type: CGEventType, event: CGEvent) -> Bool {
    switch type {
    case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
      let bounds = captureBounds()
      let horizontalDistance = min(32, max(4, bounds.width / 4))
      let verticalDistance = min(32, max(4, bounds.height / 4))
      switch captureEdge {
      case "left":
        return event.location.x >= bounds.minX + horizontalDistance
      case "top":
        return event.location.y >= bounds.minY + verticalDistance
      case "bottom":
        return event.location.y <= bounds.maxY - verticalDistance
      default:
        return event.location.x <= bounds.maxX - horizontalDistance
      }
    default:
      return false
    }
  }

  func moveCaptureCursorToLocalEdge(edgeUnit: CGFloat? = nil) {
    let bounds = captureBounds()
    let currentPoint = CGEvent(source: nil)?.location ?? CGPoint(
      x: bounds.midX,
      y: bounds.midY)
    let inset: CGFloat = 2
    var x = min(bounds.maxX - inset, max(bounds.minX + inset, currentPoint.x))
    var y = min(bounds.maxY - inset, max(bounds.minY + inset, currentPoint.y))
    if hasCaptureSegment() {
      let unit: CGFloat
      if let edgeUnit = edgeUnit {
        unit = clampedUnit(edgeUnit)
      } else {
        unit = edgeUnitForPoint(
          currentPoint,
          edge: captureEdge,
          segmentStart: captureSegmentStart,
          segmentEnd: captureSegmentEnd)
      }
      let coordinate = segmentCoordinate(
        edgeUnit: unit,
        segmentStart: captureSegmentStart,
        segmentEnd: captureSegmentEnd)
      if captureEdge == "left" || captureEdge == "right" {
        y = min(bounds.maxY - inset, max(bounds.minY + inset, coordinate))
      } else {
        x = min(bounds.maxX - inset, max(bounds.minX + inset, coordinate))
      }
    }
    let point: CGPoint
    switch captureEdge {
    case "left":
      point = CGPoint(x: bounds.minX + inset, y: y)
    case "top":
      point = CGPoint(x: x, y: bounds.minY + inset)
    case "bottom":
      point = CGPoint(x: x, y: bounds.maxY - inset)
    case "right":
      fallthrough
    default:
      point = CGPoint(x: bounds.maxX - inset, y: y)
    }
    CGWarpMouseCursorPosition(point)
  }

  func emitCaptureRelease(reason: String) {
    let sessionId = captureSessionId
    let edgeUnit = captureEdgeUnitForCurrentPoint()
    guard !sessionId.isEmpty else {
      return
    }
    stopCapture()
    emitRelease(sessionId: sessionId, reason: reason, edgeUnit: edgeUnit)
  }

  func captureEdgeUnitForCurrentPoint() -> CGFloat {
    guard hasCaptureSegment() else {
      return 0
    }
    let point = CGEvent(source: nil)?.location ?? CGPoint.zero
    return edgeUnitForPoint(
      point,
      edge: captureEdge,
      segmentStart: captureSegmentStart,
      segmentEnd: captureSegmentEnd)
  }
}

/// When [event] came from the input device, on the wall clock: the time
/// the system stamped on it, so that waiting for this thread before the tap
/// ran is counted too. The stamp is nanoseconds since boot on some systems
/// and mach ticks on others; whichever reads as under ten seconds old is
/// taken, and the time now when neither does.
func eventWallMicros(_ event: CGEvent) -> Int64 {
  let now = Int64(Date().timeIntervalSince1970 * 1_000_000)
  let stamp = event.timestamp
  let limit: UInt64 = 10_000_000_000
  guard stamp > 0 else { return now }
  let uptime = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
  if stamp <= uptime && uptime - stamp < limit {
    return now - Int64((uptime - stamp) / 1000)
  }
  let ticks = mach_absolute_time()
  if stamp <= ticks && ticks - stamp < limit {
    let age = (ticks - stamp) * UInt64(machTimebase.numer)
      / UInt64(machTimebase.denom)
    if age < limit {
      return now - Int64(age / 1000)
    }
  }
  return now
}

private let machTimebase: mach_timebase_info_data_t = {
  var info = mach_timebase_info_data_t()
  mach_timebase_info(&info)
  return info
}()

let remoteInputShortcutEventMarker: Int64 = 0x57484953504552
let remoteInputLocalPasteEventMarker: Int64 = 0x57484953505653

/// Ends an event tap for good. One that is only turned off and let go of
/// stays registered with the system until the app quits; invalidating its
/// port is what removes it. That waits for the run loop's next pass, because
/// a shortcut stops capture from inside the tap's own callback.
func removeEventTap(
  _ tap: CFMachPort,
  source: CFRunLoopSource?,
  from runLoop: CFRunLoop
) {
  CGEvent.tapEnable(tap: tap, enable: false)
  if let source {
    CFRunLoopRemoveSource(runLoop, source, .commonModes)
  }
  CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) {
    CFMachPortInvalidate(tap)
  }
  CFRunLoopWakeUp(runLoop)
}

func remoteInputEventMask(for type: CGEventType) -> CGEventMask {
  return CGEventMask(1) << CGEventMask(type.rawValue)
}

let remoteInputCaptureEventMask: CGEventMask = [
  CGEventType.mouseMoved,
  CGEventType.leftMouseDragged,
  CGEventType.rightMouseDragged,
  CGEventType.otherMouseDragged,
  CGEventType.leftMouseDown,
  CGEventType.leftMouseUp,
  CGEventType.rightMouseDown,
  CGEventType.rightMouseUp,
  CGEventType.otherMouseDown,
  CGEventType.otherMouseUp,
  CGEventType.scrollWheel,
  CGEventType.keyDown,
  CGEventType.keyUp,
  CGEventType.flagsChanged,
].reduce(CGEventMask(0)) { mask, type in
  mask | remoteInputEventMask(for: type)
}

let remoteInputEventCallback: CGEventTapCallBack = {
  _, type, event, userInfo in
  guard let userInfo = userInfo else {
    return Unmanaged.passUnretained(event)
  }
  let plugin = Unmanaged<RemoteInputPlugin>
    .fromOpaque(userInfo)
    .takeUnretainedValue()
  if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
    plugin.reenableTap(type: type, shortcut: false)
    return Unmanaged.passUnretained(event)
  }
  return plugin.handleEvent(type: type, event: event)
    ? nil
    : Unmanaged.passUnretained(event)
}

let remoteInputShortcutSuppressionCallback: CGEventTapCallBack = {
  _, type, event, userInfo in
  if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
    if let userInfo = userInfo {
      Unmanaged<RemoteInputPlugin>.fromOpaque(userInfo).takeUnretainedValue()
        .reenableTap(type: type, shortcut: true)
    }
    return Unmanaged.passUnretained(event)
  }
  if event.getIntegerValueField(.eventSourceUserData) ==
      remoteInputShortcutEventMarker {
    traceRemoteInput(.shortcutFiltered, count: Int(type.rawValue))
    return nil
  }
  return Unmanaged.passUnretained(event)
}
