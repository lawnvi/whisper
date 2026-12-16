import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:whisper/remote_input/remote_input_key_translation.dart';
import 'package:whisper/remote_input/remote_input_packet_transport.dart';
import 'package:whisper/remote_input/remote_input_protocol.dart';
import 'package:whisper/remote_input/remote_input_scroll.dart';

/// What the router knows of one controlled device.
final class RemoteInputRouterTarget {
  RemoteInputRouterTarget(this.peerId);

  final String peerId;
  String sessionId = '';

  /// The routes whose crossing activates this device.
  Set<String> routeIds = const <String>{};

  /// Null while the device is not connected.
  RemoteInputPacketTransport? transport;

  /// The routed sequence of the packet that activated this device, and the
  /// captured sequence it came from; 0 when it is not active.
  int targetActivationSequence = 0;
  int sourceActivationSequence = 0;
}

/// What ending the active device's turn needs from the router: how far
/// capture got and which crossing the pointer came by.
typedef RemoteInputRouterRelease = ({
  bool accepted,
  int latestSourceSequence,
  int sourceActivationSequence,
});

/// What the workspace coordinator asks of the routing of its captured
/// events, wherever that runs ([RemoteInputSourceRouter] here, or in the
/// realtime isolate). Calls take effect in order with the events.
abstract interface class RemoteInputRouting {
  /// Starts routing the events captured for [sessionId], or stops with an
  /// empty one; everything from before is forgotten.
  void reset({String sessionId = ''});

  /// Events still on their way when capture was locked are dropped.
  set locked(bool value);

  void setTarget(
    String peerId, {
    required String sessionId,
    required Set<String> routeIds,
    required RemoteInputPacketTransport? transport,
  });

  void removeTarget(String peerId);

  /// Sends one captured event where it goes.
  void route(RemoteInputPacketFrame captured);

  /// Whether a release from [peerId]'s session, for the crossing numbered
  /// [releaseActivationSequence] there (0: any), ends the active device's
  /// turn; and what pausing capture then needs.
  Future<RemoteInputRouterRelease> release(
    String peerId, {
    int releaseActivationSequence = 0,
  });

  /// The pointer is back on this device: no device is active.
  void deactivate();

  /// The pointer comes back without the active device giving it: the keys
  /// sent down there and not yet up are released, as a stopped session
  /// would have.
  void takePointerBack();

  /// The active device let the pointer go across to [peerId]: it enters
  /// there by [entry], and what is held down here goes along.
  void handOff(String peerId, {required Uint8List entry});
}

/// Where the captured events of a controlling workspace go. It holds every
/// piece of state an event changes (the active device, the sequences, the
/// keys held down), so it can run where the events arrive, beside the
/// transports; the workspace coordinator keeps the sessions and the layout
/// and acts on it only at the moments the pointer changes hands, in order
/// with the events.
final class RemoteInputSourceRouter implements RemoteInputRouting {
  RemoteInputSourceRouter({
    required RemoteInputPlatformKind Function() sourcePlatform,
    required void Function(String peerId) onActivated,
  }) : _sourcePlatform = sourcePlatform,
       _onActivated = onActivated;

  final RemoteInputPlatformKind Function() _sourcePlatform;
  final void Function(String peerId) _onActivated;

  String _sessionId = '';
  bool _locked = false;
  final Map<String, RemoteInputRouterTarget> _targets =
      <String, RemoteInputRouterTarget>{};
  String _activePeerId = '';
  int _latestSourceSequence = 0;
  int _nextRoutedSequence = 0;
  int _activeSourceActivationSequence = 0;
  final Map<String, RemoteInputPacketFrame> _pressedKeys =
      <String, RemoteInputPacketFrame>{};

  String get activePeerId => _activePeerId;

  /// The capture session routed; empty while none is.
  String get sessionId => _sessionId;

  @override
  void reset({String sessionId = ''}) {
    _sessionId = sessionId;
    _locked = false;
    _targets.clear();
    _activePeerId = '';
    _latestSourceSequence = 0;
    _nextRoutedSequence = 0;
    _activeSourceActivationSequence = 0;
    _pressedKeys.clear();
  }

  @override
  set locked(bool value) => _locked = value;

  @override
  void setTarget(
    String peerId, {
    required String sessionId,
    required Set<String> routeIds,
    required RemoteInputPacketTransport? transport,
  }) {
    final target = _targets.putIfAbsent(
      peerId,
      () => RemoteInputRouterTarget(peerId),
    );
    target
      ..sessionId = sessionId
      ..routeIds = routeIds
      ..transport = transport;
    if (transport == null && _activePeerId == peerId) _activePeerId = '';
  }

  @override
  void removeTarget(String peerId) {
    _targets.remove(peerId);
    if (_activePeerId == peerId) _activePeerId = '';
  }

  @override
  void route(RemoteInputPacketFrame captured) {
    if (captured.sessionId != _sessionId || _sessionId.isEmpty || _locked) {
      return;
    }
    final event = RemoteInputScrollNormalizer.annotateSourceFrame(
      captured,
      sourcePlatform: _sourcePlatform(),
    );
    _latestSourceSequence = math.max(_latestSourceSequence, event.sequence);
    _trackPressedKey(event);
    final payload = _jsonPayload(event);
    final activation =
        event.eventType == RemoteInputEventType.mouseMove &&
        payload?['activeStart'] == true;
    final target = _targetFor(payload);
    if (target == null || target.transport == null) return;
    final routed = _send(target, event);
    if (!activation) return;
    _activate(
      target,
      targetActivationSequence: routed,
      sourceActivationSequence: event.sequence,
    );
    _onActivated(target.peerId);
  }

  @override
  Future<RemoteInputRouterRelease> release(
    String peerId, {
    int releaseActivationSequence = 0,
  }) async =>
      releaseNow(peerId, releaseActivationSequence: releaseActivationSequence);

  /// [release], answered at once.
  RemoteInputRouterRelease releaseNow(
    String peerId, {
    int releaseActivationSequence = 0,
  }) {
    final target = _targets[peerId];
    final accepted =
        target != null &&
        _activePeerId == peerId &&
        !(releaseActivationSequence > 0 &&
            target.targetActivationSequence > 0 &&
            releaseActivationSequence != target.targetActivationSequence);
    return (
      accepted: accepted,
      latestSourceSequence: _latestSourceSequence,
      sourceActivationSequence:
          target != null && target.sourceActivationSequence > 0
          ? target.sourceActivationSequence
          : _activeSourceActivationSequence,
    );
  }

  @override
  void deactivate() {
    _clearActivation(_targets[_activePeerId]);
    _activePeerId = '';
  }

  @override
  void takePointerBack() {
    final target = _targets[_activePeerId];
    if (target == null) return;
    for (final pressed in _pressedKeys.values) {
      final payload = _jsonPayload(pressed);
      if (payload == null) continue;
      _send(
        target,
        RemoteInputPacketFrame(
          sessionId: pressed.sessionId,
          sequence: 0,
          timestampMicros: DateTime.now().microsecondsSinceEpoch,
          eventType: RemoteInputEventType.key,
          payload: Uint8List.fromList(
            utf8.encode(
              jsonEncode(<String, dynamic>{...payload, 'down': false}),
            ),
          ),
        ),
      );
    }
    _pressedKeys.clear();
    deactivate();
  }

  @override
  void handOff(String peerId, {required Uint8List entry}) {
    final next = _targets[peerId];
    if (next == null || next.transport == null) return;
    final routed = _send(
      next,
      RemoteInputPacketFrame(
        sessionId: next.sessionId,
        sequence: 0,
        timestampMicros: DateTime.now().microsecondsSinceEpoch,
        eventType: RemoteInputEventType.mouseMove,
        payload: entry,
      ),
    );
    final sourceActivationSequence = releaseNow(
      _activePeerId,
    ).sourceActivationSequence;
    _clearActivation(_targets[_activePeerId]);
    _activate(
      next,
      targetActivationSequence: routed,
      sourceActivationSequence: sourceActivationSequence,
    );
    for (final pressed in _pressedKeys.values) {
      _send(next, pressed);
    }
  }

  RemoteInputRouterTarget? _targetFor(Map<String, dynamic>? payload) {
    if (payload != null && payload['activeStart'] == true) {
      final routeId = payload['routeId'] as String? ?? '';
      if (routeId.isNotEmpty) {
        for (final target in _targets.values) {
          if (target.routeIds.contains(routeId)) return target;
        }
      }
    }
    final active = _targets[_activePeerId];
    return active?.transport != null ? active : null;
  }

  int _send(RemoteInputRouterTarget target, RemoteInputPacketFrame packet) {
    final transport = target.transport;
    if (transport == null) return 0;
    _nextRoutedSequence += 1;
    transport.send(
      RemoteInputPacketFrame(
        sessionId: target.sessionId,
        sequence: _nextRoutedSequence,
        timestampMicros: packet.timestampMicros,
        eventType: packet.eventType,
        payload: packet.payload,
      ),
    );
    return _nextRoutedSequence;
  }

  void _activate(
    RemoteInputRouterTarget target, {
    required int targetActivationSequence,
    required int sourceActivationSequence,
  }) {
    // Routed packets and native capture each keep their own sequence.
    target
      ..targetActivationSequence = targetActivationSequence
      ..sourceActivationSequence = sourceActivationSequence;
    _activeSourceActivationSequence = sourceActivationSequence;
    _activePeerId = target.peerId;
  }

  void _clearActivation(RemoteInputRouterTarget? target) {
    target
      ?..targetActivationSequence = 0
      ..sourceActivationSequence = 0;
    _activeSourceActivationSequence = 0;
  }

  void _trackPressedKey(RemoteInputPacketFrame packet) {
    if (packet.eventType != RemoteInputEventType.key) return;
    final payload = _jsonPayload(packet);
    if (payload == null || payload['down'] is! bool) return;
    final semantic = payload['modifierSemantic'] ?? payload['keySemantic'];
    if (semantic == RemoteInputModifierSemantic.capsLock.name) return;
    final identity = semantic?.toString().isNotEmpty == true
        ? semantic.toString()
        : <Object?>[
            payload['sourcePlatform'],
            payload['macKeyCode'],
            payload['windowsScanCode'],
            payload['linuxKeyCode'],
            payload['keyCode'],
          ].join('|');
    if (payload['down'] == true) {
      _pressedKeys[identity] = packet;
    } else {
      _pressedKeys.remove(identity);
    }
  }

  static Map<String, dynamic>? _jsonPayload(RemoteInputPacketFrame packet) {
    try {
      final payload = jsonDecode(utf8.decode(packet.payload));
      if (payload is Map<String, dynamic>) return payload;
      if (payload is Map) return Map<String, dynamic>.from(payload);
      return null;
    } catch (_) {
      return null;
    }
  }
}
