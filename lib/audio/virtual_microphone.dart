import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:whisper/audio/audio_platform.dart';
import 'package:whisper/audio/audio_protocol.dart';
import 'package:whisper/helper/local.dart';

enum VirtualMicrophoneState {
  /// This system or build has none.
  unsupported,

  /// It could be turned on.
  off,
  on,
}

/// This computer's virtual microphone, which another device's microphone
/// plays into and apps record from (an audio group with purpose
/// [AudioGroupPurpose.microphone]). The native side owns what it is made of:
///
/// - macOS: the Whisper Microphone driver (`macos/WhisperMicrophone/`), which
///   the app installs with an administrator password. On means installed.
/// - Linux: two PulseAudio modules (`linux/virtual_microphone.cc`), made
///   while Whisper runs. On is a setting, made again at every start.
///
/// Here it is only a state, an output to play into, whether some app
/// records from it, and which phone it takes. Its state goes in this
/// device's profile as `virtualMicrophoneSinkV1`: no microphone is offered to
/// a device without. It takes one phone at a time: any that comes first, or
/// the one picked in the settings ([phone], `microphonePhone` in the profile).
class VirtualMicrophone extends ChangeNotifier {
  VirtualMicrophone({AudioPlatform? platform, LocalSetting? settings})
    : _platform = platform ?? AudioPlatform.shared,
      _settings = settings;

  static final VirtualMicrophone shared = VirtualMicrophone();

  final AudioPlatform _platform;
  final LocalSetting? _settings;
  VirtualMicrophoneState _state = VirtualMicrophoneState.unsupported;
  bool? _inUse;
  String _phone = '';
  Timer? _watch;
  bool _looking = false;

  /// How often [watchInUse] looks.
  static const Duration watchEvery = Duration(milliseconds: 250);

  LocalSetting get _local => _settings ?? LocalSetting();

  /// As last read; [refresh] reads it again.
  VirtualMicrophoneState get state => _state;

  /// Whether an app records from it, as last looked at by [refreshInUse];
  /// null before that, or while it is off.
  bool? get inUse => _inUse;

  Future<VirtualMicrophoneState> refresh() async {
    _set(_parse(await _platform.virtualMicrophoneState()));
    return _state;
  }

  /// The phone, by uid, that it takes; empty while it takes any.
  String get phone => _phone;

  /// Whether a microphone from [peerId] is taken.
  bool takesFrom(String peerId) => _phone.isEmpty || _phone == peerId;

  /// Takes only [peerId]'s microphone from now on, or any with ''. Whoever
  /// plays into it now and is not that one is let go (`audio_group_coordinator.dart`).
  Future<void> setPhone(String peerId) async {
    if (peerId == _phone) return;
    _phone = peerId;
    notifyListeners();
    await _local.setVirtualMicrophonePhone(peerId);
  }

  /// At start: Linux makes it again if it was on.
  Future<void> restore() async {
    try {
      _phone = await _local.virtualMicrophonePhone();
    } catch (_) {
      // Any phone until one is picked again.
    }
    if (Platform.isLinux && await _local.virtualMicrophoneEnabled()) {
      try {
        await _platform.setVirtualMicrophone(enable: true);
      } catch (_) {
        // Off until turned on again; the state below says so.
      }
    }
    await refresh();
  }

  /// At exit: Linux takes its devices away, and keeps the setting.
  Future<void> close() async {
    if (!Platform.isLinux || _state != VirtualMicrophoneState.on) return;
    try {
      await _platform.setVirtualMicrophone(enable: false);
    } catch (_) {
      // Left behind until the sound server restarts; made use of next time.
    }
  }

  /// Turns it on or off. On macOS this asks for an administrator password
  /// with [prompt]; a refusal throws a PlatformException coded "cancelled".
  Future<VirtualMicrophoneState> setEnabled(
    bool enabled, {
    String prompt = '',
  }) async {
    if (Platform.isLinux) await _local.setVirtualMicrophoneEnabled(enabled);
    try {
      await _platform.setVirtualMicrophone(enable: enabled, prompt: prompt);
    } finally {
      await refresh();
    }
    return _state;
  }

  /// The output to play a microphone into, or null while it is off.
  Future<String?> feedDevice() => _platform.virtualMicrophoneFeed();

  Future<void> refreshInUse() async {
    _inUse = await _platform.virtualMicrophoneInUse();
  }

  /// Looks at [inUse] every [watchEvery] while [active] holds, and calls
  /// [onChange] when it changes. A phone set to open its microphone when an
  /// app here starts recording learns it from this (`microphone_share.dart`),
  /// so the first words are not lost waiting for the next report.
  void watchInUse({
    required bool Function() active,
    required void Function() onChange,
  }) {
    _watch?.cancel();
    _watch = Timer.periodic(watchEvery, (timer) async {
      if (!active()) {
        timer.cancel();
        if (identical(_watch, timer)) _watch = null;
        return;
      }
      if (_looking) return;
      _looking = true;
      final before = _inUse;
      try {
        await refreshInUse();
      } catch (_) {
        // Asked again next time.
      } finally {
        _looking = false;
      }
      if (timer.isActive && _inUse != before) onChange();
    });
  }

  /// Where a group with [purpose] plays here: '' for the default output, or
  /// null when it can't play here at all. A microphone is never played out
  /// loud.
  Future<String?> outputFor(AudioGroupPurpose purpose) async {
    switch (purpose) {
      case AudioGroupPurpose.sound:
        return '';
      case AudioGroupPurpose.microphone:
        final feed = await feedDevice();
        // A first look, so the first report already says.
        if (feed != null) await refreshInUse();
        return feed;
    }
  }

  void _set(VirtualMicrophoneState state) {
    if (state == _state) return;
    _state = state;
    notifyListeners();
  }

  static VirtualMicrophoneState _parse(String state) => switch (state) {
    'on' => VirtualMicrophoneState.on,
    'off' => VirtualMicrophoneState.off,
    _ => VirtualMicrophoneState.unsupported,
  };
}
