import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:whisper/helper/desktop_screenshot.dart';
import 'package:whisper/helper/remote_input_lock_hotkey.dart';
import 'package:whisper/helper/screenshot_shortcut.dart';
import 'package:whisper/l10n/app_localizations.dart';

import 'settings_controls.dart';

/// The rows of the global shortcuts (docs/design/surfaces.md「设置」): the
/// screenshot's, with its switch, and the keyboard and mouse lock's. Each can
/// be recorded and put back to what it was. The two give way to each other: a
/// combination on two features would be given to one of them by the system.
List<Widget> settingsShortcutRows({
  required AppLocalizations l10n,
  required DesktopScreenshotController screenshot,
  required ValueChanged<String> onError,
  RemoteInputLockHotKey? lock,
}) => _ShortcutRows(
  l10n,
  screenshot,
  lock ?? RemoteInputLockHotKey.shared,
  onError,
).rows();

typedef _Set = Future<void> Function(ScreenshotShortcut candidate);

class _ShortcutRows {
  const _ShortcutRows(this.l10n, this.screenshot, this.lock, this.onError);

  final AppLocalizations l10n;
  final DesktopScreenshotController screenshot;
  final RemoteInputLockHotKey lock;
  final ValueChanged<String> onError;

  List<Widget> rows() => [
    ..._screenshotRows(),
    // Where an ordinary program can not ask for a global shortcut (Linux
    // Wayland) there is nothing to set: the button on the page is the way.
    if (lock.supported) ..._lockRows(),
  ];

  // ---------------------------------------------------------- screenshot

  /// The switch, the recorder (only with the switch on, and saying so when the
  /// system would not take the shortcut) and the way back.
  List<Widget> _screenshotRows() => [
    AnimatedBuilder(
      animation: screenshot,
      builder: (context, _) => SettingsSwitchRow(
        title: l10n.shellSettingsScreenshotEnabled,
        value: screenshot.enabled,
        onChanged: screenshot.configuring
            ? null
            : (value) => unawaited(_setScreenshotEnabled(value)),
      ),
    ),
    AnimatedBuilder(
      animation: screenshot,
      builder: (context, _) => SettingsCollapse(
        visible: screenshot.enabled,
        child: SettingsRow(
          title: l10n.screenshotShortcutTitle,
          subtitle: screenshot.registered
              ? null
              : l10n.screenshotShortcutUnavailable,
          trailing: _recorder(
            title: l10n.screenshotShortcutTitle,
            label: screenshot.shortcutLabel,
            busy: screenshot.configuring,
            record: _setScreenshot,
          ),
        ),
      ),
    ),
    AnimatedBuilder(
      animation: screenshot,
      builder: (context, _) {
        final standard = ScreenshotShortcut.defaultFor(macOS: screenshot.macOS);
        return _resetRow(
          visible: screenshot.enabled && screenshot.shortcut != standard,
          busy: screenshot.configuring,
          standard: standard,
          label: standard.label(
            macOS: screenshot.macOS,
            windows: screenshot.windows,
          ),
          set: _setScreenshot,
        );
      },
    ),
  ];

  Future<void> _setScreenshotEnabled(bool enabled) async {
    try {
      await screenshot.initialize(l10n.screenshotCapture);
      await screenshot.configure(screenshot.shortcut, enabled: enabled);
    } catch (_) {
      onError(l10n.screenshotShortcutFailed);
    }
  }

  Future<void> _setScreenshot(ScreenshotShortcut candidate) async {
    if (lock.shortcut == candidate) _taken();
    await screenshot.configure(candidate, enabled: true);
  }

  // ---------------------------------------------------------------- lock

  List<Widget> _lockRows() {
    const standard = RemoteInputLockHotKey.defaultShortcut;
    return [
      AnimatedBuilder(
        animation: lock,
        builder: (context, _) => SettingsRow(
          title: l10n.settingsInputLockShortcutTitle,
          trailing: _recorder(
            title: l10n.settingsInputLockShortcutTitle,
            label: lock.label,
            busy: lock.configuring,
            record: _setLock,
          ),
        ),
      ),
      AnimatedBuilder(
        animation: lock,
        builder: (context, _) => _resetRow(
          visible: lock.shortcut != standard,
          busy: lock.configuring,
          standard: standard,
          label: standard.label(macOS: lock.macOS, windows: lock.windows),
          set: _setLock,
        ),
      ),
    ];
  }

  Future<void> _setLock(ScreenshotShortcut candidate) async {
    if (screenshot.enabled && screenshot.shortcut == candidate) _taken();
    await lock.configure(candidate);
  }

  // -------------------------------------------------------------- shared

  /// The other one has it.
  Never _taken() => throw PlatformException(code: 'shortcut-invalid');

  /// While one is recorded neither may act: pressing the one that is set
  /// would do what it does instead of being recorded.
  void _pause(bool paused) {
    screenshot.shortcutsPaused = paused;
    lock.shortcutsPaused = paused;
  }

  Widget _recorder({
    required String title,
    required String label,
    required bool busy,
    required _Set record,
  }) => Align(
    alignment: Alignment.centerRight,
    widthFactor: 1,
    child: SettingsShortcutButton(
      label: label,
      title: title,
      busy: busy,
      onPause: _pause,
      onRecorded: record,
      onError: onError,
    ),
  );

  Widget _resetRow({
    required bool visible,
    required bool busy,
    required ScreenshotShortcut standard,
    required String label,
    required _Set set,
  }) => SettingsCollapse(
    visible: visible,
    child: SettingsRow(
      title: l10n.screenshotShortcutReset,
      onTap: busy ? null : () => _reset(set, standard),
      trailing: SettingsDisclosure(value: label),
    ),
  );

  void _reset(_Set set, ScreenshotShortcut to) => unawaited(
    set(to).catchError(
      (Object error) => onError(
        error is PlatformException && error.code == 'shortcut-invalid'
            ? l10n.screenshotShortcutInvalid
            : l10n.screenshotShortcutFailed,
      ),
    ),
  );
}
