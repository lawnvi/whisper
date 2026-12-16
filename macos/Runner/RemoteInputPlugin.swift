import ApplicationServices
import Cocoa
import CoreGraphics
import FlutterMacOS
import IOKit
import IOKit.hid

/// Keyboard and mouse sharing on macOS: the method channel, the state of
/// a capture or an injection, and the routes between displays. Capturing,
/// injecting, the virtual keyboard and the display geometry are extensions
/// in the files beside this one.
final class RemoteInputPlugin: NSObject, FlutterPlugin {
  struct CaptureRoute {
    let routeId: String
    let sourceDisplayId: String
    let sourceEdge: String
    let sourceSegmentStart: CGFloat
    let sourceSegmentEnd: CGFloat
  }

  struct InjectionRoute {
    let routeId: String
    let sourceDisplayId: String
    let sourceEdge: String
    let sinkDisplayId: String
    let sinkEdge: String
    let sinkSegmentStart: CGFloat
    let sinkSegmentEnd: CGFloat
    let sourceSegmentStart: CGFloat
    let sourceSegmentEnd: CGFloat
  }

  struct InjectionReleaseRoute {
    let routeId: String
    let sourceDisplayId: String
    let sourceEdge: String
    let sourceSegmentStart: CGFloat
    let sourceSegmentEnd: CGFloat
    let edgeUnit: CGFloat
  }

  struct CaptureCrossing {
    let route: CaptureRoute
    let edgeUnit: CGFloat
    let strictSegmentHit: Bool
    let normalMotion: CGFloat
    let travelToIntersection: CGFloat
  }

  struct InjectionReleaseCrossing {
    let route: InjectionRoute
    let edgeUnit: CGFloat
    let strictSegmentHit: Bool
    let normalMotion: CGFloat
    let travelToIntersection: CGFloat
  }

  let channel: FlutterMethodChannel
  /// Where capture runs and everything it keeps lives.
  let captureThread = RemoteInputCaptureThread()
  /// Held by whatever touches injection: the method channel on the main
  /// thread, or the realtime isolate's thread through [RemoteInputFfi].
  let injectionLock = NSRecursiveLock()
  var captureSessionId = ""
  var injectionSessionId = ""
  var manualInjection = false
  var captureEdge = "right"
  var captureRouteId = ""
  var captureDisplayId = ""
  var captureSegmentStart: CGFloat = 0
  var captureSegmentEnd: CGFloat = 0
  var captureSegments: [(start: CGFloat, end: CGFloat)] = []
  var captureRoutes: [CaptureRoute] = []
  var releaseHotkey = "ctrl+alt+esc"
  /// Keeps the pointer on this device rather than ending the sharing.
  var lockHotkey: RemoteInputHotkey?
  var captureActive = false
  var captureRequiresInteriorRearm = false
  var suppressLocalPasteKeyUp = false
  var eventTap: CFMachPort?
  var runLoopSource: CFRunLoopSource?
  var shortcutSuppressionEventTap: CFMachPort?
  var shortcutSuppressionRunLoopSource: CFRunLoopSource?
  var sequence = 0
  var captureActivationSequence = 0
  var captureCursorHidden = false
  var captureMouseButtons = 0
  var lastCapturedPrimaryCapsLockTimestamp: CGEventTimestamp = 0
  var injectedMouseButtons = 0
  var injectedMousePoint: CGPoint?
  var injectedMouseEnteredInterior = false
  var injectedScrollRemainderX: CGFloat = 0
  var injectedScrollRemainderY: CGFloat = 0
  var injectedLastClickButton = -1
  var injectedLastClickTimeMicros: Int64 = 0
  var injectedLastClickPoint = CGPoint.zero
  var injectedCurrentClickCount = 1
  var injectionDisplayId = ""
  var injectionEdge = ""
  var injectionRouteId = ""
  var injectionSegmentStart: CGFloat = 0
  var injectionSegmentEnd: CGFloat = 0
  var injectionRoutes: [InjectionRoute] = []
  var captureActivationEdgeUnit: CGFloat?
  var injectedKeyCodes: [Int] = []
  var injectedModifierFlags = CGEventFlags()
  var virtualKeyboardDevice: IOHIDUserDevice?
  let virtualKeyboardQueue = DispatchQueue(
    label: "com.vireen.whisper.virtual-keyboard")
  var suppressedAppCommandShortcutKeyCodes: [Int] = []
  var lastInjectedPrimaryCapsLockTimeMicros: Int64 = 0
  let keyboardEventSource = CGEventSource(stateID: .hidSystemState)
  var injectionDiagnosticCount = 0

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.vireen.whisper/remote_input",
      binaryMessenger: registrar.messenger)
    let instance = RemoteInputPlugin(channel: channel)
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
    RemoteInputFfi.plugin = self
  }

  /// Injects one event, on whichever thread holds [injectionLock]; the
  /// code of an error, nil when done.
  func injectNow(
    sessionId: String,
    eventType: String,
    payload: Data,
    timestampMicros: Int64
  ) -> String? {
    injectionLock.lock()
    defer { injectionLock.unlock() }
    if eventType == "textCommit" {
      guard manualInjection, sessionId == injectionSessionId,
            let object = try? JSONSerialization.jsonObject(with: payload),
            let data = object as? [String: Any], let text = data["text"] as? String,
            !text.isEmpty, text.utf8.count <= 4096, AXIsProcessTrusted() else {
        return "invalid-text-commit"
      }
      return injectUnicodeText(text) ? nil : "text-injection-failed"
    }
    injectEvent(
      sessionId: sessionId,
      eventType: eventType,
      payload: payload,
      timestampMicros: timestampMicros)
    return nil
  }

  deinit {
    if let virtualKeyboardDevice {
      IOHIDUserDeviceCancel(virtualKeyboardDevice)
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "startCapture":
      guard let args = call.arguments as? [String: Any],
            let sessionId = args["sessionId"] as? String else {
        result(FlutterError(
          code: "bad-arguments",
          message: "startCapture requires sessionId",
          details: nil))
        return
      }
      let edge = args["edge"] as? String ?? "right"
      let releaseHotkey = args["releaseHotkey"] as? String ?? "ctrl+alt+esc"
      let lockHotkey = args["lockHotkey"] as? String ?? ""
      let displayId = args["displayId"] as? String ?? ""
      let segmentStart = doubleValue(args["segmentStart"])
      let segmentEnd = doubleValue(args["segmentEnd"])
      let segments = captureSegments(from: args["segments"])
      let routes = captureRoutes(from: args["segments"])
      guard ensureAccessibilityPermission() else {
        openAccessibilitySettings()
        result(FlutterError(
          code: "remote-input-permission-denied",
          message: "需要在系统设置 > 隐私与安全性 > 辅助功能中允许 Whisper Dev，然后重启应用",
          details: nil))
        return
      }
      result(captureThread.sync {
        self.startCapture(
          sessionId: sessionId,
          edge: edge,
          displayId: displayId,
          segmentStart: segmentStart,
          segmentEnd: segmentEnd,
          segments: segments,
          routes: routes,
          releaseHotkey: releaseHotkey,
          lockHotkey: lockHotkey)
      })

    case "stopCapture":
      let sessionId = (call.arguments as? [String: Any])?["sessionId"]
        as? String
      captureThread.sync {
        if sessionId == self.captureSessionId {
          self.stopCapture()
        }
      }
      result(nil)

    case "injectEvent":
      guard let args = call.arguments as? [String: Any],
            let sessionId = args["sessionId"] as? String,
            let eventType = args["eventType"] as? String,
            let payload = payloadData(from: args["payload"]) else {
        result(FlutterError(
          code: "bad-arguments",
          message: "injectEvent requires sessionId, eventType, and payload",
          details: nil))
        return
      }
      if let code = injectNow(
        sessionId: sessionId,
        eventType: eventType,
        payload: payload,
        timestampMicros: int64Value(args["timestampMicros"])) {
        result(FlutterError(
          code: code,
          message: code == "text-injection-failed"
            ? "Text injection failed" : "Text injection unavailable",
          details: nil))
        return
      }
      result(nil)

    case "ffiEntryPoints":
      result(RemoteInputFfi.entryPoints())

    case "getDisplayTopology":
      result(displayTopology())

    case "startInjection", "updateInjectionRoutes", "stopInjection":
      injectionLock.lock()
      defer { injectionLock.unlock() }
      handleInjection(call, result: result)

    case "pauseCapture":
      guard let args = call.arguments as? [String: Any],
            let sessionId = args["sessionId"] as? String else {
        result(FlutterError(
          code: "bad-arguments",
          message: "pauseCapture requires sessionId",
          details: nil))
        return
      }
      let releaseSequence = args["releaseSequence"] as? Int ?? 0
      let releaseActivationSequence =
        args["releaseActivationSequence"] as? Int ?? 0
      let releaseEdgeUnit = doubleValue(args["releaseEdgeUnit"])
      let displayId = args["displayId"] as? String ?? ""
      let edge = args["edge"] as? String ?? ""
      let routeId = args["routeId"] as? String ?? ""
      let segmentStart = doubleValue(args["segmentStart"])
      let segmentEnd = doubleValue(args["segmentEnd"])
      captureThread.sync {
        self.pauseCapture(
          sessionId: sessionId,
          releaseSequence: releaseSequence,
          releaseActivationSequence: releaseActivationSequence,
          releaseEdgeUnit: releaseEdgeUnit,
          displayId: displayId,
          edge: edge,
          routeId: routeId,
          segmentStart: segmentStart,
          segmentEnd: segmentEnd)
      }
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// The injection calls, under [injectionLock].
  private func handleInjection(
    _ call: FlutterMethodCall,
    result: @escaping FlutterResult
  ) {
    switch call.method {
    case "startInjection":
      guard let args = call.arguments as? [String: Any],
            let sessionId = args["sessionId"] as? String else {
        result(FlutterError(
          code: "bad-arguments",
          message: "startInjection requires sessionId",
          details: nil))
        return
      }
      guard ensureAccessibilityPermission() else {
        openAccessibilitySettings()
        result(FlutterError(
          code: "remote-input-permission-denied",
          message: "需要在系统设置 > 隐私与安全性 > 辅助功能中允许 Whisper Dev，然后重启应用",
          details: nil))
        return
      }
      releaseInjectedMouseButtons()
      releaseInjectedKeys()
      releaseCommonModifierKeys()
      injectedMousePoint = nil
      injectedMouseEnteredInterior = false
      resetInjectedScrollState()
      resetInjectedClickState()
      injectedModifierFlags = []
      ensureVirtualKeyboardDevice()
      suppressedAppCommandShortcutKeyCodes = []
      lastInjectedPrimaryCapsLockTimeMicros = 0
      injectionDiagnosticCount = 0
      injectionSessionId = sessionId
      manualInjection = args["mode"] as? String == "manual"
      injectionDisplayId = args["displayId"] as? String ?? ""
      injectionEdge = args["edge"] as? String ?? ""
      injectionRouteId = ""
      injectionSegmentStart = doubleValue(args["segmentStart"])
      injectionSegmentEnd = doubleValue(args["segmentEnd"])
      injectionRoutes = injectionRoutes(from: args["mappings"])
      showCursorForRemoteInjection(at: nil)
      traceRemoteInput(.injectionStarted)
      emitDiagnostic(event: .injectionStarted)
      result(nil)

    case "updateInjectionRoutes":
      guard let args = call.arguments as? [String: Any],
            let sessionId = args["sessionId"] as? String,
            sessionId == injectionSessionId else {
        result(FlutterError(
          code: "bad-arguments",
          message: "updateInjectionRoutes requires the active sessionId",
          details: nil))
        return
      }
      injectionRoutes = injectionRoutes(from: args["mappings"])
      result(nil)

    case "stopInjection":
      if let args = call.arguments as? [String: Any],
         args["sessionId"] as? String == injectionSessionId {
        stopInjection()
      }
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func startCapture(
    sessionId: String,
    edge: String,
    displayId: String,
    segmentStart: CGFloat,
    segmentEnd: CGFloat,
    segments: [(start: CGFloat, end: CGFloat)],
    routes: [CaptureRoute],
    releaseHotkey: String,
    lockHotkey: String
  ) -> FlutterError? {
    stopCapture()
    captureSessionId = sessionId
    captureEdge = edge
    captureRouteId = ""
    captureDisplayId = displayId
    captureSegmentStart = segmentStart
    captureSegmentEnd = segmentEnd
    captureSegments = segments
    captureRoutes = routes
    self.releaseHotkey = releaseHotkey
    self.lockHotkey = RemoteInputHotkey(lockHotkey)
    captureActive = false
    captureRequiresInteriorRearm = false
    suppressLocalPasteKeyUp = false
    captureMouseButtons = 0
    sequence = 0
    captureActivationSequence = 0
    captureActivationEdgeUnit = nil
    lastCapturedPrimaryCapsLockTimestamp = 0

    let userInfo = Unmanaged.passUnretained(self).toOpaque()
    guard let tap = CGEvent.tapCreate(
      tap: .cgSessionEventTap,
      place: .headInsertEventTap,
      options: .defaultTap,
      eventsOfInterest: remoteInputCaptureEventMask,
      callback: remoteInputEventCallback,
      userInfo: userInfo) else {
      stopCapture()
      return FlutterError(
        code: "remote-input-capture-unavailable",
        message: "系统仍拒绝键鼠监听；如果辅助功能里已经显示允许，请关闭再打开 Whisper Dev 的辅助功能权限后重启应用，必要时同时检查输入监控权限",
        details: nil)
    }

    eventTap = tap
    let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
    runLoopSource = source
    CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    return nil
  }

  /// On the capture thread, like everything that touches capture.
  func stopCapture() {
    if let source = runLoopSource {
      CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
    }
    if let tap = eventTap {
      CGEvent.tapEnable(tap: tap, enable: false)
    }
    runLoopSource = nil
    eventTap = nil
    captureSessionId = ""
    captureDisplayId = ""
    captureRouteId = ""
    captureSegmentStart = 0
    captureSegmentEnd = 0
    captureSegments = []
    captureRoutes = []
    captureActive = false
    captureRequiresInteriorRearm = false
    suppressLocalPasteKeyUp = false
    captureActivationSequence = 0
    captureMouseButtons = 0
    captureActivationEdgeUnit = nil
    lastCapturedPrimaryCapsLockTimestamp = 0
    showCaptureCursorIfNeeded()
  }

  func stopInjection() {
    if !injectionSessionId.isEmpty {
      traceRemoteInput(.injectionStopped)
    }
    releaseInjectedMouseButtons()
    releaseInjectedKeys()
    releaseCommonModifierKeys()
    stopShortcutSuppressionTap()
    injectedMousePoint = nil
    injectedMouseEnteredInterior = false
    resetInjectedScrollState()
    resetInjectedClickState()
    injectedModifierFlags = []
    suppressedAppCommandShortcutKeyCodes = []
    lastInjectedPrimaryCapsLockTimeMicros = 0
    injectionDiagnosticCount = 0
    injectionSessionId = ""
    manualInjection = false
    injectionDisplayId = ""
    injectionEdge = ""
    injectionRouteId = ""
    injectionSegmentStart = 0
    injectionSegmentEnd = 0
    injectionRoutes = []
  }

  func pauseCapture(
    sessionId: String,
    releaseSequence: Int,
    releaseActivationSequence: Int,
    releaseEdgeUnit: CGFloat,
    displayId: String,
    edge: String,
    routeId: String,
    segmentStart: CGFloat,
    segmentEnd: CGFloat
  ) {
    guard sessionId == captureSessionId else {
      return
    }
    guard releaseActivationSequence <= 0 ||
          captureActivationSequence <= releaseActivationSequence else {
      traceRemoteInput(.capturePauseIgnored)
      return
    }
    captureActive = false
    captureRequiresInteriorRearm = true
    captureActivationSequence = 0
    captureMouseButtons = 0
    if !edge.isEmpty {
      applyCaptureRoute(CaptureRoute(
        routeId: routeId,
        sourceDisplayId: displayId,
        sourceEdge: edge,
        sourceSegmentStart: segmentStart,
        sourceSegmentEnd: segmentEnd))
    }
    moveCaptureCursorToLocalEdge(edgeUnit: releaseEdgeUnit)
    showCaptureCursorIfNeeded()
  }

  func payloadData(from value: Any?) -> Data? {
    if let typedData = value as? FlutterStandardTypedData {
      return typedData.data
    }
    if let data = value as? Data {
      return data
    }
    return nil
  }

  func doubleValue(_ value: Any?) -> CGFloat {
    if let number = value as? NSNumber {
      return CGFloat(number.doubleValue)
    }
    if let value = value as? Double {
      return CGFloat(value)
    }
    if let value = value as? Int {
      return CGFloat(value)
    }
    return 0
  }

  func captureSegments(from value: Any?) -> [(start: CGFloat, end: CGFloat)] {
    guard let items = value as? [Any] else {
      return []
    }
    return items.compactMap { item in
      guard let item = item as? [String: Any] else {
        return nil
      }
      let start = doubleValue(item["start"])
      let end = doubleValue(item["end"])
      return end > start ? (start: start, end: end) : nil
    }
  }

  func captureRoutes(from value: Any?) -> [CaptureRoute] {
    guard let items = value as? [Any] else {
      return []
    }
    return items.compactMap { item in
      guard let item = item as? [String: Any] else {
        return nil
      }
      let displayId = item["displayId"] as? String ?? ""
      let edge = item["edge"] as? String ?? ""
      let routeId = item["routeId"] as? String ?? ""
      let start = doubleValue(item["start"])
      let end = doubleValue(item["end"])
      guard !edge.isEmpty, end > start else {
        return nil
      }
      return CaptureRoute(
        routeId: routeId,
        sourceDisplayId: displayId,
        sourceEdge: edge,
        sourceSegmentStart: start,
        sourceSegmentEnd: end)
    }
  }

  func injectionRoutes(from value: Any?) -> [InjectionRoute] {
    guard let items = value as? [Any] else {
      return []
    }
    return items.compactMap { item in
      guard let item = item as? [String: Any] else {
        return nil
      }
      let sourceDisplayId = item["sourceDisplayId"] as? String ?? ""
      let sourceEdge = item["sourceEdge"] as? String ?? ""
      let routeId = item["routeId"] as? String ?? ""
      let sinkDisplayId = item["sinkDisplayId"] as? String ?? ""
      let sinkEdge = item["sinkEdge"] as? String ?? ""
      let sinkSegmentStart = doubleValue(item["sinkSegmentStart"])
      let sinkSegmentEnd = doubleValue(item["sinkSegmentEnd"])
      let sourceSegmentStart = doubleValue(item["sourceSegmentStart"])
      let sourceSegmentEnd = doubleValue(item["sourceSegmentEnd"])
      guard !sourceEdge.isEmpty,
            !sinkDisplayId.isEmpty,
            !sinkEdge.isEmpty,
            sinkSegmentEnd > sinkSegmentStart,
            sourceSegmentEnd > sourceSegmentStart else {
        return nil
      }
      return InjectionRoute(
        routeId: routeId,
        sourceDisplayId: sourceDisplayId,
        sourceEdge: sourceEdge,
        sinkDisplayId: sinkDisplayId,
        sinkEdge: sinkEdge,
        sinkSegmentStart: sinkSegmentStart,
        sinkSegmentEnd: sinkSegmentEnd,
        sourceSegmentStart: sourceSegmentStart,
        sourceSegmentEnd: sourceSegmentEnd)
    }
  }

  func intValue(_ value: Any?) -> Int {
    if let number = value as? NSNumber {
      return number.intValue
    }
    if let value = value as? Int {
      return value
    }
    return 0
  }

  func int64Value(_ value: Any?) -> Int64 {
    if let number = value as? NSNumber {
      return number.int64Value
    }
    if let value = value as? Int64 {
      return value
    }
    if let value = value as? Int {
      return Int64(value)
    }
    return 0
  }

  func boolValue(_ value: Any?) -> Bool {
    if let number = value as? NSNumber {
      return number.boolValue
    }
    if let value = value as? Bool {
      return value
    }
    return false
  }

  /// The screens keyboard and mouse sharing works with: Whisper's own
  /// virtual displays (a window shown on a phone) are not part of the desk.
  var deskScreens: [NSScreen] {
    NSScreen.screens.filter { screen in
      guard
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]
          as? CGDirectDisplayID
      else { return true }
      return CGDisplayVendorNumber(number) != 0x5748
    }
  }

  func emitInjectedDiagnostic() {
    guard remoteInputTraceEnabled, injectionDiagnosticCount < 80 else {
      return
    }
    injectionDiagnosticCount += 1
    traceRemoteInput(.injectedEvent, count: injectionDiagnosticCount)
    emitDiagnostic(event: .injectedEvent)
  }

  func emitDiagnostic(event: RemoteInputTraceEvent) {
    guard remoteInputTraceEnabled else {
      return
    }
    let arguments: [String: Any] = [
      "event": event.rawValue
    ]
    DispatchQueue.main.async { [channel] in
      channel.invokeMethod("onDiagnostic", arguments: arguments)
    }
  }

  func currentTimeMicros() -> Int64 {
    return Int64(Date().timeIntervalSince1970 * 1_000_000)
  }

  func ensureAccessibilityPermission() -> Bool {
    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    return AXIsProcessTrustedWithOptions(options)
  }

  func openAccessibilitySettings() {
    guard let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
      return
    }
    NSWorkspace.shared.open(url)
  }

  func emitRelease(
    sessionId: String,
    reason: String,
    edgeUnit: CGFloat,
    sourceEdgeUnit: Bool = false,
    routeId: String = "",
    sourceDisplayId: String = "",
    sourceEdge: String = "",
    sourceSegmentStart: CGFloat = 0,
    sourceSegmentEnd: CGFloat = 0
  ) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else {
        return
      }
      var arguments: [String: Any] = [
        "sessionId": sessionId,
        "reason": reason,
        "edgeUnit": Double(edgeUnit)
      ]
      if sourceEdgeUnit {
        arguments["sourceEdgeUnit"] = true
      }
      if !routeId.isEmpty {
        arguments["routeId"] = routeId
      }
      if !sourceDisplayId.isEmpty {
        arguments["sourceDisplayId"] = sourceDisplayId
      }
      if !sourceEdge.isEmpty {
        arguments["sourceEdge"] = sourceEdge
      }
      if sourceSegmentEnd > sourceSegmentStart {
        arguments["sourceSegmentStart"] = Int(sourceSegmentStart)
        arguments["sourceSegmentEnd"] = Int(sourceSegmentEnd)
      }
      self.channel.invokeMethod("onRelease", arguments: arguments)
    }
  }
}
