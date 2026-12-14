import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:whisper/cast_receiver/receiver_name.dart' as cast;
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/model/LocalDatabase.dart';

import 'helper.dart';
import 'ios_sandbox_path.dart';

class LocalSetting {
  // 创建一个私有的静态实例变量
  static final LocalSetting _singleton = LocalSetting._internal();

  // 私有构造函数，阻止类被直接实例化
  LocalSetting._internal();

  // 工厂构造函数，返回单例实例
  factory LocalSetting() {
    return _singleton;
  }

  final String _uuid = "_uuid";
  final String _name = "_name";
  final String _explicitDeviceName = "_explicit_device_name";
  final String _port = "_port";
  final String _isServer = "_is_server";
  final String _clipboard = "_clipboard";
  final String _clipboardAutoSync = "_clipboard_auto_sync";
  final String _password = "_password";
  final String _doubleClickDelete = "_double_click_delete";
  final String _close2tray = "_close_to_tray";
  final String _windowWidth = "_window_width";
  final String _windowHeight = "_window_height";
  final String _localization = "_localization";
  final String _notifyAppMap = "_notifyAppMap";
  final String _savePath = "_savePath";
  final String _copyVerifyCode = "_copyVerifyCode";
  final String _ignoreAndroidNotify = "_ignoreAndroidNotify";
  final String _listenAndroidNotify = "_listenAndroidNotify";
  final String _themeMode = "_theme_mode";
  final String _castReceiverEnabled = "_cast_receiver_enabled";
  final String _virtualMicrophoneEnabled = "_virtual_microphone_enabled";
  final String _microphoneFollowPeers = "_microphone_follow_peers";
  final String _virtualMicrophonePhone = "_virtual_microphone_phone";
  final String _autoConnectEnabled = "_auto_connect_enabled";
  final String _lastManualPeerId = "_last_manual_peer_id";
  final String _androidBackgroundKeepAlive = "_android_background_keep_alive";
  final String _audioSharePlaybackGain = "_audio_share_playback_gain";
  final String _remoteInputScrollMultiplier = "_remote_input_scroll_multiplier";
  final String _deviceIdentitySeed = "_device_identity_seed";

  SharedPreferences? _cachedPreferences;

  Future<SharedPreferences> _preferences() async {
    _cachedPreferences ??= await SharedPreferences.getInstance();
    return _cachedPreferences!;
  }

  Future<DeviceData> instance({bool online = false}) async {
    return DeviceData(
      id: 0,
      uid: await getSPDefault(_uuid, const Uuid().v4()),
      name: await deviceDisplayName(),
      host: await getLocalIpAddress(),
      port: await getSPDefault(_port, 10002),
      platform: Platform.operatingSystem,
      isServer: await getSPDefault(_isServer, false),
      lastTime: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      online: online,
      password: await getSPDefault(_password, ""),
      clipboard: await getSPDefault(_clipboard, true),
      auth: false,
      around: false,
    );
  }

  Future<T> getSPDefault<T>(String key, T value) async {
    final SharedPreferences sp = await _preferences();
    var temp = sp.get(key);
    if (temp == null) {
      if (value is String) {
        await sp.setString(key, value);
      } else if (value is bool) {
        await sp.setBool(key, value);
      } else if (value is double) {
        await sp.setDouble(key, value);
      } else if (value is int) {
        await sp.setInt(key, value);
      } else if (value is List<String>) {
        await sp.setStringList(key, value);
      }
    } else {
      value = temp as T;
    }
    return value;
  }

  Future<void> _setSP<T>(String key, T value) async {
    final SharedPreferences sp = await _preferences();
    if (value is String) {
      await sp.setString(key, value);
    } else if (value is bool) {
      await sp.setBool(key, value);
    } else if (value is double) {
      await sp.setDouble(key, value);
    } else if (value is int) {
      await sp.setInt(key, value);
    } else if (value is List<String>) {
      await sp.setStringList(key, value);
    }
  }

  Future<String?> deviceIdentitySeed() async {
    final SharedPreferences sp = await _preferences();
    return sp.getString(_deviceIdentitySeed);
  }

  Future<void> setDeviceIdentitySeed(String seed) async {
    if (seed.isEmpty) {
      throw ArgumentError.value(seed, 'seed', 'must not be empty');
    }
    await _setSP(_deviceIdentitySeed, seed);
  }

  Future<void> deleteDeviceIdentitySeed() async {
    final SharedPreferences sp = await _preferences();
    await sp.remove(_deviceIdentitySeed);
  }

  Future<String> deviceDisplayName() async {
    final sp = await _preferences();
    final saved = sp.getString(_name);
    if (saved != null) return saved;
    return getSPDefault(_name, await deviceName());
  }

  Future<String> castReceiverName() async {
    final sp = await _preferences();
    return cast.castReceiverName(
      savedName: sp.getString(_name) ?? '',
      systemName: await deviceName(),
      deviceId: await getSPDefault(_uuid, const Uuid().v4()),
      explicitlyNamed: sp.getBool(_explicitDeviceName) ?? false,
    );
  }

  Future<void> updateNickname(String nickname) async {
    await _setSP(_name, nickname);
    await _setSP(_explicitDeviceName, true);
  }

  /// The main port: Settings → Server Port.
  Future<int> port() => getSPDefault(_port, 10002);

  Future<void> updatePort(int port) async {
    await _setSP(_port, port);
  }

  Future<void> updateServer(bool server) async {
    await _setSP(_isServer, server);
  }

  Future<void> updateClipboard(bool allow) async {
    await _setSP(_clipboard, allow);
  }

  Future<bool> clipboardAutoSync() async {
    return getSPDefault(_clipboardAutoSync, false);
  }

  Future<void> updateClipboardAutoSync(bool enabled) async {
    await _setSP(_clipboardAutoSync, enabled);
  }

  Future<void> updatePassword(String password) async {
    await _setSP(_password, password);
  }

  Future<void> updateDoubleClickDelete(bool delete) async {
    await _setSP(_doubleClickDelete, delete);
  }

  Future<bool> isDoubleClickDelete() async {
    return await getSPDefault(_doubleClickDelete, false);
  }

  Future<void> updateClose2Tray(bool delete) async {
    await _setSP(_close2tray, delete);
  }

  Future<bool> isClose2Tray() async {
    return await getSPDefault(_close2tray, true);
  }

  Future<double> windowHeight() async {
    return await getSPDefault(_windowHeight, 800.00);
  }

  Future<double> windowWidth() async {
    return await getSPDefault(_windowWidth, 1200.00);
  }

  Future<void> setWindowHeight(double height) async {
    await _setSP(_windowHeight, height);
  }

  Future<void> setWindowWidth(double width) async {
    await _setSP(_windowWidth, width);
  }

  /// The language picked in the settings. Until one is picked, the app
  /// follows the system, so nothing is stored here. Earlier versions stored
  /// Chinese on first start, which keeps their users in Chinese.
  Future<String> localization() async {
    final picked = (await _preferences()).get(_localization);
    if (picked is String && picked.isNotEmpty) {
      return picked;
    }
    return systemLanguageCode(PlatformDispatcher.instance.locales);
  }

  /// The language picked in the settings, or null when the app follows the
  /// system. [setLocalization] with an empty string goes back to following it.
  Future<String?> pickedLocalization() async {
    final picked = (await _preferences()).get(_localization);
    final known = AppLocalizations.supportedLocales.any(
      (locale) => locale.languageCode == picked,
    );
    return known ? picked as String : null;
  }

  Future<void> setLocalization(String local) async {
    await _setSP(_localization, local);
  }

  Future<Map<String, int>> listenAppNotifyList() async {
    final raw = await getSPDefault(_notifyAppMap, "");
    final uniquePackages = raw
        .split(":")
        .where((item) => item.isNotEmpty)
        .toSet();
    return {for (final packageName in uniquePackages) packageName: 1};
  }

  Future<void> modifyListenNotifyApp({
    List<String> packages = const [],
    bool add = true,
    bool clear = false,
  }) async {
    if (clear) {
      await _setSP(_notifyAppMap, "");
      return;
    }
    if (packages.isEmpty) {
      return;
    }
    final currentPackages = (await listenAppNotifyList()).keys.toSet();
    if (add) {
      currentPackages.addAll(packages.where((item) => item.isNotEmpty));
    } else {
      currentPackages.removeAll(packages);
    }
    await _setSP(_notifyAppMap, currentPackages.join(":"));
  }

  Future<String> savePath() async {
    final path = await getSPDefault(_savePath, '');
    if (!Platform.isIOS || path.isEmpty) return path;
    final rebased = rebaseIosSandboxPath(
      path,
      (await getApplicationDocumentsDirectory()).path,
    );
    if (rebased != path) await _setSP(_savePath, rebased);
    return rebased;
  }

  /// Where a save dialog opens on Windows. Left alone it opens in the working
  /// directory, which for a start from the Run key is System32, and nothing can
  /// be saved there.
  Future<String?> saveDialogFolder() async {
    if (!Platform.isWindows) return null;
    final path = await savePath();
    return path.isEmpty ? null : path;
  }

  Future<void> modifySavePath(String path) async {
    await _setSP(_savePath, path);
  }

  Future<void> setCopyVerify(bool copy) async {
    await _setSP(_copyVerifyCode, copy);
  }

  Future<bool> copyVerify() async {
    return await getSPDefault(_copyVerifyCode, false);
  }

  Future<void> setAndroidNotification(bool ignore) async {
    await _setSP(_ignoreAndroidNotify, ignore);
  }

  Future<bool> ignoreAndroidNotification() async {
    return await getSPDefault(_ignoreAndroidNotify, false);
  }

  Future<void> setAndroidListen(bool listen) async {
    await _setSP(_listenAndroidNotify, listen);
  }

  Future<bool> isListenAndroid() async {
    return await getSPDefault(_listenAndroidNotify, false);
  }

  Future<bool> castReceiverEnabled() async {
    return await getSPDefault(_castReceiverEnabled, false);
  }

  Future<void> setCastReceiverEnabled(bool enabled) async {
    await _setSP(_castReceiverEnabled, enabled);
  }

  /// Linux: make the virtual microphone at start (`virtual_microphone.dart`).
  Future<bool> virtualMicrophoneEnabled() async {
    return await getSPDefault(_virtualMicrophoneEnabled, false);
  }

  Future<void> setVirtualMicrophoneEnabled(bool enabled) async {
    await _setSP(_virtualMicrophoneEnabled, enabled);
  }

  /// The one phone, by uid, that the virtual microphone takes; empty for any.
  Future<String> virtualMicrophonePhone() async {
    return await getSPDefault(_virtualMicrophonePhone, '');
  }

  Future<void> setVirtualMicrophonePhone(String peerId) async {
    await _setSP(_virtualMicrophonePhone, peerId);
  }

  /// Android: the devices whose apps open this phone's microphone when they
  /// record (`microphone_share.dart`).
  Future<List<String>> microphoneFollowPeers() async {
    final sp = await _preferences();
    return sp.getStringList(_microphoneFollowPeers) ?? const <String>[];
  }

  Future<void> setMicrophoneFollowPeers(List<String> peers) async {
    await _setSP(_microphoneFollowPeers, peers);
  }

  Future<bool> autoConnectEnabled() async {
    return await getSPDefault(_autoConnectEnabled, true);
  }

  Future<void> setAutoConnectEnabled(bool enabled) async {
    await _setSP(_autoConnectEnabled, enabled);
  }

  Future<bool> androidBackgroundKeepAlive() async {
    return await getSPDefault(_androidBackgroundKeepAlive, true);
  }

  Future<void> setAndroidBackgroundKeepAlive(bool enabled) async {
    await _setSP(_androidBackgroundKeepAlive, enabled);
  }

  Future<double> audioSharePlaybackGain() async {
    final SharedPreferences sp = await _preferences();
    final raw = sp.get(_audioSharePlaybackGain);
    final gain = raw is num ? raw.toDouble() : 1.0;
    return gain.clamp(1.0, 3.0).toDouble();
  }

  Future<void> setAudioSharePlaybackGain(double gain) async {
    await _setSP(_audioSharePlaybackGain, gain.clamp(1.0, 3.0).toDouble());
  }

  Future<double> mobileInputSensitivity() async {
    final value =
        (await _preferences()).getDouble('mobile_input_sensitivity') ?? 1.0;
    return value.isFinite ? value.clamp(0.5, 3.0) : 1.0;
  }

  Future<void> setMobileInputSensitivity(double value) => _setSP(
    'mobile_input_sensitivity',
    value.isFinite ? value.clamp(0.5, 3.0) : 1.0,
  );

  Future<double> mobilePointerSpeed() => _mobileSpeed('mobile_pointer_speed');
  Future<double> mobileScrollSpeed() => _mobileSpeed('mobile_scroll_speed');

  Future<double> _mobileSpeed(String key) async {
    final raw = (await _preferences()).get(key);
    final value = raw is num ? raw.toDouble() : 1.0;
    return value.isFinite ? value.clamp(0.5, 3.0) : 1.0;
  }

  Future<void> setMobilePointerSpeed(double value) => _setSP(
    'mobile_pointer_speed',
    value.isFinite ? value.clamp(0.5, 3.0) : 1.0,
  );
  Future<void> setMobileScrollSpeed(double value) => _setSP(
    'mobile_scroll_speed',
    value.isFinite ? value.clamp(0.5, 3.0) : 1.0,
  );

  Future<double> remoteInputScrollMultiplier() async {
    final SharedPreferences sp = await _preferences();
    final raw = sp.get(_remoteInputScrollMultiplier);
    final multiplier = raw is num ? raw.toDouble() : 1.0;
    return multiplier.clamp(0.5, 3.0).toDouble();
  }

  Future<void> setRemoteInputScrollMultiplier(double multiplier) async {
    await _setSP(
      _remoteInputScrollMultiplier,
      multiplier.clamp(0.5, 3.0).toDouble(),
    );
  }

  Future<String> lastManualPeerId() async {
    return await getSPDefault(_lastManualPeerId, "");
  }

  Future<void> setLastManualPeerId(String peerId) async {
    await _setSP(_lastManualPeerId, peerId);
  }

  Future<bool> listenAndroidNotifications() async {
    return await isListenAndroid();
  }

  Future<bool> ignoreAndroidNotifications() async {
    return await ignoreAndroidNotification();
  }

  Future<ThemeMode> themeMode() async {
    final num = await getSPDefault(_themeMode, 0);
    switch (num) {
      case 0:
        return ThemeMode.system;
      case 1:
        return ThemeMode.light;
      case 2:
        return ThemeMode.dark;
    }

    return ThemeMode.light;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    var num = 0;
    switch (mode) {
      case ThemeMode.system:
        num = 0;
        break;
      case ThemeMode.light:
        num = 1;
        break;
      case ThemeMode.dark:
        num = 2;
        break;
    }
    await _setSP(_themeMode, num);
  }
}

/// The app's language that comes first in [systemLocales], or English when
/// the app has none of them.
String systemLanguageCode(List<Locale> systemLocales) {
  return basicLocaleListResolution(
    systemLocales,
    AppLocalizations.supportedLocales,
  ).languageCode;
}
