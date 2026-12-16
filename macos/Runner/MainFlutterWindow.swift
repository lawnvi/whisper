import Cocoa
import QuickLookThumbnailing
import AVFoundation
import ApplicationServices
import CoreGraphics
import CoreMedia
import FlutterMacOS
import IOKit
import IOKit.hid
import IOKit.pwr_mgt
import OSLog
import ScreenCaptureKit
import window_manager
import desktop_multi_window

private let sandboxPreferencesMigrationKey =
  "WHISPER_SANDBOX_PREFERENCES_MIGRATED_V1"

private func migrateSandboxedPreferencesIfNeeded() {
  let defaults = UserDefaults.standard
  guard defaults.object(forKey: sandboxPreferencesMigrationKey) == nil,
        let bundleIdentifier = Bundle.main.bundleIdentifier else {
    return
  }
  defer {
    defaults.set(true, forKey: sandboxPreferencesMigrationKey)
  }

  let legacyURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Containers")
    .appendingPathComponent(bundleIdentifier)
    .appendingPathComponent("Data/Library/Preferences")
    .appendingPathComponent("\(bundleIdentifier).plist")
  guard let data = try? Data(contentsOf: legacyURL),
        let propertyList = try? PropertyListSerialization.propertyList(
          from: data,
          options: [],
          format: nil),
        let legacyPreferences = propertyList as? [String: Any] else {
    return
  }
  for (key, value) in legacyPreferences
  where key.hasPrefix("flutter") || key == "WHISPER_REMOTE_INPUT_TRACE" {
    defaults.set(value, forKey: key)
  }
}

/// What the desktop shows through: the material behind the redesigned UI's
/// sidebar. It takes no clicks, so they carry on to Flutter above it.
final class WindowMaterialView: NSVisualEffectView {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// A window over a whole screen, menu bar and all, that can take the keyboard
/// although it has no title bar: the screenshot overlay's.
final class CaptureCoverPanel: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// The tray panel's window. It comes up over an app in full screen without
/// making Whisper the active app, as menu bar panels do: activating Whisper
/// there left that space, and the panel never showed.
/// The app in front and its frontmost window: what a paste was asked for in.
/// Window numbers and owners need no screen recording permission.
func foregroundWindowToken() -> String? {
  guard let app = NSWorkspace.shared.frontmostApplication else {
    return nil
  }
  let pid = app.processIdentifier
  var number = 0
  let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
  if let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID)
      as? [[String: Any]] {
    // Front to back: the first ordinary window it owns is its front one.
    for info in windows {
      guard (info[kCGWindowOwnerPID as String] as? Int32) == pid,
            (info[kCGWindowLayer as String] as? Int) == 0 else {
        continue
      }
      number = info[kCGWindowNumber as String] as? Int ?? 0
      break
    }
  }
  return "\(pid):\(number)"
}

/// The folder a paste pressed in Finder now goes to: its front window's, or
/// the desktop. Finder says (insertion location), once the user lets Whisper
/// ask it; the first time macOS asks them. Nil when Finder is not in front or
/// can't be asked. Answers on the main queue.
func foregroundFolder(_ done: @escaping ([String: String]?) -> Void) {
  guard let app = NSWorkspace.shared.frontmostApplication,
        app.bundleIdentifier == "com.apple.finder" else {
    done(nil)
    return
  }
  let task = Process()
  task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
  task.arguments = [
    "-e", "tell application \"Finder\" to POSIX path of (insertion location as alias)",
  ]
  let output = Pipe()
  task.standardOutput = output
  task.standardError = FileHandle.nullDevice
  task.terminationHandler = { finished in
    let data = output.fileHandleForReading.readDataToEndOfFile()
    var answer: [String: String]?
    if finished.terminationStatus == 0,
       let text = String(data: data, encoding: .utf8)?
         .trimmingCharacters(in: .whitespacesAndNewlines),
       !text.isEmpty {
      let path = (text as NSString).standardizingPath
      answer = ["path": path, "name": FileManager.default.displayName(atPath: path)]
    }
    DispatchQueue.main.async { done(answer) }
  }
  do {
    try task.run()
  } catch {
    done(nil)
    return
  }
  // Finder busy or stuck: no folder rather than a paste that never ends.
  DispatchQueue.global().asyncAfter(deadline: .now() + 3) {
    if task.isRunning { task.terminate() }
  }
}

/// What holds the floating island's Flutter view, so the window can change
/// size around it.
final class IslandFrameView: NSView {}

final class IslandFrameController: NSViewController {
  override func loadView() {
    view = IslandFrameView(frame: .zero)
    view.wantsLayer = true
  }
}

final class TrayPanelWindow: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
}

/// The redesigned UI's tray panel: a window of its own, with its own engine,
/// that shows the desktop through a rounded material.
enum PanelMaterial {
  private static var channels: [FlutterMethodChannel] = []
  private static var coverPanel: CaptureCoverPanel?
  private static var coverOrigin: NSWindow?
  // The tray panel, and the plugin's window its view moved out of.
  private static var trayPanel: TrayPanelWindow?
  private static var trayOrigin: NSWindow?
  // Where the floating island hangs from: the top middle of a screen.
  private static var islandAnchor: NSPoint?

  static func register(with controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "com.vireen.whisper/window_theme",
      binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak controller] call, result in
      guard let controller = controller, let window = controller.view.window else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "becomeTrayPanel":
        // Before window_manager first looks: it keeps the window it finds.
        guard !(window is TrayPanelWindow) else {
          result(true)
          return
        }
        let panel = TrayPanelWindow(contentRect: window.frame,
          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.orderOut(nil)
        window.contentViewController = nil
        panel.contentViewController = controller
        trayPanel = panel
        trayOrigin = window
        result(true)
      case "showTrayPanel":
        // On whatever space is showing, a full-screen app's too, over it,
        // and taking the keyboard without making Whisper the active app.
        window.level = .statusBar
        window.collectionBehavior.formUnion([.canJoinAllSpaces, .fullScreenAuxiliary])
        if let panel = window as? NSPanel {
          panel.styleMask.insert(.nonactivatingPanel)
        }
        window.orderFrontRegardless()
        window.makeKey()
        window.makeFirstResponder(controller.view)
        result(true)
      case "becomeIsland":
        // The floating island: see-through, over everything, and never the
        // key window, so what the user types in stays in front.
        controller.backgroundColor = .clear
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.animationBehavior = .none
        window.level = .statusBar
        window.collectionBehavior = [
          .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary,
        ]
        if let panel = window as? NSPanel {
          panel.styleMask.insert(.nonactivatingPanel)
          panel.becomesKeyOnlyIfNeeded = true
        }
        // Flutter's view goes in a view of its own, which the window resizes
        // instead: placeIsland gives it one size and only moves it. Resizing
        // Flutter's view waits for a frame of the new size, and here that
        // frame does not come for a second, so the island stops mid-motion.
        if !(window.contentViewController is IslandFrameController) {
          // The holder keeps Flutter's controller (the window let go of it).
          let holder = IslandFrameController()
          holder.view.frame = NSRect(origin: .zero, size: window.contentLayoutRect.size)
          holder.addChild(controller)
          window.contentViewController = holder
          let view = controller.view
          view.autoresizingMask = []
          view.frame = holder.view.bounds
          holder.view.addSubview(view)
        }
        result(true)
      case "placeIsland":
        // Its top middle at the top middle of the screen with the pointer,
        // under the menu bar. Resized later, it keeps that point.
        let arguments = call.arguments as? [String: Any] ?? [:]
        let width = (arguments["width"] as? Double) ?? 0
        let height = (arguments["height"] as? Double) ?? 0
        if (arguments["rescreen"] as? Bool) == true || islandAnchor == nil {
          let mouse = NSEvent.mouseLocation
          let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
          if let visible = screen?.visibleFrame {
            islandAnchor = NSPoint(x: visible.midX, y: visible.maxY)
          }
        }
        guard let anchor = islandAnchor, width > 0, height > 0 else {
          result(false)
          return
        }
        // On screen unseen first: it shows once it has drawn at this size.
        if !window.isVisible {
          window.alphaValue = 0
          window.ignoresMouseEvents = true
          window.orderFrontRegardless()
        }
        let areaWidth = (arguments["areaWidth"] as? Double) ?? width
        let areaHeight = (arguments["areaHeight"] as? Double) ?? height
        let view = controller.view
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        window.setFrame(
          NSRect(x: (anchor.x - width / 2).rounded(), y: anchor.y - height,
                 width: width, height: height),
          display: true)
        if view.superview is IslandFrameView {
          // As big as the island gets, top middle on the window's top middle:
          // the window shows the part the island is in.
          let size = NSSize(width: areaWidth, height: areaHeight)
          if view.frame.size != size {
            view.setFrameSize(size)
          }
          view.setFrameOrigin(NSPoint(x: ((width - areaWidth) / 2).rounded(),
                                      y: height - areaHeight))
        }
        CATransaction.commit()
        result(true)
      case "showIsland":
        window.alphaValue = 1
        window.ignoresMouseEvents = false
        window.orderFrontRegardless()
        result(true)
      case "hideIsland":
        window.orderOut(nil)
        window.alphaValue = 0
        result(true)
      case "enablePanelMaterial":
        let radius = (call.arguments as? [String: Double])?["radius"] ?? 24
        controller.backgroundColor = .clear
        window.isOpaque = false
        window.backgroundColor = .clear
        let material = WindowMaterialView(frame: controller.view.bounds)
        material.material = .popover
        material.blendingMode = .behindWindow
        material.state = .active
        material.autoresizingMask = [.width, .height]
        material.maskImage = roundedMask(radius: radius)
        controller.view.addSubview(material, positioned: .below, relativeTo: nil)
        result(true)
      case "coverDisplay":
        let frame = (call.arguments as? [Double]) ?? []
        guard frame.count == 4 else { result(false); return }
        let rect = NSRect(x: frame[0], y: frame[1], width: frame[2], height: frame[3])
        // Its own panel, for the keyboard without taking the app in front out of
        // being in front, as the selection overlay does. The plugin's window has a
        // title bar and can't become one: the view moves over, before it has drawn
        // anything, for then this doesn't hold up the main thread.
        let panel = CaptureCoverPanel(contentRect: rect,
          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.animationBehavior = .none
        panel.hidesOnDeactivate = false
        panel.hasShadow = false
        panel.isOpaque = true
        panel.acceptsMouseMovedEvents = true
        window.orderOut(nil)
        window.contentViewController = nil
        panel.contentViewController = controller
        coverPanel = panel
        coverOrigin = window
        // Getting ready above the selection overlay, which keeps the mouse.
        panel.ignoresMouseEvents = true
        panel.alphaValue = 0
        panel.setFrame(rect, display: true)
        panel.orderFrontRegardless()
        result(true)
      case "revealCover":
        window.ignoresMouseEvents = false
        window.alphaValue = 1
        window.orderFrontRegardless()
        window.makeKey()
        window.makeFirstResponder(controller.view)
        result(true)
      case "hideCover":
        window.orderOut(nil)
        window.alphaValue = 0
        result(true)
      case "closeCover":
        // A whole engine is not kept for long for what is done now and then.
        result(true)
        DispatchQueue.main.async {
          coverPanel?.orderOut(nil)
          coverPanel?.contentViewController = nil
          coverPanel = nil
          coverOrigin?.close()
          coverOrigin = nil
          channels.removeAll { $0 === channel }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    channels.append(channel)
  }

  private static func roundedMask(radius: Double) -> NSImage {
    let side = radius * 2 + 1
    let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
      NSColor.black.setFill()
      NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
      return true
    }
    image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
    image.resizingMode = .stretch
    return image
  }
}

class MainFlutterWindow: NSWindow {
  /// AppKit keeps clicks in the title bar's band to itself, for moving the
  /// window, even once that band is transparent and Flutter draws the toolbar
  /// there. So with the material on, the window is not movable except while
  /// window_manager's drag area is actually moving it. Setting this only while
  /// a click is handled does not work: it takes effect a turn of the run loop
  /// later.
  override func performDrag(with event: NSEvent) {
    guard windowMaterial != nil else {
      super.performDrag(with: event)
      return
    }
    isMovable = true
    super.performDrag(with: event)
    DispatchQueue.main.async { [weak self] in
      self?.isMovable = false
    }
  }

  var windowMaterial: WindowMaterialView?
  private var windowResizeObservers: [NSObjectProtocol] = []
  private var titleBarFrameObservers: [NSObjectProtocol] = []
  private weak var watchedTitleBarContainer: NSView?
  private var isLayingOutTrafficLights = false
  private var windowThemeChannel: FlutterMethodChannel?
  private var fileManagerChannel: FlutterMethodChannel?
  private var desktopQuickSendChannel: FlutterMethodChannel?
  private var systemPowerChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    migrateSandboxedPreferencesIfNeeded()
    // Dart's main() gets the launch arguments, as on Windows and Linux
    // (e.g. --hidden when started at login).
    let project = FlutterDartProject()
    project.dartEntrypointArguments = Array(CommandLine.arguments.dropFirst())
      .filter { !$0.hasPrefix("-psn_") }
    let flutterViewController = FlutterViewController(project: project)
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    FilePromiseProgress.install()
    FolderPromises.install()
    RegisterGeneratedPlugins(registry: flutterViewController)
    FlutterMultiWindowPlugin.setOnWindowCreatedCallback { controller in
      RegisterGeneratedPlugins(registry: controller)
      PanelMaterial.register(with: controller)
    }
    AudioSharePlugin.register(
      with: flutterViewController.registrar(forPlugin: "AudioSharePlugin"))
    RemoteInputPlugin.register(
      with: flutterViewController.registrar(forPlugin: "RemoteInputPlugin"))
    DesktopClipboardImagePlugin.register(
      with: flutterViewController.registrar(forPlugin: "DesktopClipboardImagePlugin"))
    ScreenshotPlugin.register(
      with: flutterViewController.registrar(forPlugin: "ScreenshotPlugin"))
    MacPermissionsPlugin.register(
      with: flutterViewController.registrar(forPlugin: "MacPermissionsPlugin"))
    registerWindowThemeChannel(with: flutterViewController)
    registerFileManagerChannel(with: flutterViewController)
    registerDesktopQuickSendChannel(with: flutterViewController)
    registerSystemPowerChannel(with: flutterViewController)
    FolderPromises.shared.attach(
      channel: FlutterMethodChannel(
        name: "com.vireen.whisper/folder_promises",
        binaryMessenger: flutterViewController.engine.binaryMessenger))

    super.awakeFromNib()
  }

  private func registerSystemPowerChannel(with controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "com.vireen.whisper/system_power",
      binaryMessenger: controller.engine.binaryMessenger)
    SystemPowerBridge.shared.attach(channel: channel)
    systemPowerChannel = channel
  }

  private func registerDesktopQuickSendChannel(with controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "com.vireen.whisper/desktop_quick_send",
      binaryMessenger: controller.engine.binaryMessenger)
    DesktopQuickSendBridge.shared.attach(channel: channel)
    desktopQuickSendChannel = channel
  }

  private func registerWindowThemeChannel(with controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "com.vireen.whisper/window_theme",
      binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      if self?.handleWindowMaterialCall(call, result: result) == true {
        return
      }
      if call.method == "foregroundWindow" {
        result(foregroundWindowToken())
        return
      }
      if call.method == "foregroundFolder" {
        foregroundFolder { result($0) }
        return
      }
      guard call.method == "setBrightness" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let arguments = call.arguments as? [String: Any],
            let brightness = arguments["brightness"] as? String,
            brightness == "light" || brightness == "dark" else {
        result(
          FlutterError(
            code: "invalid_brightness",
            message: "Expected light or dark brightness",
            details: nil))
        return
      }
      let backgroundARGB = (arguments["backgroundColor"] as? NSNumber)?.uint32Value
      self?.applyWindowTheme(
        brightness: brightness,
        backgroundARGB: backgroundARGB)
      result(nil)
    }
    windowThemeChannel = channel
  }

  /// The redesigned UI's window, asked for from Dart so the old UI's window
  /// stays exactly as it was. Returns whether it handled [call].
  private func handleWindowMaterialCall(
    _ call: FlutterMethodCall, result: @escaping FlutterResult
  ) -> Bool {
    switch call.method {
    case "enableWindowMaterial":
      result(enableWindowMaterial())
      return true
    case "videoThumbnail":
      videoThumbnail(call, result: result)
      return true
    case "clipboardIsSensitive":
      // Password managers mark what they copy; it must not be remembered.
      let types = NSPasteboard.general.types ?? []
      result(types.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")))
      return true
    case "setWindowMaterialVisible":
      windowMaterial?.isHidden = (call.arguments as? Bool) != true
      result(nil)
      return true
    default:
      return false
    }
  }

  /// A frame of a video and how long it is, or nil for what the system cannot
  /// read. Far lighter than decoding it with a whole player in this process.
  private func videoThumbnail(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let path = (call.arguments as? [String: Any])?["path"] as? String else {
      result(nil)
      return
    }
    DispatchQueue.global(qos: .utility).async {
      let asset = AVURLAsset(url: URL(fileURLWithPath: path))
      let generator = AVAssetImageGenerator(asset: asset)
      generator.appliesPreferredTrackTransform = true
      generator.maximumSize = CGSize(width: 512, height: 512)
      var reply: [String: Any]?
      if let image = try? generator.copyCGImage(at: .zero, actualTime: nil),
        let data = NSBitmapImageRep(cgImage: image).representation(
          using: .jpeg, properties: [.compressionFactor: 0.8])
      {
        reply = [
          "bytes": FlutterStandardTypedData(bytes: data),
          "seconds": asset.duration.seconds.isFinite ? asset.duration.seconds : 0,
        ]
      }
      DispatchQueue.main.async { result(reply) }
    }
  }

  /// Puts the system material under a transparent Flutter view and the traffic
  /// lights where the sidebar wants them. Call after window_manager has hidden
  /// the title bar.
  private func enableWindowMaterial() -> Bool {
    guard let flutter = contentViewController as? FlutterViewController else {
      return false
    }
    if windowMaterial != nil { return true }
    flutter.backgroundColor = .clear
    isOpaque = false
    backgroundColor = .clear
    if #available(macOS 11.0, *) {
      titlebarSeparatorStyle = .none
    }

    let material = WindowMaterialView(frame: flutter.view.bounds)
    material.material = .sidebar
    material.blendingMode = .behindWindow
    material.state = .followsWindowActiveState
    material.autoresizingMask = [.width, .height]
    flutter.view.addSubview(material, positioned: .below, relativeTo: nil)
    windowMaterial = material
    isMovable = false

    layoutTrafficLights()
    keepTrafficLightsInPlace()
    for name in [
      NSWindow.didResizeNotification,
      NSWindow.didEndLiveResizeNotification,
      NSWindow.didExitFullScreenNotification,
    ] {
      windowResizeObservers.append(
        NotificationCenter.default.addObserver(
          forName: name, object: self, queue: .main
        ) { [weak self] _ in
          self?.keepTrafficLightsInPlace()
          self?.layoutTrafficLights()
        })
    }
    return true
  }

  /// AppKit puts the title bar's frames back whenever it retiles it, a change
  /// of appearance for one, and leaves the buttons where they were: 1 pt over
  /// the window's top edge. Rather than list what can cause that, watch them.
  private func keepTrafficLightsInPlace() {
    guard let titleBar = standardWindowButton(.closeButton)?.superview,
          let container = titleBar.superview,
          container !== watchedTitleBarContainer else { return }
    watchedTitleBarContainer = container
    titleBarFrameObservers.forEach(NotificationCenter.default.removeObserver)
    titleBarFrameObservers = [container, titleBar].map { view in
      view.postsFrameChangedNotifications = true
      return NotificationCenter.default.addObserver(
        forName: NSView.frameDidChangeNotification, object: view, queue: nil
      ) { [weak self] _ in
        self?.layoutTrafficLights()
      }
    }
  }

  /// DESIGN: 16 from the window's edge, on the toolbar's midline (52 tall). The
  /// title bar's container only spans the lights, so the rest of the toolbar,
  /// which Flutter draws under it, still gets its clicks.
  private func layoutTrafficLights() {
    guard !isLayingOutTrafficLights,
          !styleMask.contains(.fullScreen),
          let close = standardWindowButton(.closeButton),
          let mini = standardWindowButton(.miniaturizeButton),
          let zoom = standardWindowButton(.zoomButton),
          let titleBar = close.superview,
          let container = titleBar.superview else { return }
    isLayingOutTrafficLights = true
    defer { isLayingOutTrafficLights = false }
    let toolbarHeight: CGFloat = 52
    let inset: CGFloat = 16
    let gap = mini.frame.minX - close.frame.minX
    let width = inset * 2 + gap * 2 + zoom.frame.width
    container.frame = NSRect(
      x: 0, y: frame.height - toolbarHeight, width: width, height: toolbarHeight)
    titleBar.frame = container.bounds
    for (index, button) in [close, mini, zoom].enumerated() {
      button.setFrameOrigin(
        NSPoint(
          x: inset + CGFloat(index) * gap,
          y: (toolbarHeight - button.frame.height) / 2))
    }
  }

  private func registerFileManagerChannel(with controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "com.vireen.whisper/file_manager",
      binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "trash":
        // Remote file manager: deletions go to the Trash, never for good.
        guard let arguments = call.arguments as? [String: Any],
              let path = arguments["path"] as? String, !path.isEmpty else {
          result(false)
          return
        }
        do {
          try FileManager.default.trashItem(
            at: URL(fileURLWithPath: path), resultingItemURL: nil)
          result(true)
        } catch {
          result(false)
        }
        return
      case "thumbnail":
        guard let arguments = call.arguments as? [String: Any],
              let path = arguments["path"] as? String, !path.isEmpty else {
          result(nil)
          return
        }
        let size = CGFloat((arguments["size"] as? NSNumber)?.doubleValue ?? 256)
        FileThumbnails.jpeg(path: path, size: size) { data in
          DispatchQueue.main.async {
            result(data.map { FlutterStandardTypedData(bytes: $0) })
          }
        }
        return
      case "revealFile":
        break
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      guard let arguments = call.arguments as? [String: Any],
            let path = arguments["path"] as? String,
            !path.isEmpty,
            FileManager.default.fileExists(atPath: path) else {
        result(false)
        return
      }
      let parentPath = URL(fileURLWithPath: path).deletingLastPathComponent().path
      let selected = NSWorkspace.shared.selectFile(
        path,
        inFileViewerRootedAtPath: parentPath)
      result(selected)
    }
    fileManagerChannel = channel
  }

  private func applyWindowTheme(brightness: String, backgroundARGB: UInt32?) {
    titlebarAppearsTransparent = true
    titleVisibility = .visible
    styleMask.remove(.fullSizeContentView)
    if let argb = backgroundARGB {
      backgroundColor = NSColor(
        srgbRed: CGFloat((argb >> 16) & 0xFF) / 255.0,
        green: CGFloat((argb >> 8) & 0xFF) / 255.0,
        blue: CGFloat(argb & 0xFF) / 255.0,
        alpha: CGFloat((argb >> 24) & 0xFF) / 255.0)
    } else {
      backgroundColor = brightness == "dark" ? .black : .white
    }
    isOpaque = true

    if let displayName = Bundle.main.object(
      forInfoDictionaryKey: "CFBundleDisplayName") as? String,
      !displayName.isEmpty {
      title = displayName
    }
  }

  override public func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
      super.order(place, relativeTo: otherWin)
      hiddenWindowAtLaunch()
  }
}

// IOMessage.h defines these as macros, which Swift does not import.
private let systemPowerCanSleepMessage: UInt32 = 0xE000_0270
private let systemPowerWillSleepMessage: UInt32 = 0xE000_0280
private let systemPowerHasPoweredOnMessage: UInt32 = 0xE000_0300

/// Tells Dart when the system sleeps and wakes. A sleeping Mac keeps its
/// sockets open without answering them, so sleep is held until Dart has let
/// its peers go.
final class SystemPowerBridge: NSObject {
  static let shared = SystemPowerBridge()

  // Sleep goes ahead after this long even if Dart has not answered.
  private let sleepHold: TimeInterval = 2
  private var channel: FlutterMethodChannel?
  private var rootDomain: io_connect_t = 0
  private var notificationPort: IONotificationPortRef?
  private var notifier: io_object_t = 0
  private var asleep = false

  func attach(channel: FlutterMethodChannel) {
    self.channel = channel
    guard rootDomain == 0 else {
      return
    }
    rootDomain = IORegisterForSystemPower(
      Unmanaged.passUnretained(self).toOpaque(),
      &notificationPort,
      systemPowerCallback,
      &notifier)
    guard rootDomain != 0, let port = notificationPort else {
      return
    }
    CFRunLoopAddSource(
      CFRunLoopGetMain(),
      IONotificationPortGetRunLoopSource(port).takeUnretainedValue(),
      .commonModes)
    NSWorkspace.shared.notificationCenter.addObserver(
      self,
      selector: #selector(screensDidWake),
      name: NSWorkspace.screensDidWakeNotification,
      object: nil)
  }

  fileprivate func handle(messageType: UInt32, argument: UnsafeMutableRawPointer?) {
    let notificationId = Int(bitPattern: argument)
    switch messageType {
    case systemPowerCanSleepMessage:
      // Only asks whether an idle sleep may start. Left unanswered, it stalls
      // that sleep for 30 seconds.
      IOAllowPowerChange(rootDomain, notificationId)
    case systemPowerWillSleepMessage:
      asleep = true
      holdSleep(notificationId: notificationId)
    case systemPowerHasPoweredOnMessage:
      // Maintenance wakes power the system on with the display still asleep
      // and are over within seconds, so peers stay away until the display
      // comes back.
      if CGDisplayIsAsleep(CGMainDisplayID()) == 0 {
        announceWake()
      }
    default:
      break
    }
  }

  private func holdSleep(notificationId: Int) {
    let rootDomain = self.rootDomain
    var allowed = false
    let allow = {
      guard !allowed else {
        return
      }
      allowed = true
      IOAllowPowerChange(rootDomain, notificationId)
    }
    guard let channel = channel else {
      allow()
      return
    }
    channel.invokeMethod("willSleep", arguments: nil) { _ in
      allow()
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + sleepHold, execute: allow)
  }

  @objc private func screensDidWake() {
    announceWake()
  }

  private func announceWake() {
    guard asleep else {
      return
    }
    asleep = false
    channel?.invokeMethod("didWake", arguments: nil)
  }
}

private let systemPowerCallback: IOServiceInterestCallback = {
  refcon, _, messageType, argument in
  guard let refcon = refcon else {
    return
  }
  Unmanaged<SystemPowerBridge>.fromOpaque(refcon).takeUnretainedValue()
    .handle(messageType: messageType, argument: argument)
}

/// QuickLook thumbnails for the remote file manager, as JPEG.
enum FileThumbnails {
  static func jpeg(path: String, size: CGFloat, completion: @escaping (Data?) -> Void) {
    let request = QLThumbnailGenerator.Request(
      fileAt: URL(fileURLWithPath: path),
      size: CGSize(width: size, height: size),
      scale: 1,
      representationTypes: .thumbnail)
    QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { thumbnail, _ in
      guard let image = thumbnail?.cgImage else {
        completion(nil)
        return
      }
      let data = NSMutableData()
      guard let destination = CGImageDestinationCreateWithData(
        data, "public.jpeg" as CFString, 1, nil)
      else {
        completion(nil)
        return
      }
      CGImageDestinationAddImage(
        destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
      completion(CGImageDestinationFinalize(destination) ? data as Data : nil)
    }
  }
}

/// The privacy permissions Whisper's features need, for Settings to show:
/// Accessibility (keyboard and mouse sharing, acting in streamed windows),
/// Screen & System Audio Recording (streaming windows out, playing this
/// Mac's sound elsewhere, screenshots) and System Audio Recording Only (a
/// streamed window's own sound). Asking shows the system's prompt where it
/// still can, else opens the pane where the switch is.
final class MacPermissionsPlugin: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.vireen.whisper/macos_permissions",
      binaryMessenger: registrar.messenger)
    registrar.addMethodCallDelegate(MacPermissionsPlugin(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "status":
      result(Self.status())
    case "request":
      let kind = (call.arguments as? [String: Any])?["kind"] as? String ?? ""
      Self.request(kind) { result(Self.status()) }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func status() -> [String: Any] {
    [
      "accessibility": AXIsProcessTrusted(),
      "screenRecording": CGPreflightScreenCaptureAccess(),
      "audioCapture": AudioCaptureAccess.status(),
    ]
  }

  private static func request(_ kind: String, done: @escaping () -> Void) {
    switch kind {
    case "accessibility":
      if !AXIsProcessTrusted() {
        // Puts Whisper in the list and offers to open it.
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
      } else {
        openPane("Privacy_Accessibility")
      }
      done()
    case "screenRecording":
      // The system prompts only the first time; the pane is where the
      // switch is after that (and to turn it off).
      if CGPreflightScreenCaptureAccess() || !CGRequestScreenCaptureAccess() {
        openPane("Privacy_ScreenCapture")
      }
      done()
    case "audioCapture":
      if AudioCaptureAccess.status() == "notAsked",
         AudioCaptureAccess.request({ _ in DispatchQueue.main.async(execute: done) }) {
        return
      }
      // System Audio Recording Only sits under Screen & System Audio
      // Recording.
      openPane("Privacy_ScreenCapture")
      done()
    default:
      done()
    }
  }

  private static func openPane(_ anchor: String) {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
      NSWorkspace.shared.open(url)
    }
  }
}

/// System Audio Recording Only (kTCCServiceAudioCapture), which process
/// taps need. There is no public API to read or ask for it; TCC's own is
/// looked up at run time ("unknown" when it is not there).
private enum AudioCaptureAccess {
  private typealias PreflightFn = @convention(c) (CFString, CFDictionary?) -> Int32
  private typealias RequestFn = @convention(c) (
    CFString, CFDictionary?, @escaping @convention(block) (Bool) -> Void
  ) -> Void

  private static let service = "kTCCServiceAudioCapture" as CFString
  private static let framework: UnsafeMutableRawPointer? = dlopen(
    "/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW)
  private static let preflight: PreflightFn? = framework
    .flatMap { dlsym($0, "TCCAccessPreflight") }
    .map { unsafeBitCast($0, to: PreflightFn.self) }
  private static let requestFn: RequestFn? = framework
    .flatMap { dlsym($0, "TCCAccessRequest") }
    .map { unsafeBitCast($0, to: RequestFn.self) }

  static func status() -> String {
    guard let preflight = preflight else { return "unknown" }
    switch preflight(service, nil) {
    case 0: return "granted"
    case 1: return "denied"
    default: return "notAsked"
    }
  }

  /// Shows the system's prompt; false if it cannot be asked.
  static func request(_ done: @escaping (Bool) -> Void) -> Bool {
    guard let requestFn = requestFn else { return false }
    requestFn(service, nil, done)
    return true
  }
}

/// A file dragged out of the file manager into Finder is written as it
/// arrives, and super_native_extensions publishes its progress for Finder to
/// draw on the file: the completed count in thousandths, but no total, so
/// Finder has no fraction to show. Such progress gets its total (and is said
/// to be received, as from another device) as it is published.
enum FilePromiseProgress {
  private static var installed = false

  static func install() {
    guard !installed,
      let original = class_getInstanceMethod(Progress.self, #selector(Progress.publish)),
      let replacement = class_getInstanceMethod(
        Progress.self, #selector(Progress.whisperPublishWithTotal))
    else { return }
    installed = true
    method_exchangeImplementations(original, replacement)
  }
}

extension Progress {
  @objc fileprivate func whisperPublishWithTotal() {
    if kind == .file, fileURL != nil, totalUnitCount == 0 {
      totalUnitCount = 1000
      fileOperationKind = .receiving
    }
    // Swapped: this calls the original publish.
    whisperPublishWithTotal()
  }
}

/// A folder dragged out of the file manager into Finder. super_native_extensions
/// only fulfils a promise with a plain file (it creates one where Finder
/// asks), so a provider promising a folder gets its delegate wrapped as it is
/// set: the folder is made where Finder asked, the file manager fetches the
/// other device's folder into it (`write`), and Finder draws the progress
/// the file manager reports on it (`progress`); Finder's stop is `cancel`.
final class FolderPromises: NSObject {
  static let shared = FolderPromises()
  static let folderType = "public.folder"
  fileprivate static var delegateKey = 0
  private static var installed = false

  private var channel: FlutterMethodChannel?
  private var progresses: [String: Progress] = [:]

  static func install() {
    guard !installed,
      let original = class_getInstanceMethod(
        NSFilePromiseProvider.self, #selector(setter: NSFilePromiseProvider.delegate)),
      let replacement = class_getInstanceMethod(
        NSFilePromiseProvider.self, #selector(NSFilePromiseProvider.whisperSetDelegate(_:)))
    else { return }
    installed = true
    method_exchangeImplementations(original, replacement)
  }

  func attach(channel: FlutterMethodChannel) {
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "progress",
        let arguments = call.arguments as? [String: Any],
        let id = arguments["id"] as? String,
        let fraction = arguments["fraction"] as? Double
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      if let progress = self?.progresses[id] {
        progress.completedUnitCount = Int64((min(max(fraction, 0), 1) * 1000).rounded())
      }
      result(nil)
    }
  }

  fileprivate func write(
    name: String, to url: URL, completion: @escaping (Error?) -> Void
  ) {
    guard let channel = channel else {
      completion(Self.error("the file manager is not running"))
      return
    }
    let folder = Self.freeURL(url)
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    } catch {
      completion(error)
      return
    }
    let id = UUID().uuidString
    let progress = Progress(parent: nil, userInfo: nil)
    progress.totalUnitCount = 1000
    progress.kind = .file
    progress.fileURL = folder
    progress.fileOperationKind = .receiving
    progress.isCancellable = true
    progress.cancellationHandler = { [weak self] in
      DispatchQueue.main.async {
        self?.channel?.invokeMethod("cancel", arguments: ["id": id])
      }
    }
    progress.publish()
    progresses[id] = progress
    channel.invokeMethod(
      "write", arguments: ["id": id, "name": name, "path": folder.path]
    ) { [weak self] result in
      self?.progresses.removeValue(forKey: id)?.unpublish()
      let failure: String?
      if let error = result as? FlutterError {
        failure = error.message ?? error.code
      } else if (result as AnyObject?) === FlutterMethodNotImplemented {
        failure = "not handled"
      } else {
        failure = nil
      }
      guard let failure = failure else {
        completion(nil)
        return
      }
      // Nothing came, or only part of it: the folder goes if it is empty.
      if (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.isEmpty == true {
        try? FileManager.default.removeItem(at: folder)
      }
      completion(Self.error(failure))
    }
  }

  /// [url], or "name 2", "name 3"… beside it when something has that name.
  private static func freeURL(_ url: URL) -> URL {
    let manager = FileManager.default
    guard manager.fileExists(atPath: url.path) else { return url }
    let parent = url.deletingLastPathComponent()
    let name = url.lastPathComponent
    var number = 2
    while true {
      let candidate = parent.appendingPathComponent("\(name) \(number)")
      if !manager.fileExists(atPath: candidate.path) {
        return candidate
      }
      number += 1
    }
  }

  private static func error(_ message: String) -> NSError {
    NSError(
      domain: "com.vireen.whisper.files", code: 1,
      userInfo: [NSLocalizedDescriptionKey: message])
  }
}

/// Stands in for the plugin's delegate on a provider promising a folder.
private final class FolderPromiseDelegate: NSObject, NSFilePromiseProviderDelegate {
  /// The provider holds its delegate weakly; this one holds the plugin's.
  private let original: AnyObject

  init(original: AnyObject) {
    self.original = original
  }

  func filePromiseProvider(
    _ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String
  ) -> String {
    if let delegate = original as? NSFilePromiseProviderDelegate {
      return delegate.filePromiseProvider(filePromiseProvider, fileNameForType: fileType)
    }
    let selector = #selector(
      NSFilePromiseProviderDelegate.filePromiseProvider(_:fileNameForType:))
    return original.perform(selector, with: filePromiseProvider, with: fileType)?
      .takeUnretainedValue() as? String ?? "Folder"
  }

  func filePromiseProvider(
    _ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL,
    completionHandler: @escaping (Error?) -> Void
  ) {
    FolderPromises.shared.write(
      name: url.lastPathComponent, to: url, completion: completionHandler)
  }

  func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue {
    .main
  }
}

extension NSFilePromiseProvider {
  @objc fileprivate func whisperSetDelegate(_ delegate: AnyObject?) {
    if let delegate = delegate, !(delegate is FolderPromiseDelegate),
      fileType == FolderPromises.folderType
    {
      let stand = FolderPromiseDelegate(original: delegate)
      objc_setAssociatedObject(
        self, &FolderPromises.delegateKey, stand, .OBJC_ASSOCIATION_RETAIN)
      // Swapped: this calls the original setter.
      whisperSetDelegate(stand)
      return
    }
    whisperSetDelegate(delegate)
  }
}
