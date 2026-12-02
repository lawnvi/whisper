import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:whisper/helper/screenshot_shortcut.dart';
import 'package:whisper/remote_input/remote_input_workspace_coordinator.dart';

/// Where the system-wide shortcut is registered. [register] says whether the
/// system took it: another program may hold it.
abstract class RemoteInputLockHotKeyRegistry {
  /// False where an ordinary program cannot ask for a global shortcut at all.
  bool get supported;

  Future<bool> register(
    ScreenshotShortcut shortcut,
    Future<void> Function() onPressed,
  );

  Future<void> unregister();
}

class HotKeyManagerLockRegistry implements RemoteInputLockHotKeyRegistry {
  HotKey? _hotKey;

  /// Linux Wayland has no shortcut an ordinary program can ask for.
  @override
  bool get supported =>
      (Platform.isMacOS || Platform.isWindows || Platform.isLinux) &&
      !(Platform.isLinux &&
          (Platform.environment['XDG_SESSION_TYPE'] == 'wayland' ||
              Platform.environment.containsKey('WAYLAND_DISPLAY')));

  @override
  Future<bool> register(
    ScreenshotShortcut shortcut,
    Future<void> Function() onPressed,
  ) async {
    final key = physicalKeyFor(shortcut.key);
    if (!supported || key == null) return false;
    final hotKey = HotKey(
      key: key,
      modifiers: <HotKeyModifier>[
        if (shortcut.control) HotKeyModifier.control,
        if (shortcut.alt) HotKeyModifier.alt,
        if (shortcut.shift) HotKeyModifier.shift,
        if (shortcut.meta) HotKeyModifier.meta,
      ],
      scope: HotKeyScope.system,
    );
    try {
      await hotKeyManager.register(
        hotKey,
        keyDownHandler: (_) => unawaited(onPressed()),
      );
      _hotKey = hotKey;
      return true;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> unregister() async {
    final hotKey = _hotKey;
    _hotKey = null;
    if (hotKey == null) return;
    try {
      await hotKeyManager.unregister(hotKey);
    } on PlatformException {
      // The process may be shutting down after the native registrar is gone.
    }
  }

  /// The key a [ScreenshotShortcut] names: a letter, a digit or F1 to F12.
  @visibleForTesting
  static PhysicalKeyboardKey? physicalKeyFor(String key) {
    if (key.isEmpty) return null;
    final unit = key.codeUnitAt(0);
    final int? usage;
    if (key.length == 1 && unit >= 0x41 && unit <= 0x5a) {
      usage = 0x00070004 + unit - 0x41;
    } else if (key.length == 1 && unit >= 0x31 && unit <= 0x39) {
      usage = 0x0007001e + unit - 0x31;
    } else if (key == '0') {
      usage = 0x00070027;
    } else if (key.startsWith('F')) {
      final number = int.tryParse(key.substring(1));
      usage = number == null || number < 1 || number > 12
          ? null
          : 0x0007003a + number - 1;
    } else {
      usage = null;
    }
    return usage == null ? null : PhysicalKeyboardKey.findKeyByCode(usage);
  }
}

/// The shortcut that keeps the pointer on this device, and takes the lock off
/// again; the user can change it (Settings). It is held only while a workspace
/// is live, so nobody who does not share a keyboard loses a global shortcut to
/// it.
///
/// While capture is armed its keyboard hook sees the keys before the system
/// does, and swallows them when the pointer is at a shared edge or on another
/// device (measured on Windows: docs/records/2026-12-02-lock-hotkey-vs-keyboard-hook.md).
/// So capture recognises this shortcut itself too, from [publish], and says
/// `lock` when it is pressed; the system shortcut is what works the rest of the
/// time, and always for unlocking, as nothing is captured then.
class RemoteInputLockHotKey extends ChangeNotifier {
  RemoteInputLockHotKey({
    required Listenable changes,
    required bool Function() live,
    required bool Function() locked,
    required Future<bool> Function(bool locked) setLocked,
    required this.macOS,
    this.windows = false,
    RemoteInputLockHotKeyRegistry? registry,
    Future<String?> Function()? load,
    Future<void> Function(String value)? save,
    void Function(String spec)? publish,
  }) : _changes = changes,
       _live = live,
       _locked = locked,
       _setLocked = setLocked,
       _registry = registry ?? HotKeyManagerLockRegistry(),
       _load = load ?? (() async => null),
       _save = save ?? ((_) async {}),
       _publish = publish;

  static const defaultShortcut = ScreenshotShortcut(
    key: 'L',
    control: true,
    alt: true,
  );

  static const _preferencesKey = 'remote_input_lock_shortcut_v1';

  static final RemoteInputLockHotKey shared = () {
    final workspace = RemoteInputWorkspaceCoordinator.shared;
    return RemoteInputLockHotKey(
      changes: workspace,
      live: () => workspace.isControllerLive,
      locked: () => workspace.snapshot.captureLocked,
      setLocked: workspace.setCaptureLocked,
      macOS: Platform.isMacOS,
      windows: Platform.isWindows,
      publish: (spec) => workspace.lockHotkey = spec,
      load: () async =>
          (await SharedPreferences.getInstance()).getString(_preferencesKey),
      save: (value) async {
        final saved = await (await SharedPreferences.getInstance()).setString(
          _preferencesKey,
          value,
        );
        if (!saved) throw StateError('Unable to save lock shortcut');
      },
    );
  }();

  final bool macOS;
  final bool windows;
  final Listenable _changes;
  final bool Function() _live;
  final bool Function() _locked;
  final Future<bool> Function(bool locked) _setLocked;
  final RemoteInputLockHotKeyRegistry _registry;
  final Future<String?> Function() _load;
  final Future<void> Function(String value) _save;
  final void Function(String spec)? _publish;
  Future<void> _applying = Future<void>.value();
  bool _started = false;
  bool _registered = false;
  bool _refused = false;

  ScreenshotShortcut shortcut = defaultShortcut;

  /// A new shortcut is being put in place.
  bool configuring = false;

  /// While a shortcut is being recorded the one that is set must not act.
  bool shortcutsPaused = false;

  /// In the platform's own notation: ⌃⌥L, Ctrl+Alt+L.
  String get label => shortcut.label(macOS: macOS, windows: windows);

  /// The way capture is told: "ctrl+alt+l". Capture recognises the shortcut
  /// itself while it is armed, because there its hook sees the keys before the
  /// system shortcut does.
  @visibleForTesting
  static String specOf(ScreenshotShortcut shortcut) => <String>[
    if (shortcut.control) 'ctrl',
    if (shortcut.alt) 'alt',
    if (shortcut.shift) 'shift',
    if (shortcut.meta) 'meta',
    shortcut.key.toLowerCase(),
  ].join('+');

  /// The system has the shortcut, so it is worth telling the user about.
  bool get registered => _registered;

  /// False where there is no such thing as a global shortcut to ask for.
  bool get supported => _registry.supported;

  void start() {
    if (_started) return;
    _started = true;
    _changes.addListener(_sync);
    _publish?.call(specOf(shortcut));
    unawaited(_enqueue(_loadSaved));
    _sync();
  }

  Future<void> stop() {
    if (!_started) return _applying;
    _started = false;
    _changes.removeListener(_sync);
    return _enqueue(_release);
  }

  Future<bool> toggle() async {
    if (shortcutsPaused) return false;
    return _setLocked(!_locked());
  }

  /// Makes [candidate] the shortcut. Throws a [PlatformException]:
  /// `shortcut-invalid` for a combination that can not be used (the caller
  /// knows which others are taken), `shortcut-unavailable` when the system
  /// would not give it, in which case the old one stays.
  Future<void> configure(ScreenshotShortcut candidate) {
    if (!candidate.isValid || candidate.isQuickSendShortcut(macOS: macOS)) {
      return Future<void>.error(PlatformException(code: 'shortcut-invalid'));
    }
    if (configuring) {
      return Future<void>.error(PlatformException(code: 'shortcut-busy'));
    }
    configuring = true;
    notifyListeners();
    return _enqueue(() => _configure(candidate)).whenComplete(() {
      configuring = false;
      notifyListeners();
    });
  }

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _applying.then((_) => operation());
    _applying = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  void _sync() => unawaited(_enqueue(_apply));

  Future<void> _loadSaved() async {
    try {
      final saved = await _load();
      if (saved == null) return;
      final candidate = ScreenshotShortcut.fromJson(
        jsonDecode(saved) as Map<String, dynamic>,
      );
      if (candidate.isQuickSendShortcut(macOS: macOS)) return;
      shortcut = candidate;
      _publish?.call(specOf(shortcut));
      notifyListeners();
    } catch (_) {
      // What was saved is unreadable: the default it is.
    }
  }

  Future<void> _apply() async {
    if (!_started) return;
    if (!_live()) {
      _refused = false;
      await _release();
      return;
    }
    // A refusal is not asked again until the workspace has been off.
    if (_registered || _refused) return;
    final taken = await _registry.register(shortcut, toggle);
    if (!_started || !_live()) {
      if (taken) await _registry.unregister();
      return;
    }
    _refused = !taken;
    _registered = taken;
    notifyListeners();
  }

  Future<void> _release() async {
    if (!_registered) return;
    _registered = false;
    await _registry.unregister();
    notifyListeners();
  }

  Future<void> _configure(ScreenshotShortcut candidate) async {
    if (candidate == shortcut) return;
    final held = _registered;
    final keep = held || (_started && _live());
    if (held) await _registry.unregister();
    Future<void> putBack() async {
      _registered = held && await _registry.register(shortcut, toggle);
    }

    // Registering is also how it is found out that the system would not give
    // it, so it is asked for even when nothing is shared now.
    if (!await _registry.register(candidate, toggle)) {
      await putBack();
      throw PlatformException(code: 'shortcut-unavailable');
    }
    try {
      await _save(jsonEncode(candidate.toJson()));
    } catch (_) {
      await _registry.unregister();
      await putBack();
      rethrow;
    }
    shortcut = candidate;
    _publish?.call(specOf(shortcut));
    if (keep) {
      _registered = true;
      _refused = false;
    } else {
      await _registry.unregister();
      _registered = false;
    }
  }
}
