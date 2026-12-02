/// The one release hotkey every desktop capture backend recognises.
const String remoteInputReleaseHotkey = 'ctrl+alt+esc';

/// How the release hotkey is written on the keyboard in front of the user.
String remoteInputReleaseHotkeyLabel({required bool macOS}) =>
    macOS ? '⌃⌥Esc' : 'Ctrl+Alt+Esc';

/// The `reason` a capture backend gives when the lock shortcut was pressed:
/// keep the pointer here, as opposed to [remoteInputReleaseHotkey], which ends
/// the sharing. The backend has already stopped capturing when it says so.
const String remoteInputLockReleaseReason = 'lock';
