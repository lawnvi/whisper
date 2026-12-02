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
}) {
  final inputLock = lock ?? RemoteInputLockHotKey.shared;

  void pause(bool paused) {
    screenshot.shortcutsPaused = paused;
    inputLock.shortcutsPaused = paused;
  }

  Future<void> setScreenshot(ScreenshotShortcut candidate) async {
    if (inputLock.shortcut == candidate) {
      throw PlatformException(code: 'shortcut-invalid');
    }
    await screenshot.configure(candidate, enabled: true);
  }

  Future<void> setLock(ScreenshotShortcut candidate) async {
    if (screenshot.enabled && screenshot.shortcut == candidate) {
      throw PlatformException(code: 'shortcut-invalid');
    }
    await inputLock.configure(candidate);
  }

  void reset(
    Future<void> Function(ScreenshotShortcut) set,
    ScreenshotShortcut to,
  ) {
    unawaited(
      set(to).catchError(
        (Object error) => onError(
          error is PlatformException && error.code == 'shortcut-invalid'
              ? l10n.screenshotShortcutInvalid
              : l10n.screenshotShortcutFailed,
        ),
      ),
    );
  }

  Future<void> setScreenshotEnabled(bool enabled) async {
    try {
      await screenshot.initialize(l10n.screenshotCapture);
      await screenshot.configure(screenshot.shortcut, enabled: enabled);
    } catch (_) {
      onError(l10n.screenshotShortcutFailed);
    }
  }

  Widget recorder({
    required String title,
    required String label,
    required bool busy,
    required Future<void> Function(ScreenshotShortcut) onRecorded,
  }) => Align(
    alignment: Alignment.centerRight,
    widthFactor: 1,
    child: SettingsShortcutButton(
      label: label,
      title: title,
      busy: busy,
      onPause: pause,
      onRecorded: onRecorded,
      onError: onError,
    ),
  );

  Widget resetRow({
    required bool visible,
    required bool busy,
    required ScreenshotShortcut standard,
    required String label,
    required Future<void> Function(ScreenshotShortcut) set,
  }) => SettingsCollapse(
    visible: visible,
    child: SettingsRow(
      title: l10n.screenshotShortcutReset,
      onTap: busy ? null : () => reset(set, standard),
      trailing: SettingsDisclosure(value: label),
    ),
  );

  const standardLock = RemoteInputLockHotKey.defaultShortcut;
  return [
    AnimatedBuilder(
      animation: screenshot,
      builder: (context, _) => SettingsSwitchRow(
        title: l10n.shellSettingsScreenshotEnabled,
        value: screenshot.enabled,
        onChanged: screenshot.configuring
            ? null
            : (value) => unawaited(setScreenshotEnabled(value)),
      ),
    ),
    // The recorder only with the switch on, and saying so when the system
    // would not take the shortcut.
    AnimatedBuilder(
      animation: screenshot,
      builder: (context, _) => SettingsCollapse(
        visible: screenshot.enabled,
        child: SettingsRow(
          title: l10n.screenshotShortcutTitle,
          subtitle: screenshot.registered
              ? null
              : l10n.screenshotShortcutUnavailable,
          trailing: recorder(
            title: l10n.screenshotShortcutTitle,
            label: screenshot.shortcutLabel,
            busy: screenshot.configuring,
            onRecorded: setScreenshot,
          ),
        ),
      ),
    ),
    AnimatedBuilder(
      animation: screenshot,
      builder: (context, _) {
        final standard = ScreenshotShortcut.defaultFor(macOS: screenshot.macOS);
        return resetRow(
          visible: screenshot.enabled && screenshot.shortcut != standard,
          busy: screenshot.configuring,
          standard: standard,
          label: standard.label(
            macOS: screenshot.macOS,
            windows: screenshot.windows,
          ),
          set: setScreenshot,
        );
      },
    ),
    // Where an ordinary program can not ask for a global shortcut (Linux
    // Wayland) there is nothing to set: the button on the page is the way.
    if (inputLock.supported) ...[
      AnimatedBuilder(
        animation: inputLock,
        builder: (context, _) => SettingsRow(
          title: l10n.settingsInputLockShortcutTitle,
          trailing: recorder(
            title: l10n.settingsInputLockShortcutTitle,
            label: inputLock.label,
            busy: inputLock.configuring,
            onRecorded: setLock,
          ),
        ),
      ),
      AnimatedBuilder(
        animation: inputLock,
        builder: (context, _) => resetRow(
          visible: inputLock.shortcut != standardLock,
          busy: inputLock.configuring,
          standard: standardLock,
          label: standardLock.label(
            macOS: inputLock.macOS,
            windows: inputLock.windows,
          ),
          set: setLock,
        ),
      ),
    ],
  ];
}
