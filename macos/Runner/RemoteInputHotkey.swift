import CoreGraphics

/// A shortcut as the capture tap recognises it, written the way Dart sends it:
/// modifiers and a key joined by "+", in lower case ("ctrl+alt+l",
/// "ctrl+shift+f5"). The key is a letter, a digit or F1 to F12. Anything else
/// is not a shortcut (`init` returns nil) and never matches.
///
/// Every modifier named has to be down; others being down as well does not
/// stop it, as with the exit shortcut. Keys are the keyboard's physical key
/// codes, which is what the system's own global shortcuts go by too.
struct RemoteInputHotkey {
  let control: Bool
  let alt: Bool
  let shift: Bool
  let meta: Bool
  let keyCode: Int64

  init?(_ text: String) {
    var control = false
    var alt = false
    var shift = false
    var meta = false
    var keyCode: Int64?
    for part in text.lowercased().split(separator: "+", omittingEmptySubsequences: false) {
      switch part {
      case "ctrl": control = true
      case "alt": alt = true
      case "shift": shift = true
      case "meta": meta = true
      default:
        guard let code = RemoteInputHotkey.keyCodes[String(part)] else { return nil }
        keyCode = code
      }
    }
    // A shortcut without a modifier would take a plain key from everyone.
    guard let keyCode, control || alt || meta else { return nil }
    self.control = control
    self.alt = alt
    self.shift = shift
    self.meta = meta
    self.keyCode = keyCode
  }

  func matches(keyCode: Int64, flags: CGEventFlags) -> Bool {
    return keyCode == self.keyCode &&
      (!control || flags.contains(.maskControl)) &&
      (!alt || flags.contains(.maskAlternate)) &&
      (!shift || flags.contains(.maskShift)) &&
      (!meta || flags.contains(.maskCommand))
  }

  private static let keyCodes: [String: Int64] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8,
    "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
    "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45,
    "m": 46,
    "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22, "7": 26, "8": 28,
    "9": 25, "0": 29,
    "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98,
    "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111,
  ]
}
