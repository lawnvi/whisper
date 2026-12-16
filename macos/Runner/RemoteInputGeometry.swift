import ApplicationServices
import Cocoa
import CoreGraphics
import FlutterMacOS
import IOKit
import IOKit.hid

/// Displays and their edges: bounds, segments of an edge, and where a
/// point lands on them.
extension RemoteInputPlugin {
  /// The desk's displays, from CoreGraphics so that capture and injection
  /// can ask off the main thread; Whisper's own virtual displays are left
  /// out, as in [deskScreens].
  func deskDisplayBounds() -> [CGRect] {
    var count: UInt32 = 0
    var ids = [CGDirectDisplayID](repeating: 0, count: 32)
    guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success
    else {
      return []
    }
    return ids.prefix(Int(count))
      .filter { CGDisplayVendorNumber($0) != 0x5748 }
      .map { CGDisplayBounds($0) }
  }

  func virtualDisplayBounds() -> CGRect {
    var bounds = CGRect.null
    for display in deskDisplayBounds() {
      bounds = bounds.union(display)
    }
    if bounds.isNull || bounds.isEmpty {
      return CGDisplayBounds(CGMainDisplayID())
    }
    return bounds
  }

  func displayTopology() -> [String: Any] {
    let displays = deskScreens.map { screen -> [String: Any] in
      let displayId = screenDisplayId(screen)
      let frame = cgDisplayBounds(displayId: displayId) ?? screen.frame
      return [
        "displayId": displayId,
        "name": screenName(screen),
        "x": Int(frame.origin.x.rounded()),
        "y": Int(frame.origin.y.rounded()),
        "width": max(1, Int(frame.width.rounded())),
        "height": max(1, Int(frame.height.rounded())),
        "scale": Double(screen.backingScaleFactor),
        "isPrimary": isMainDisplay(displayId: displayId, screen: screen)
      ]
    }
    return [
      "platform": "macos",
      "updatedAt": Int(Date().timeIntervalSince1970 * 1000),
      "displays": displays
    ]
  }

  func screenDisplayId(_ screen: NSScreen) -> String {
    if let number = screen.deviceDescription[
      NSDeviceDescriptionKey("NSScreenNumber")
    ] as? NSNumber {
      return "\(number.uint32Value)"
    }
    return "\(Int(screen.frame.origin.x)):\(Int(screen.frame.origin.y)):\(Int(screen.frame.width))x\(Int(screen.frame.height))"
  }

  func screenName(_ screen: NSScreen) -> String {
    if #available(macOS 10.15, *) {
      return screen.localizedName
    }
    return screenDisplayId(screen)
  }

  func cgDisplayBounds(displayId: String) -> CGRect? {
    guard let id = UInt32(displayId) else {
      return nil
    }
    let bounds = CGDisplayBounds(id)
    if bounds.isNull || bounds.isEmpty {
      return nil
    }
    return bounds
  }

  func isMainDisplay(displayId: String, screen: NSScreen) -> Bool {
    if let id = UInt32(displayId) {
      return CGDisplayIsMain(id) != 0
    }
    return screen.isEqual(NSScreen.main)
  }

  func screenBounds(displayId: String) -> CGRect? {
    guard !displayId.isEmpty else {
      return nil
    }
    if let bounds = cgDisplayBounds(displayId: displayId) {
      return bounds
    }
    // AppKit only on the main thread; capture has CoreGraphics' answer.
    guard Thread.isMainThread else {
      return nil
    }
    for screen in NSScreen.screens where screenDisplayId(screen) == displayId {
      return screen.frame
    }
    return nil
  }

  func captureBounds() -> CGRect {
    return screenBounds(displayId: captureDisplayId) ?? virtualDisplayBounds()
  }

  func injectionBounds() -> CGRect {
    return screenBounds(displayId: injectionDisplayId) ?? virtualDisplayBounds()
  }

  func hasCaptureSegment() -> Bool {
    return captureSegmentEnd > captureSegmentStart
  }

  func pointWithinCaptureSegments(
    _ point: CGPoint,
    tolerance: CGFloat = 0
  ) -> Bool {
    if captureSegments.isEmpty {
      return !hasCaptureSegment() || pointWithinSegment(
        point,
        edge: captureEdge,
        segmentStart: captureSegmentStart,
        segmentEnd: captureSegmentEnd,
        tolerance: tolerance)
    }
    let value = axisValue(point, edge: captureEdge)
    return captureSegments.contains { segment in
      value >= segment.start - tolerance && value <= segment.end + tolerance
    }
  }

  func hasInjectionSegment() -> Bool {
    return injectionSegmentEnd > injectionSegmentStart
  }

  func normalized(_ value: CGFloat, start: CGFloat, length: CGFloat) -> CGFloat {
    if length <= 0 {
      return 0
    }
    return clampedUnit((value - start) / length)
  }

  func clampedUnit(_ value: CGFloat) -> CGFloat {
    return min(1, max(0, value))
  }

  func axisValue(_ point: CGPoint, edge: String) -> CGFloat {
    if edge == "left" || edge == "right" {
      return point.y
    }
    return point.x
  }

  func segmentCoordinate(
    edgeUnit: CGFloat,
    segmentStart: CGFloat,
    segmentEnd: CGFloat
  ) -> CGFloat {
    return segmentStart + (segmentEnd - segmentStart) * clampedUnit(edgeUnit)
  }

  func pointWithinSegment(
    _ point: CGPoint,
    edge: String,
    segmentStart: CGFloat,
    segmentEnd: CGFloat,
    tolerance: CGFloat = 0
  ) -> Bool {
    guard segmentEnd > segmentStart else {
      return true
    }
    let value = axisValue(point, edge: edge)
    return value >= segmentStart - tolerance && value <= segmentEnd + tolerance
  }

  func edgeUnitForPoint(
    _ point: CGPoint,
    edge: String,
    segmentStart: CGFloat,
    segmentEnd: CGFloat
  ) -> CGFloat {
    guard segmentEnd > segmentStart else {
      return 0
    }
    return clampedUnit(
      (axisValue(point, edge: edge) - segmentStart) /
      (segmentEnd - segmentStart))
  }

  func edgePoint(
    bounds: CGRect,
    edge: String,
    edgeUnit: CGFloat,
    segmentStart: CGFloat,
    segmentEnd: CGFloat
  ) -> CGPoint {
    let inset: CGFloat = 2
    let coordinate = segmentCoordinate(
      edgeUnit: edgeUnit,
      segmentStart: segmentStart,
      segmentEnd: segmentEnd)
    switch edge {
    case "left":
      return CGPoint(
        x: bounds.minX + inset,
        y: min(bounds.maxY - inset, max(bounds.minY + inset, coordinate)))
    case "right":
      return CGPoint(
        x: bounds.maxX - inset,
        y: min(bounds.maxY - inset, max(bounds.minY + inset, coordinate)))
    case "top":
      return CGPoint(
        x: min(bounds.maxX - inset, max(bounds.minX + inset, coordinate)),
        y: bounds.minY + inset)
    case "bottom":
      return CGPoint(
        x: min(bounds.maxX - inset, max(bounds.minX + inset, coordinate)),
        y: bounds.maxY - inset)
    default:
      return CGPoint(
        x: bounds.minX + inset,
        y: min(bounds.maxY - inset, max(bounds.minY + inset, coordinate)))
    }
  }

  func edgeLine(bounds: CGRect, edge: String) -> CGFloat {
    switch edge {
    case "left":
      return bounds.minX
    case "top":
      return bounds.minY
    case "bottom":
      return max(bounds.minY, bounds.maxY - 1)
    default:
      return max(bounds.minX, bounds.maxX - 1)
    }
  }

  func intersectionParameter(
    edge: String,
    line: CGFloat,
    previousPoint: CGPoint,
    deltaX: CGFloat,
    deltaY: CGFloat
  ) -> CGFloat? {
    if edge == "left" || edge == "right" {
      return deltaX == 0 ? nil : (line - previousPoint.x) / deltaX
    }
    return deltaY == 0 ? nil : (line - previousPoint.y) / deltaY
  }

  func edgeNormalMotion(
    edge: String,
    deltaX: CGFloat,
    deltaY: CGFloat
  ) -> CGFloat {
    switch edge {
    case "left":
      return -deltaX
    case "top":
      return -deltaY
    case "bottom":
      return deltaY
    default:
      return deltaX
    }
  }

  func axisCoordinate(point: CGPoint, edge: String) -> CGFloat {
    return edge == "left" || edge == "right" ? point.y : point.x
  }

  func segmentContains(
    coordinate: CGFloat,
    start: CGFloat,
    end: CGFloat,
    displayId: String,
    edge: String,
    captureRoutes routes: [CaptureRoute]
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
      other.sourceDisplayId == displayId &&
        other.sourceEdge == edge &&
        other.sourceSegmentStart <= end &&
        other.sourceSegmentEnd > end
    }
  }
}
