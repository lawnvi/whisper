import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:whisper/audio/audio_failure_reason.dart';
import 'package:whisper/audio/audio_group_coordinator.dart';
import 'package:whisper/audio/audio_group_session.dart';
import 'package:whisper/audio/audio_platform.dart';
import 'package:whisper/audio/audio_protocol.dart';
import 'package:whisper/helper/local.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/socket/svrmanager.dart';

/// Whether a device can take this phone's microphone.
enum MicrophoneAvailability {
  /// It has no virtual microphone (Windows, a phone, an older version), or
  /// it is not connected.
  none,

  /// It has one, turned off: its settings turn it on.
  off,

  /// It has one, set in its settings to take another phone's.
  otherPhone,
  on,
}

enum MicrophonePhase {
  off,

  /// Turned on; the other device has not taken the sound yet.
  connecting,

  /// The phone picks up sound and the other device plays it into its
  /// virtual microphone.
  live,
}

/// This phone as another device's microphone: an audio group with purpose
/// [AudioGroupPurpose.microphone] and that device as its one sink, which
/// plays it into its virtual microphone (`virtual_microphone.dart`).
///
/// Its page (`microphone_page.dart`) turns it on and off. The group comes
/// back by itself after a dropped connection, like any group, so only a stop
/// or a refusal turns it off.
///
/// For a device it [follows], it opens when an app there starts recording
/// from the virtual microphone and closes when it stops, as that device's
/// reports say (`inUse`). Only this phone turns that on, on the page; it
/// stays connected and closed in between, which is what lets it open from
/// the background at all (`MicrophoneCaptureService.kt`). It connects so by
/// itself whenever Whisper is in front and connected to that device, as
/// Android starts a microphone service only from the front: after a restart
/// of Whisper the page need not be opened again ([_arm]).
class MicrophoneShare extends ChangeNotifier {
  MicrophoneShare._(this._group, this._platform) {
    unawaited(_loadFollows());
    _group.addListener(_sync);
    _peers = _group.peerChanges.listen(_peerChanged);
    if (supportedHere) {
      _lifecycle = AppLifecycleListener(
        onResume: () {
          _gaveUp.clear();
          unawaited(_arm());
        },
      );
    }
    _platform.onMicrophoneControl = (action) => unawaited(switch (action) {
      'mute' => setMuted(true),
      'unmute' => setMuted(false),
      'stop' => stop(),
      _ => Future<void>.value(),
    });
  }

  static final MicrophoneShare shared = MicrophoneShare._(
    AudioGroupCoordinator.shared,
    AudioPlatform.shared,
  );

  final AudioGroupCoordinator _group;
  final AudioPlatform _platform;

  /// Who this phone is the microphone of, or empty.
  String _peerId = '';
  String _groupId = '';
  bool _starting = false;
  bool _heard = false;
  bool _muted = false;
  MicrophonePhase _phase = MicrophonePhase.off;
  bool? _inUse;
  AudioFailureReason? _failure;
  String _failedPeerId = '';
  int _failures = 0;
  StreamSubscription<PlatformPcmFrame>? _frames;
  final Set<String> _follows = <String>{};
  MicrophoneNotice? _notice;
  String _selfId = '';
  bool _failedThere = false;

  /// Connected by [_arm], not yet taken: a refusal now is not told.
  bool _auto = false;

  /// Devices it was stopped for by hand, or failed to connect to by itself:
  /// not connected to by itself again until they connect again ([_gaveUp]
  /// also when Whisper comes to the front).
  final Set<String> _letGo = <String>{}, _gaveUp = <String>{};
  StreamSubscription<({String peerId, bool connected})>? _peers;
  AppLifecycleListener? _lifecycle;

  /// How loud the phone hears, 0 to 1, while it is on: rises at once, falls
  /// slowly, like a level meter.
  final ValueNotifier<double> level = ValueNotifier<double>(0);

  /// Phones only, for now: a computer has no button for it yet.
  static bool get supportedHere => Platform.isAndroid;

  String get peerId => _peerId;

  MicrophonePhase phaseFor(String peerId) =>
      peerId == _peerId ? _phase : MicrophonePhase.off;

  bool isOn(String peerId) => peerId.isNotEmpty && _peerId == peerId;

  /// Connected, sending silence: the phone's microphone is closed, and
  /// [setMuted] false opens it again at once.
  bool get muted => _muted;

  /// Whether an app on the other device records from it; null until it says.
  bool? get inUse => _inUse;

  /// Whether [peerId]'s apps open and close it.
  bool follows(String peerId) => _follows.contains(peerId);

  /// Kept for [peerId] across restarts. Turned on while connected, it opens
  /// at once if an app there is recording already.
  Future<void> setFollows(String peerId, bool follows) async {
    if (follows == this.follows(peerId)) return;
    follows ? _follows.add(peerId) : _follows.remove(peerId);
    notifyListeners();
    if (isOn(peerId)) {
      if (follows && _inUse != null) await setMuted(!_inUse!);
      // On the page, so in front: the notification may be posted again.
      final notice = _noticeNow;
      if (notice != null) await _platform.startMicrophoneService(notice);
    }
    await LocalSetting().setMicrophoneFollowPeers(_follows.toList());
  }

  /// Back to how it is when nobody holds it: closed, or open while an app on
  /// a device it follows records.
  Future<void> rest() => setMuted(!(follows(_peerId) && _inUse == true));

  Future<void> _loadFollows() async {
    try {
      _selfId = (await LocalSetting().instance()).uid;
      _follows.addAll(await LocalSetting().microphoneFollowPeers());
      notifyListeners();
    } catch (_) {
      // Nothing followed until set again.
    }
    unawaited(_arm());
  }

  void _peerChanged(({String peerId, bool connected}) change) {
    if (!change.connected) {
      _letGo.remove(change.peerId);
      _gaveUp.remove(change.peerId);
    }
    // Its profile may say it is on auto's device, or no longer.
    unawaited(_arm());
  }

  /// Connects, closed, to a device it [follows], if Whisper is in front and
  /// nothing else goes on. Quiet: a refusal is not told, and it waits for the
  /// next time that device connects or Whisper comes to the front.
  Future<void> _arm() async {
    if (!supportedHere || _peerId.isNotEmpty || _starting) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (_group.hasLiveSession) return;
    final peerId = _follows.firstWhere(
      (peer) =>
          !_letGo.contains(peer) && !_gaveUp.contains(peer) && canServe(peer),
      orElse: () => '',
    );
    if (peerId.isEmpty) return;
    if (!await Permission.microphone.status.isGranted) return;
    final l10n = lookupAppLocalizations(
      Locale(await LocalSetting().localization()),
    );
    final name = WsSvrManager().remoteProfileFor(peerId)?.device.label ?? '';
    if (_peerId.isNotEmpty || _starting) return;
    await start(
      peerId,
      notice: noticeFor(l10n, name),
      muted: true,
      byItself: true,
    );
  }

  /// The words of its notification, as connected to [deviceName].
  static MicrophoneNotice noticeFor(AppLocalizations l10n, String deviceName) {
    return MicrophoneNotice(
      title: l10n.microphoneShareNotification(deviceName),
      device: deviceName,
      muted: l10n.microphoneMuted,
      mute: l10n.microphoneMute,
      unmute: l10n.microphoneUnmute,
      disconnect: l10n.mediaActionDisconnect,
      live: l10n.microphoneListening,
      waiting: l10n.microphoneAutoWaitingShort,
    );
  }

  MicrophoneNotice? get _noticeNow {
    final notice = _notice;
    return notice != null && follows(_peerId) ? notice.whileWaiting() : notice;
  }

  /// Why it went off by itself, until it is turned on again.
  AudioFailureReason? get failure => _failure;

  /// Whose microphone it failed to be, with [failure].
  String get failedPeerId => _failedPeerId;

  /// Whether that device refused, rather than this phone ([failure] busy
  /// means that device plays sound or takes another phone).
  bool get failedThere => _failedThere;

  /// Counts failures, so that each is told once.
  int get failures => _failures;

  /// What [peerId]'s profile says about its virtual microphone.
  MicrophoneAvailability availability(String peerId) {
    if (!supportedHere) return MicrophoneAvailability.none;
    final socket = WsSvrManager();
    final capabilities = socket.remoteProfileFor(peerId)?.capabilities;
    if (!socket.isConnectedTo(peerId) || capabilities == null) {
      return MicrophoneAvailability.none;
    }
    if (capabilities.virtualMicrophoneSinkV1) {
      final picked = socket.remoteProfileFor(peerId)?.microphonePhone ?? '';
      final self = _selfId.isNotEmpty ? _selfId : socket.sender;
      return picked.isNotEmpty && self.isNotEmpty && picked != self
          ? MicrophoneAvailability.otherPhone
          : MicrophoneAvailability.on;
    }
    if (capabilities.virtualMicrophoneV1) return MicrophoneAvailability.off;
    return MicrophoneAvailability.none;
  }

  bool canServe(String peerId) =>
      availability(peerId) == MicrophoneAvailability.on;

  Future<void> toggle(String peerId, {required MicrophoneNotice notice}) {
    return isOn(peerId) ? stop() : start(peerId, notice: notice);
  }

  Future<void> setMuted(bool muted) async {
    if (muted == _muted) return;
    _muted = muted;
    if (muted) level.value = 0;
    notifyListeners();
    await _platform.setMicrophoneMuted(muted);
  }

  /// Connects; with [muted] the microphone stays closed until [setMuted].
  /// [byItself] is [_arm]'s.
  Future<void> start(
    String peerId, {
    required MicrophoneNotice notice,
    bool muted = false,
    bool byItself = false,
  }) async {
    if (_starting || !canServe(peerId)) return;
    if (_peerId.isNotEmpty) await stop();
    _failure = null;
    _auto = byItself;
    if (!byItself) {
      _letGo.remove(peerId);
      _gaveUp.remove(peerId);
    }
    if (_group.hasLiveSession) {
      // Playing another device's sound, or sharing: one group at a time.
      _peerId = peerId;
      _fail(AudioFailureReason.busy);
      return;
    }
    _starting = true;
    _peerId = peerId;
    _notice = notice;
    // Before anything is awaited: a press meanwhile changes it.
    _muted = muted;
    _setPhase(MicrophonePhase.connecting);
    try {
      if (!await Permission.microphone.request().isGranted) {
        if (_peerId == peerId) _fail(AudioFailureReason.permission);
        return;
      }
      // Started while the app is in front, as Android requires; it keeps the
      // microphone open with the screen off.
      await _platform.startMicrophoneService(_noticeNow ?? notice);
      await _platform.setMicrophoneMuted(_muted);
      final selfId = (await LocalSetting().instance()).uid;
      // Let go of, or turned off, while it was starting.
      if (_peerId != peerId) return;
      final socket = WsSvrManager();
      _listenToFrames();
      final session = _group.startGroup(
        sourcePeerId: selfId,
        sinks: <String, AudioChannelRole>{peerId: AudioChannelRole.mono},
        format: AudioStreamFormat.microphone,
        purpose: AudioGroupPurpose.microphone,
        sendControl: (peer, control) =>
            unawaited(socket.sendAudioGroupControlTo(peer, control)),
      );
      _groupId = session.groupId;
    } catch (error) {
      if (_peerId == peerId) {
        _fail(
          audioFailureReasonFor(error, context: AudioFailureContext.capture),
        );
      }
    } finally {
      _starting = false;
      if (_peerId.isEmpty) {
        // Ended while starting: nothing may keep the microphone open.
        unawaited(_platform.stopMicrophoneService());
      }
      _sync();
      notifyListeners();
    }
  }

  /// Stopped: on auto, it waits until that device connects again before it
  /// connects by itself.
  Future<void> stop() async {
    if (_peerId.isNotEmpty) _letGo.add(_peerId);
    final mine = _mySession();
    _end();
    if (mine != null && mine.isLive) {
      final socket = WsSvrManager();
      await _group.stopGroup(
        sendControl: (peer, control) =>
            unawaited(socket.sendAudioGroupControlTo(peer, control)),
      );
    }
  }

  AudioGroupSession? _mySession() {
    final session = _group.session;
    if (session == null ||
        _groupId.isEmpty ||
        session.groupId != _groupId ||
        session.purpose != AudioGroupPurpose.microphone) {
      return null;
    }
    return session;
  }

  void _listenToFrames() {
    _heard = false;
    _frames ??= _platform.captureFrames.listen((frame) {
      final next = _loudness(frame.pcm);
      // Up at once, down over about half a second.
      level.value = math.max(next, level.value * 0.85);
      if (!_heard) {
        _heard = true;
        _sync();
      }
    });
  }

  /// RMS on a scale from -55 dBFS (0) to -10 dBFS (1).
  static double _loudness(Int16List pcm) {
    if (pcm.isEmpty) return 0;
    var sum = 0.0;
    for (final sample in pcm) {
      sum += sample * sample;
    }
    final rms = math.sqrt(sum / pcm.length) / 32768;
    if (rms <= 0) return 0;
    final db = 20 * math.log(rms) / math.ln10;
    return ((db + 55) / 45).clamp(0.0, 1.0);
  }

  void _sync() {
    if (_peerId.isEmpty || _starting) return;
    final session = _mySession();
    if (session == null || session.state == AudioGroupState.stopped) {
      _end();
      return;
    }
    final sink = session.sinks[_peerId];
    if (session.state == AudioGroupState.failed) {
      final failure = audioFailureReasonFromWire(sink?.lastError ?? '');
      // A dropped connection comes back by itself; a refusal does not.
      if (failure == AudioFailureReason.unsupported ||
          failure == AudioFailureReason.busy ||
          failure == AudioFailureReason.permission ||
          failure == AudioFailureReason.protocol) {
        _fail(failure, there: true);
        unawaited(stop());
        return;
      }
    }
    // Taken: from now on it is as if connected by hand.
    if (sink?.isActive == true) _auto = false;
    final inUse = sink?.inUse;
    if (inUse != _inUse) {
      _inUse = inUse;
      // An app there started or stopped recording.
      if (inUse != null && follows(_peerId)) unawaited(setMuted(!inUse));
      notifyListeners();
    }
    _setPhase(
      _heard && sink?.isActive == true
          ? MicrophonePhase.live
          : MicrophonePhase.connecting,
    );
  }

  @override
  void dispose() {
    unawaited(_peers?.cancel());
    _lifecycle?.dispose();
    _group.removeListener(_sync);
    super.dispose();
  }

  void _setPhase(MicrophonePhase phase) {
    if (phase == _phase) return;
    _phase = phase;
    notifyListeners();
  }

  void _fail(AudioFailureReason reason, {bool there = false}) {
    if (_auto) {
      // Not asked for: tried again when Whisper comes to the front.
      _gaveUp.add(_peerId);
    } else {
      _failure = reason;
      _failedPeerId = _peerId;
      _failedThere = there;
      _failures++;
    }
    _end();
  }

  void _end() {
    final wasOn = _peerId.isNotEmpty;
    _peerId = '';
    _groupId = '';
    _heard = false;
    _muted = false;
    _inUse = null;
    _notice = null;
    _auto = false;
    _phase = MicrophonePhase.off;
    unawaited(_frames?.cancel());
    _frames = null;
    level.value = 0;
    if (!_starting) unawaited(_platform.stopMicrophoneService());
    if (wasOn) notifyListeners();
  }
}
