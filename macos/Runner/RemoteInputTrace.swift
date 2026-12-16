import Foundation
import OSLog

/// Opt-in tracing of keyboard and mouse sharing (and system audio capture),
/// with `WHISPER_REMOTE_INPUT_TRACE=1`. Only event names and counts go in.
let privacyTraceLog = OSLog(
  subsystem: Bundle.main.bundleIdentifier ?? "com.vireen.whisper",
  category: "RemoteInput")

enum RemoteInputTraceEvent: String {
  // System audio capture, which shares this one opt-in sink.
  case audioCaptureAsleep = "audio_capture_asleep"
  case audioCaptureWoke = "audio_capture_woke"
  case audioCaptureStalled = "audio_capture_stalled"
  case audioCaptureRestarting = "audio_capture_restarting"
  case audioCaptureRestarted = "audio_capture_restarted"
  case audioCaptureRestartFailed = "audio_capture_restart_failed"
  case captureCompanion = "capture_companion"
  case capturePauseIgnored = "capture_pause_ignored"
  case captureSignal = "capture_signal"
  case eventDroppedInvalidData = "event_dropped_invalid_data"
  case eventDroppedSessionMismatch = "event_dropped_session_mismatch"
  case injectedEvent = "injected_event"
  case injectionCompanion = "injection_companion"
  case injectionSignal = "injection_signal"
  case injectionReleased = "injection_released"
  case injectionStarted = "injection_started"
  case injectionStopped = "injection_stopped"
  case shortcutFiltered = "shortcut_filtered"
  case shortcutPosted = "shortcut_posted"
  case tapReenabled = "tap_reenabled"
  case virtualCapsDown = "virtual_caps_down"
  case virtualCapsUp = "virtual_caps_up"
  case virtualKeyboardActivated = "virtual_keyboard_activated"
  case virtualKeyboardUnavailable = "virtual_keyboard_unavailable"
}

let remoteInputTraceEnabled =
  ProcessInfo.processInfo.environment["WHISPER_REMOTE_INPUT_TRACE"] == "1" ||
  UserDefaults.standard.bool(forKey: "WHISPER_REMOTE_INPUT_TRACE")

func traceRemoteInput(
  _ event: RemoteInputTraceEvent,
  count: Int = 0
) {
  guard remoteInputTraceEnabled else {
    return
  }
  os_log(
    "event=%{public}@ count=%{public}d",
    log: privacyTraceLog,
    type: .info,
    event.rawValue,
    count)
}
