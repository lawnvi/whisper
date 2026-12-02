import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whisper/helper/remote_input_lock_hotkey.dart';
import 'package:whisper/helper/screenshot_shortcut.dart';

void main() {
  const custom = ScreenshotShortcut(key: 'K', control: true, shift: true);

  // A wrong key here registers a different shortcut than the one on screen,
  // and nothing says so.
  test('names the key a shortcut says', () {
    const key = HotKeyManagerLockRegistry.physicalKeyFor;
    expect(key('L'), PhysicalKeyboardKey.keyL);
    expect(key('Z'), PhysicalKeyboardKey.keyZ);
    expect(key('7'), PhysicalKeyboardKey.digit7);
    expect(key('0'), PhysicalKeyboardKey.digit0);
    expect(key('F1'), PhysicalKeyboardKey.f1);
    expect(key('F12'), PhysicalKeyboardKey.f12);
    expect(key('F13'), isNull);
    expect(key('AB'), isNull);
    expect(key(''), isNull);
  });

  group('RemoteInputLockHotKey', () {
    late ValueNotifier<bool> live;
    late bool locked;
    late List<bool> asked;
    late List<String> saved;
    late List<String> published;
    late _FakeRegistry registry;
    late RemoteInputLockHotKey hotKey;

    RemoteInputLockHotKey build({String? stored}) => RemoteInputLockHotKey(
      changes: live,
      live: () => live.value,
      locked: () => locked,
      setLocked: (value) async {
        asked.add(value);
        locked = value;
        return true;
      },
      macOS: false,
      registry: registry,
      load: () async => stored,
      save: (value) async => saved.add(value),
      publish: published.add,
    );

    setUp(() {
      live = ValueNotifier<bool>(false);
      locked = false;
      asked = <bool>[];
      saved = <String>[];
      published = <String>[];
      registry = _FakeRegistry();
      hotKey = build()..start();
    });

    tearDown(() => hotKey.stop());

    test('holds the shortcut only while a workspace is live', () async {
      await pumpEventQueue();
      expect(registry.held, isNull);

      live.value = true;
      await pumpEventQueue();
      expect(registry.held, RemoteInputLockHotKey.defaultShortcut);
      expect(hotKey.registered, isTrue);

      live.value = false;
      await pumpEventQueue();
      expect(registry.held, isNull);
      expect(hotKey.registered, isFalse);

      live.value = true;
      await pumpEventQueue();
      expect(registry.held, isNotNull);
    });

    test('does not keep asking for a shortcut the system refused', () async {
      registry.refuse.add(RemoteInputLockHotKey.defaultShortcut);
      live.value = true;
      await pumpEventQueue();
      live.notifyListeners();
      await pumpEventQueue();
      expect(registry.attempts, 1);
      expect(hotKey.registered, isFalse);

      registry.refuse.clear();
      live.value = false;
      await pumpEventQueue();
      live.value = true;
      await pumpEventQueue();
      expect(registry.attempts, 2);
      expect(hotKey.registered, isTrue);
    });

    test(
      'a workspace that ended while registering leaves nothing held',
      () async {
        registry.gate = Future<void>.delayed(const Duration(milliseconds: 20));
        live.value = true;
        await Future<void>.delayed(Duration.zero);
        live.value = false;
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(registry.held, isNull);
        expect(hotKey.registered, isFalse);
      },
    );

    test(
      'pressing it locks and unlocks, but not while one is recorded',
      () async {
        live.value = true;
        await pumpEventQueue();

        await registry.pressed!();
        await registry.pressed!();
        hotKey.shortcutsPaused = true;
        await registry.pressed!();

        expect(asked, [true, false]);
      },
    );

    test('a saved shortcut is the one that is registered', () async {
      await hotKey.stop();
      hotKey = build(stored: jsonEncode(custom.toJson()))..start();
      live.value = true;
      await pumpEventQueue();

      expect(hotKey.shortcut, custom);
      expect(registry.held, custom);
      expect(hotKey.label, 'Ctrl+Shift+K');
    });

    // Capture recognises the shortcut itself while it is armed, so it has to
    // know the one that is set, in the form its backends read.
    test('capture is told the shortcut that is set', () async {
      await pumpEventQueue();
      expect(published.last, 'ctrl+alt+l');

      await hotKey.configure(custom);
      expect(published.last, 'ctrl+shift+k');

      await hotKey.stop();
      published.clear();
      hotKey = build(stored: jsonEncode(custom.toJson()))..start();
      await pumpEventQueue();
      expect(published, ['ctrl+alt+l', 'ctrl+shift+k']);
    });

    test('a shortcut the system refused is not what capture is told', () async {
      await pumpEventQueue();
      registry.refuse.add(custom);

      await expectLater(
        hotKey.configure(custom),
        throwsA(isA<PlatformException>()),
      );

      expect(published.last, 'ctrl+alt+l');
    });

    test('a new shortcut replaces the held one and is kept', () async {
      live.value = true;
      await pumpEventQueue();

      await hotKey.configure(custom);

      expect(registry.held, custom);
      expect(hotKey.registered, isTrue);
      expect(hotKey.shortcut, custom);
      expect(saved.map((value) => jsonDecode(value)['key']), ['K']);
    });

    test(
      'one the system refuses leaves the old one held and unsaved',
      () async {
        live.value = true;
        await pumpEventQueue();
        registry.refuse.add(custom);

        await expectLater(
          hotKey.configure(custom),
          throwsA(
            isA<PlatformException>().having(
              (e) => e.code,
              'code',
              'shortcut-unavailable',
            ),
          ),
        );

        expect(registry.held, RemoteInputLockHotKey.defaultShortcut);
        expect(hotKey.registered, isTrue);
        expect(hotKey.shortcut, RemoteInputLockHotKey.defaultShortcut);
        expect(saved, isEmpty);
      },
    );

    test('with nothing shared it is only tried, not left held', () async {
      await hotKey.configure(custom);

      expect(registry.attempts, 1);
      expect(registry.held, isNull);
      expect(hotKey.registered, isFalse);
      expect(hotKey.shortcut, custom);

      registry.refuse.add(const ScreenshotShortcut(key: 'J', alt: true));
      await expectLater(
        hotKey.configure(const ScreenshotShortcut(key: 'J', alt: true)),
        throwsA(isA<PlatformException>()),
      );
      expect(hotKey.shortcut, custom);
    });

    test('a combination that is not a shortcut is turned down', () async {
      for (final bad in const [
        ScreenshotShortcut(key: 'K'),
        ScreenshotShortcut(key: '?', control: true),
        // The quick-send shortcut.
        ScreenshotShortcut(key: 'V', control: true, alt: true),
      ]) {
        await expectLater(
          hotKey.configure(bad),
          throwsA(
            isA<PlatformException>().having(
              (e) => e.code,
              'code',
              'shortcut-invalid',
            ),
          ),
        );
      }
      expect(registry.attempts, 0);
    });
  });
}

class _FakeRegistry implements RemoteInputLockHotKeyRegistry {
  final refuse = <ScreenshotShortcut>{};
  ScreenshotShortcut? held;
  int attempts = 0;
  Future<void>? gate;
  Future<void> Function()? pressed;

  @override
  bool get supported => true;

  @override
  Future<bool> register(
    ScreenshotShortcut shortcut,
    Future<void> Function() onPressed,
  ) async {
    attempts++;
    await gate;
    if (refuse.contains(shortcut)) return false;
    held = shortcut;
    pressed = onPressed;
    return true;
  }

  @override
  Future<void> unregister() async {
    held = null;
    pressed = null;
  }
}
