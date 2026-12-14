import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:whisper/audio/audio_protocol.dart';

/// Where an [AudioCaptureSource] gets its frames and starts capture.
abstract interface class AudioCaptureFrames {
  Stream<PlatformPcmFrame> get captureFrames;

  Stream<PlatformAudioError> get captureErrors;

  Future<void> startCapture({
    required String sessionId,
    required AudioStreamFormat format,
  });

  Future<void> stopCapture({required String sessionId});
}

/// Addresses of the native functions the audio isolate calls directly.
class AudioNativeEntryPoints {
  const AudioNativeEntryPoints({
    required this.setCaptureCallback,
    required this.freeBuffer,
    required this.writePcm,
  });

  static const int version = 1;

  final int setCaptureCallback;
  final int freeBuffer;
  final int writePcm;
}

class AudioPlatform implements AudioCaptureFrames {
  AudioPlatform({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName) {
    _channel.setMethodCallHandler(handleNativeMethodCall);
  }

  static const String channelName = 'com.vireen.whisper/audio_share';
  static final AudioPlatform shared = AudioPlatform();

  final MethodChannel _channel;
  final StreamController<PlatformPcmFrame> _captureFrames =
      StreamController<PlatformPcmFrame>.broadcast();
  final StreamController<PlatformAudioError> _captureErrors =
      StreamController<PlatformAudioError>.broadcast();
  void Function(String action)? onMediaControl;

  @override
  Stream<PlatformPcmFrame> get captureFrames => _captureFrames.stream;
  @override
  Stream<PlatformAudioError> get captureErrors => _captureErrors.stream;

  /// The native side's entry points for the audio isolate, or null when it
  /// has none (Android, older builds).
  Future<AudioNativeEntryPoints?> nativeEntryPoints() async {
    final Map<Object?, Object?>? entry;
    try {
      entry = await _channel.invokeMapMethod<Object?, Object?>(
        'ffiEntryPoints',
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
    if (entry == null || entry['version'] != AudioNativeEntryPoints.version) {
      return null;
    }
    final setCaptureCallback = entry['setCaptureCallback'];
    final freeBuffer = entry['freeBuffer'];
    final writePcm = entry['writePcm'];
    if (setCaptureCallback is! int ||
        freeBuffer is! int ||
        writePcm is! int ||
        setCaptureCallback == 0 ||
        freeBuffer == 0 ||
        writePcm == 0) {
      return null;
    }
    return AudioNativeEntryPoints(
      setCaptureCallback: setCaptureCallback,
      freeBuffer: freeBuffer,
      writePcm: writePcm,
    );
  }

  /// Returns the handle direct writes name this playback by, or 0.
  /// [outputDevice] is a native output's id, empty for the default output.
  Future<int> startPlayback({
    required String sessionId,
    required AudioStreamFormat format,
    String outputDevice = '',
  }) async {
    final handle = await _channel
        .invokeMethod<Object?>('startPlayback', <String, dynamic>{
          'sessionId': sessionId,
          'format': format.toJson(),
          if (outputDevice.isNotEmpty) 'outputDevice': outputDevice,
        });
    return handle is int ? handle : 0;
  }

  /// Android: the foreground service that keeps the microphone open while
  /// the screen is off. Must start while the app is in front. Its
  /// notification mutes, unmutes and disconnects through
  /// [onMicrophoneControl].
  Future<void> startMicrophoneService(MicrophoneNotice notice) async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>(
      'startMicrophoneService',
      notice.toArguments(),
    );
  }

  /// `mute`, `unmute` or `stop`, from the notification's buttons.
  void Function(String action)? onMicrophoneControl;

  /// Android: muted, the microphone is let go and silence is sent in its
  /// place, so the other device keeps it and unmuting is quick. Holds for
  /// captures started later too.
  Future<void> setMicrophoneMuted(bool muted) async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('setMicrophoneMuted', <String, dynamic>{
      'muted': muted,
    });
  }

  Future<void> stopMicrophoneService() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('stopMicrophoneService');
  }

  /// The virtual microphone's state: "unsupported", "off" or "on"
  /// (`virtual_microphone.dart`). Builds without one say "unsupported".
  Future<String> virtualMicrophoneState() async {
    try {
      return await _channel.invokeMethod<String>('virtualMicrophoneState') ??
          'unsupported';
    } on MissingPluginException {
      return 'unsupported';
    } on PlatformException {
      return 'unsupported';
    }
  }

  /// Turns it on or off; returns the state after. macOS asks for an
  /// administrator password with [prompt] and throws a [PlatformException]
  /// coded "cancelled" when it is refused.
  Future<String> setVirtualMicrophone({
    required bool enable,
    String prompt = '',
  }) async {
    return await _channel.invokeMethod<String>(
          'virtualMicrophoneEnable',
          <String, dynamic>{'enable': enable, 'prompt': prompt},
        ) ??
        'unsupported';
  }

  /// The output to play a microphone into, or null while it is off.
  Future<String?> virtualMicrophoneFeed() async {
    try {
      return await _channel.invokeMethod<String>('virtualMicrophoneFeed');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Whether an app records from the virtual microphone, or null when that
  /// can't be told.
  Future<bool?> virtualMicrophoneInUse() async {
    try {
      return await _channel.invokeMethod<bool>('virtualMicrophoneInUse');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<void> writePcm({
    required String sessionId,
    required Int16List pcm,
    int? targetPlaybackTimeMicros,
  }) {
    final arguments = <String, dynamic>{
      'sessionId': sessionId,
      'pcm': _pcmBytes(pcm),
    };
    if (targetPlaybackTimeMicros != null) {
      arguments['targetPlaybackTimeMicros'] = targetPlaybackTimeMicros;
    }
    return _channel.invokeMethod<void>('writePcm', arguments);
  }

  Future<void> stopPlayback({required String sessionId}) {
    return _channel.invokeMethod<void>('stopPlayback', <String, dynamic>{
      'sessionId': sessionId,
    });
  }

  @override
  Future<void> startCapture({
    required String sessionId,
    required AudioStreamFormat format,
  }) {
    return _channel.invokeMethod<void>('startCapture', <String, dynamic>{
      'sessionId': sessionId,
      'format': format.toJson(),
    });
  }

  @override
  Future<void> stopCapture({required String sessionId}) {
    return _channel.invokeMethod<void>('stopCapture', <String, dynamic>{
      'sessionId': sessionId,
    });
  }

  Future<void> updateMediaState({
    required String state,
    required String title,
    required String subtitle,
    required bool canResume,
    required String pauseLabel,
    required String playLabel,
    required String disconnectLabel,
    String channelName = '',
  }) {
    return _channel.invokeMethod<void>('updateMediaState', <String, dynamic>{
      'state': state,
      'title': title,
      'subtitle': subtitle,
      'canResume': canResume,
      'pauseLabel': pauseLabel,
      'playLabel': playLabel,
      'disconnectLabel': disconnectLabel,
      'channelName': channelName,
    });
  }

  Future<dynamic> handleNativeMethodCall(MethodCall call) async {
    if (call.method == 'microphoneControl') {
      final arguments = call.arguments as Map?;
      onMicrophoneControl?.call(arguments?['action'] as String? ?? '');
      return null;
    }

    if (call.method == 'mediaControl') {
      final arguments = call.arguments as Map?;
      onMediaControl?.call(arguments?['action'] as String? ?? '');
      return null;
    }

    if (call.method == 'onCapturePcm') {
      final arguments = Map<Object?, Object?>.from(call.arguments as Map);
      final pcmBytes = arguments['pcm'];
      if (pcmBytes is! Uint8List) {
        throw const FormatException('onCapturePcm missing pcm bytes');
      }
      _captureFrames.add(
        PlatformPcmFrame(
          sessionId: arguments['sessionId'] as String? ?? '',
          sequence: arguments['sequence'] as int? ?? 0,
          captureTimeMicros: arguments['captureTimeMicros'] as int? ?? 0,
          sampleRate: _intArgument(arguments['sampleRate'], 48000),
          channels: _intArgument(arguments['channels'], 2).clamp(1, 64),
          pcm: _pcmFromBytes(pcmBytes),
        ),
      );
      return null;
    }

    if (call.method == 'onCaptureError') {
      final arguments = Map<Object?, Object?>.from(call.arguments as Map);
      _captureErrors.add(
        PlatformAudioError(
          sessionId: arguments['sessionId'] as String? ?? '',
          message: arguments['message'] as String? ?? 'Audio capture failed',
        ),
      );
      return null;
    }

    throw MissingPluginException(
      'No audio platform handler for ${call.method}',
    );
  }

  Uint8List _pcmBytes(Int16List pcm) {
    final bytes = Uint8List(pcm.length * 2);
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < pcm.length; i++) {
      data.setInt16(i * 2, pcm[i], Endian.little);
    }
    return bytes;
  }

  Int16List _pcmFromBytes(Uint8List bytes) {
    if (bytes.length.isOdd) {
      throw const FormatException('PCM byte length must be even');
    }
    if (Endian.host == Endian.little && bytes.offsetInBytes.isEven) {
      return bytes.buffer.asInt16List(
        bytes.offsetInBytes,
        bytes.length ~/ Int16List.bytesPerElement,
      );
    }
    final data = ByteData.sublistView(bytes);
    final pcm = Int16List(bytes.length ~/ 2);
    for (var i = 0; i < pcm.length; i++) {
      pcm[i] = data.getInt16(i * 2, Endian.little);
    }
    return pcm;
  }

  int _intArgument(Object? value, int fallback) {
    if (value is int) {
      return value;
    }
    if (value is double) {
      return value.round();
    }
    return fallback;
  }
}

class PlatformPcmFrame {
  const PlatformPcmFrame({
    required this.sessionId,
    required this.sequence,
    required this.captureTimeMicros,
    required this.sampleRate,
    required this.channels,
    required this.pcm,
  });

  final String sessionId;
  final int sequence;
  final int captureTimeMicros;
  final int sampleRate;
  final int channels;
  final Int16List pcm;
}

class PlatformAudioError {
  const PlatformAudioError({required this.sessionId, required this.message});

  final String sessionId;
  final String message;
}

/// The words on the notification of a phone being a microphone.
class MicrophoneNotice {
  const MicrophoneNotice({
    required this.title,
    this.device = '',
    required this.muted,
    required this.mute,
    required this.unmute,
    required this.disconnect,
    this.live = '',
    this.waiting = '',
  });

  final String title;

  /// The other device's name, shown on its own while the microphone is open.
  final String device;

  /// Its text while muted.
  final String muted;
  final String mute, unmute, disconnect;

  /// Its text while open, beside the time it has been open.
  final String live;

  /// Its text while muted until an app on the other device records.
  final String waiting;

  /// While waiting, its muted text says so.
  MicrophoneNotice whileWaiting() => waiting.isEmpty
      ? this
      : MicrophoneNotice(
          title: title,
          device: device,
          muted: waiting,
          mute: mute,
          unmute: unmute,
          disconnect: disconnect,
          live: live,
        );

  Map<String, String> toArguments() => <String, String>{
    'title': title,
    'device': device,
    'mutedText': muted,
    'liveText': live,
    'muteLabel': mute,
    'unmuteLabel': unmute,
    'stopLabel': disconnect,
  };
}
