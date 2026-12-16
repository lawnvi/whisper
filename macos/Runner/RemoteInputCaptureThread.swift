import CoreFoundation
import Foundation

/// The thread keyboard and mouse capture runs on, with a run loop of its
/// own for the event tap. On the main thread a captured event waited for
/// whatever the window was doing (Flutter's UI runs there too), and the
/// pointer on the other device stuttered. Everything capture keeps is read
/// and written on this thread; the main thread asks it with [sync].
final class RemoteInputCaptureThread: Thread {
  private var runLoop: CFRunLoop?
  private let ready = DispatchSemaphore(value: 0)
  private let startLock = NSLock()
  private var started = false

  override init() {
    super.init()
    name = "com.vireen.whisper.remote-input-capture"
    qualityOfService = .userInteractive
  }

  override func main() {
    runLoop = CFRunLoopGetCurrent()
    // Keeps the run loop running while no tap is on it.
    RunLoop.current.add(NSMachPort(), forMode: .default)
    ready.signal()
    while true {
      CFRunLoopRun()
    }
  }

  /// Runs [block] on this thread and waits for it. This thread never waits
  /// for the main one, so the main thread can wait for it.
  func sync<T>(_ block: @escaping () -> T) -> T {
    if Thread.current == self {
      return block()
    }
    startIfNeeded()
    var value: T?
    let done = DispatchSemaphore(value: 0)
    CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) {
      value = block()
      done.signal()
    }
    CFRunLoopWakeUp(runLoop)
    done.wait()
    return value!
  }

  private func startIfNeeded() {
    startLock.lock()
    defer { startLock.unlock() }
    guard !started else { return }
    started = true
    start()
    ready.wait()
  }
}

/// Where captured events go when the realtime isolate takes them directly
/// (`lib/remote_input/realtime/`): a callback it registers through
/// `ffiEntryPoints`, called on the capture thread. Without one they go
/// through the method channel, by the main thread, as before.
enum RemoteInputFfi {
  /// sequence, wall-clock micros, then one buffer holding the session id,
  /// the event type and the payload, of the three lengths given. The
  /// callback owns the buffer and frees it with [freeBuffer].
  typealias CaptureCallback = @convention(c) (
    Int64, Int64, UnsafeMutablePointer<UInt8>?, Int32, Int32, Int32
  ) -> Void

  private static let lock = NSLock()
  private static var captureCallback: CaptureCallback?
  static weak var plugin: RemoteInputPlugin?

  /// Null stops the calls; once this returns none is running.
  static let setCaptureCallback: @convention(c) (UnsafeRawPointer?) -> Void = {
    pointer in
    RemoteInputFfi.lock.lock()
    RemoteInputFfi.captureCallback = pointer.map {
      unsafeBitCast($0, to: CaptureCallback.self)
    }
    RemoteInputFfi.lock.unlock()
  }

  static let freeBuffer: @convention(c) (UnsafeMutableRawPointer?) -> Void = {
    pointer in
    free(pointer)
  }

  /// Injects one event on the calling thread (the realtime isolate's): one
  /// buffer holding the session id, the event type and the payload, of the
  /// three lengths given. 0 when done; 1 when it could not be.
  static let injectEvent: @convention(c) (
    UnsafePointer<UInt8>?, Int32, Int32, Int32, Int64
  ) -> Int32 = { buffer, sessionLength, typeLength, payloadLength, timestamp in
    guard let buffer, let plugin = RemoteInputFfi.plugin,
          sessionLength >= 0, typeLength >= 0, payloadLength >= 0 else {
      return 1
    }
    let session = Int(sessionLength), type = Int(typeLength)
    let sessionId = String(
      decoding: UnsafeBufferPointer(start: buffer, count: session),
      as: UTF8.self)
    let eventType = String(
      decoding: UnsafeBufferPointer(start: buffer + session, count: type),
      as: UTF8.self)
    let payload = Data(
      bytes: buffer + session + type,
      count: Int(payloadLength))
    return plugin.injectNow(
      sessionId: sessionId,
      eventType: eventType,
      payload: payload,
      timestampMicros: timestamp) == nil ? 0 : 1
  }

  /// False when nothing took it: the caller sends it the old way.
  static func deliver(
    sessionId: String,
    sequence: Int,
    timestampMicros: Int64,
    eventType: String,
    payload: Data
  ) -> Bool {
    lock.lock()
    defer { lock.unlock() }
    guard let callback = captureCallback else {
      return false
    }
    let session = Array(sessionId.utf8)
    let type = Array(eventType.utf8)
    let total = session.count + type.count + payload.count
    guard let buffer = malloc(max(total, 1))?.assumingMemoryBound(
      to: UInt8.self) else {
      return true
    }
    session.withUnsafeBufferPointer {
      if let base = $0.baseAddress { memcpy(buffer, base, session.count) }
    }
    type.withUnsafeBufferPointer {
      if let base = $0.baseAddress {
        memcpy(buffer + session.count, base, type.count)
      }
    }
    payload.withUnsafeBytes {
      if let base = $0.baseAddress {
        memcpy(buffer + session.count + type.count, base, payload.count)
      }
    }
    callback(
      Int64(sequence),
      timestampMicros,
      buffer,
      Int32(session.count),
      Int32(type.count),
      Int32(payload.count))
    return true
  }

  static func entryPoints() -> [String: Any] {
    func address<T>(_ function: T) -> Int {
      Int(bitPattern: unsafeBitCast(function, to: UnsafeRawPointer.self))
    }
    return [
      "version": 1,
      "setCaptureCallback": address(setCaptureCallback),
      "freeBuffer": address(freeBuffer),
      "injectEvent": address(injectEvent),
    ]
  }
}
