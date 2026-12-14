import CoreAudio
import CryptoKit
import Foundation
import Security

/// Core Audio devices by UID, hidden ones included.
enum AudioDevices {
  static func id(forUid uid: String) -> AudioDeviceID? {
    guard !uid.isEmpty else {
      return nil
    }
    var device = AudioDeviceID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    var cfUid = uid as CFString
    var status: OSStatus
    if #available(macOS 11.0, *) {
      var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyTranslateUIDToDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: 0)
      status = withUnsafePointer(to: &cfUid) { qualifier in
        AudioObjectGetPropertyData(
          AudioObjectID(kAudioObjectSystemObject), &address,
          UInt32(MemoryLayout<CFString>.size), qualifier, &size, &device)
      }
    } else {
      var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDeviceForUID,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: 0)
      status = withUnsafeMutablePointer(to: &cfUid) { uidPointer in
        withUnsafeMutablePointer(to: &device) { devicePointer in
          var translation = AudioValueTranslation(
            mInputData: UnsafeMutableRawPointer(uidPointer),
            mInputDataSize: UInt32(MemoryLayout<CFString>.size),
            mOutputData: UnsafeMutableRawPointer(devicePointer),
            mOutputDataSize: UInt32(MemoryLayout<AudioDeviceID>.size))
          var translationSize = UInt32(MemoryLayout<AudioValueTranslation>.size)
          return AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address,
            0, nil, &translationSize, &translation)
        }
      }
    }
    return status == noErr && device != kAudioObjectUnknown ? device : nil
  }
}

/// The Whisper Microphone driver (macos/WhisperMicrophone/), as Dart's
/// `VirtualMicrophone` sees it: another device's microphone is played into
/// its hidden feed and comes out of the microphone apps record from.
///
/// The driver ships inside the app and is installed into
/// /Library/Audio/Plug-Ins/HAL on request, with an administrator password.
/// The app's folder may be writable by any program of the user, so the copy
/// is checked in a folder only root can write, against the certificate the
/// running app itself is signed with, before it goes in.
enum VirtualMicrophone {
  static let feedUid = "com.vireen.whisper.microphone.feed"
  static let inputUid = "com.vireen.whisper.microphone"

  private static var bundledDriver: URL? {
    Bundle.main.url(forResource: "WhisperMicrophone", withExtension: "driver")
  }

  /// "on" when the driver runs, "off" when this app can install it, and
  /// "unsupported" when it carries none.
  static func state() -> String {
    if AudioDevices.id(forUid: feedUid) != nil {
      return "on"
    }
    return bundledDriver != nil && signingLeafHash() != nil ? "off" : "unsupported"
  }

  /// The output to play a microphone into, when the driver runs.
  static func feed() -> String? {
    AudioDevices.id(forUid: feedUid) != nil ? feedUid : nil
  }

  /// Whether an app records from the microphone; nil without the driver.
  static func inUse() -> Bool? {
    guard let device = AudioDevices.id(forUid: inputUid) else {
      return nil
    }
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: 0)
    var running: UInt32 = 0
    var size = UInt32(MemoryLayout<UInt32>.size)
    let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &running)
    return status == noErr ? running != 0 : nil
  }

  /// Installs or removes the driver. Asks for an administrator password and
  /// restarts Core Audio, which stops all sound for a moment. [done] runs on
  /// the main thread with the state after it, or an error code: "cancelled"
  /// when the password was refused, "unsupported", or "failed".
  static func setInstalled(
    _ install: Bool,
    prompt: String,
    done: @escaping (_ state: String?, _ error: String?) -> Void
  ) {
    guard let leaf = signingLeafHash(), let driver = bundledDriver else {
      done(nil, "unsupported")
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let status = runInstaller(
        mode: install ? "install" : "remove", driver: driver.path, leaf: leaf,
        prompt: prompt)
      // Core Audio comes back on its own a moment after the restart.
      let deadline = Date().addingTimeInterval(10)
      while status == 0 && (feed() != nil) != install && Date() < deadline {
        Thread.sleep(forTimeInterval: 0.2)
      }
      let installed = feed() != nil
      DispatchQueue.main.async {
        switch status {
        case 0 where installed == install:
          done(state(), nil)
        case 0:
          done(nil, "failed")
        case -128:
          done(nil, "cancelled")
        default:
          done(nil, "failed")
        }
      }
    }
  }

  // $1 the driver in the app, $2 the SHA-1 of the certificate that must
  // have signed it, $3 install or remove. Run as root.
  private static let installScript = """
    set -e
    dst=/Library/Audio/Plug-Ins/HAL/WhisperMicrophone.driver
    if [ "$3" = install ]; then
      stage=$(mktemp -d /private/tmp/whisper-microphone.XXXXXX)
      trap 'rm -rf "$stage"' EXIT
      ditto "$1" "$stage/WhisperMicrophone.driver"
      chown -R root:wheel "$stage"
      xattr -cr "$stage" || true
      codesign --verify --strict -R="certificate leaf = H\\"$2\\"" "$stage/WhisperMicrophone.driver"
      mkdir -p /Library/Audio/Plug-Ins/HAL
      rm -rf "$dst"
      mv "$stage/WhisperMicrophone.driver" "$dst"
    else
      rm -rf "$dst"
    fi
    launchctl kickstart -k system/com.apple.audio.coreaudiod 2>/dev/null || killall coreaudiod
    """

  /// 0 when it ran, -128 when the password dialog was cancelled.
  private static func runInstaller(
    mode: String, driver: String, leaf: String, prompt: String
  ) -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    process.arguments = [
      "-e", "on run argv",
      "-e", "do shell script \"/bin/sh -c \" & quoted form of (item 1 of argv)"
        + " & \" sh \" & quoted form of (item 2 of argv)"
        + " & \" \" & quoted form of (item 3 of argv)"
        + " & \" \" & quoted form of (item 4 of argv)"
        + " with prompt (item 5 of argv) with administrator privileges",
      "-e", "end run",
      installScript, driver, leaf, mode, prompt,
    ]
    let errors = Pipe()
    process.standardError = errors
    process.standardOutput = FileHandle.nullDevice
    do {
      try process.run()
    } catch {
      return 1
    }
    process.waitUntilExit()
    if process.terminationStatus == 0 {
      return 0
    }
    let message = String(
      data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    return message.contains("-128") ? -128 : process.terminationStatus
  }

  /// The SHA-1 of the certificate this running app is signed with: what the
  /// driver must be signed with too. Nil when ad-hoc signed.
  private static func signingLeafHash() -> String? {
    var code: SecCode?
    guard SecCodeCopySelf([], &code) == errSecSuccess, let code = code else {
      return nil
    }
    var staticCode: SecStaticCode?
    guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess,
          let staticCode = staticCode else {
      return nil
    }
    var info: CFDictionary?
    guard SecCodeCopySigningInformation(
            staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
            == errSecSuccess,
          let certificates = (info as NSDictionary?)?[kSecCodeInfoCertificates]
            as? [SecCertificate],
          let leaf = certificates.first else {
      return nil
    }
    let data = SecCertificateCopyData(leaf) as Data
    return Insecure.SHA1.hash(data: data).map { String(format: "%02x", $0) }.joined()
  }
}
