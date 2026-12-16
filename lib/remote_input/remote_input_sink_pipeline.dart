import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:whisper/remote_input/remote_input_failure_reason.dart';
import 'package:whisper/remote_input/remote_input_key_translation.dart';
import 'package:whisper/remote_input/remote_input_protocol.dart';
import 'package:whisper/remote_input/remote_input_scroll.dart';

/// What a paste shortcut from the controlling device does here: go through
/// now, or be held back, perhaps to be pressed again once [replay] says so
/// (the files it pastes have arrived, the same window is still in front).
typedef RemoteInputPasteDecision = ({bool through, Future<bool>? replay});

/// What [RemoteInputSinkPipeline] needs of where it runs.
abstract interface class RemoteInputSinkHost {
  /// Injects one event natively; it fails or times out to end the session.
  Future<void> inject(RemoteInputPacketFrame frame);

  /// A move stamped [stampMicros] by its sender has just been injected.
  void injected(int stampMicros);

  /// The pointer came in across the edge (true) or left (false).
  void activity({required bool active});

  /// A paste shortcut came in from the controlling device.
  Future<RemoteInputPasteDecision> preparePaste();

  /// The text of a phone's text commit went in, or did not.
  void textResult(int sequence, {required bool succeeded});

  /// The session can not go on: the queue overflowed or injection failed.
  void failed(RemoteInputFailureReason reason, Object? error);

  /// A packet came in; for the first few, when tracing.
  void traced(int count);
}

/// What an edge release, reported by injection, needs of the session:
/// whether it came before the pointer was really in, which packets and
/// crossing it follows, and the display edge the pointer came in by.
typedef RemoteInputSinkView = ({
  bool early,
  int latestPacketSequence,
  int latestActivationSequence,
  RemoteInputEdgeMapping? activeEdgeMapping,
});

/// A controlled session's pipeline as the coordinator holds it: here
/// ([RemoteInputSinkPipeline]), or in the realtime isolate, where packets
/// reach it without passing through here.
abstract interface class RemoteInputSink {
  /// Takes the next packet, when packets come through this isolate.
  FutureOr<void> accept(RemoteInputPacketFrame packet);

  /// See [RemoteInputSinkView]; [releaseSequence] and [activationSequence]
  /// are the release's own, 0 when it has none.
  Future<RemoteInputSinkView> view({
    int releaseSequence = 0,
    int activationSequence = 0,
  });

  /// The routes changed (the layout did).
  set routing(RemoteInputControlMessage message);

  set scrollMultiplier(double value);

  /// Nothing more is injected; what is queued is dropped.
  void close();
}

/// What a controlled device does with one session's packets once they are
/// in order (`RemoteInputLaneMerger`): routes the crossing to the display it
/// enters, normalizes scrolling, translates keys, holds a paste back while
/// its files come, and injects one event at a time from a bounded queue in
/// which moves and scrolls merge. It runs where injection runs: the main
/// isolate, or the realtime isolate, beside the lane.
final class RemoteInputSinkPipeline implements RemoteInputSink {
  RemoteInputSinkPipeline({
    required RemoteInputControlMessage routing,
    required bool manual,
    required RemoteInputPlatformKind targetPlatform,
    required RemoteInputPlatformKind sourcePlatform,
    required RemoteInputKeyTranslator? keyTranslator,
    required this.scrollMultiplier,
    required RemoteInputSinkHost host,
    required Duration injectionTimeout,
    bool tracePackets = false,
  }) : _routing = routing,
       _sessionId = routing.sessionId,
       _manual = manual,
       _targetPlatform = targetPlatform,
       _sourcePlatform = sourcePlatform,
       _keyTranslator = keyTranslator,
       _host = host,
       _injectionTimeout = injectionTimeout,
       _tracePackets = tracePackets,
       _sinkActiveEdgeMapping = routing.edgeMappings.firstOrNull;

  static const int maxPendingItems = 256;
  static const int maxPendingBytes = 1024 * 1024;
  static const int _injectionFrameOverheadBytes = 128;
  static const int _packetTraceLimit = 8;

  /// How far the pointer must come in before an edge release is taken: a
  /// release right at the entry is the crossing bouncing back.
  static const double entryReleaseDistance = 16;

  final String _sessionId;
  final bool _manual;
  final RemoteInputPlatformKind _targetPlatform;
  final RemoteInputPlatformKind _sourcePlatform;
  final RemoteInputKeyTranslator? _keyTranslator;
  final RemoteInputSinkHost _host;
  final Duration _injectionTimeout;
  final bool _tracePackets;
  RemoteInputControlMessage _routing;
  @override
  double scrollMultiplier;

  final ListQueue<_PendingInjectionEntry> _pendingInjectionFrames =
      ListQueue<_PendingInjectionEntry>();
  _PendingInjectionEntry? _activeInjectionEntry;
  int _retainedInjectionItems = 0;
  int _retainedInjectionBytes = 0;
  bool _pumping = false;
  bool _stopped = false;
  int _packetTraceCount = 0;

  int _latestPacketSequence = 0;
  int _latestActivationSequence = 0;
  double _entryTravel = 0;
  RemoteInputEdgeMapping? _sinkActiveEdgeMapping;

  /// The last key frame that pressed each modifier, to press it again for a
  /// paste that went ahead later.
  final Map<RemoteInputModifierSemantic, RemoteInputPacketFrame>
  _sinkModifierFrames = <RemoteInputModifierSemantic, RemoteInputPacketFrame>{};
  final Set<RemoteInputModifierSemantic> _sinkPressedModifiers =
      <RemoteInputModifierSemantic>{};
  bool _suppressPasteKeyUp = false;

  /// The newest packet taken, and the newest crossing among them.
  int get latestPacketSequence => _latestPacketSequence;
  int get latestActivationSequence => _latestActivationSequence;

  /// The display edge the pointer came in by, as the routes say.
  RemoteInputEdgeMapping? get activeEdgeMapping => _sinkActiveEdgeMapping;

  /// Events queued or being injected, and the bytes they hold.
  int get retainedItems => _retainedInjectionItems;
  int get retainedBytes => _retainedInjectionBytes;

  /// Whether an edge release reported by injection, for [releaseSequence]
  /// and [activationSequence] (0: the latest), came before the pointer was
  /// really in.
  bool isEarlyEdgeRelease({
    int releaseSequence = 0,
    int activationSequence = 0,
  }) {
    final release = releaseSequence > 0
        ? releaseSequence
        : _latestPacketSequence;
    final activation = activationSequence > 0
        ? activationSequence
        : _latestActivationSequence;
    return activation > 0 && release > 0 && _entryTravel < entryReleaseDistance;
  }

  @override
  Future<RemoteInputSinkView> view({
    int releaseSequence = 0,
    int activationSequence = 0,
  }) async => (
    early: isEarlyEdgeRelease(
      releaseSequence: releaseSequence,
      activationSequence: activationSequence,
    ),
    latestPacketSequence: _latestPacketSequence,
    latestActivationSequence: _latestActivationSequence,
    activeEdgeMapping: _sinkActiveEdgeMapping,
  );

  @override
  set routing(RemoteInputControlMessage message) {
    _routing = message;
    _sinkActiveEdgeMapping = message.edgeMappings.firstOrNull;
  }

  @override
  void close() {
    _stopped = true;
    _activeInjectionEntry = null;
    _pendingInjectionFrames.clear();
    _retainedInjectionItems = 0;
    _retainedInjectionBytes = 0;
  }

  /// Takes the next packet of the session, in order. A paste shortcut may
  /// hold everything behind it until its files are here, briefly.
  @override
  FutureOr<void> accept(RemoteInputPacketFrame packet) {
    if (_stopped) return null;
    final routing = _routing;
    final routedPacket = _routeSinkActiveStartPacket(packet, routing);
    final isNew =
        packet.sessionId == _sessionId &&
        packet.sequence > _latestPacketSequence;
    if (isNew) _latestPacketSequence = packet.sequence;
    if (packet.sessionId == _sessionId && _isActivationStartPacket(packet)) {
      _latestActivationSequence = packet.sequence;
      _entryTravel = 0;
      if (isNew && !_manual) _host.activity(active: true);
    } else if (packet.sessionId == _sessionId &&
        _latestActivationSequence > 0) {
      _entryTravel += _sinkEntryDelta(packet, routing.layoutEdge);
    }
    if (isNew && !_manual && packet.eventType == RemoteInputEventType.release) {
      _host.activity(active: false);
    }
    final scrollNormalized = RemoteInputScrollNormalizer.normalizeForTarget(
      routedPacket,
      targetPlatform: _targetPlatform,
      scrollMultiplier: scrollMultiplier,
      fallbackSourcePlatform: _sourcePlatform,
    );
    // Manual packets carry an explicit target key code from the shared table.
    // Android is not a desktop capture platform and needs no key inference.
    final translated = _manual
        ? <RemoteInputPacketFrame>[scrollNormalized]
        : _keyTranslator?.translateFrame(scrollNormalized) ??
              <RemoteInputPacketFrame>[scrollNormalized];
    final intercepted = _manual ? translated : _interceptPaste(translated);
    if (_tracePackets && _packetTraceCount < _packetTraceLimit) {
      _packetTraceCount++;
      _host.traced(_packetTraceCount);
    }
    if (intercepted is Future<List<RemoteInputPacketFrame>>) {
      return intercepted.then(_enqueue);
    }
    _enqueue(intercepted);
    return null;
  }

  /// A paste shortcut asks the host first; modifiers are followed so a
  /// paste pressed again later can be wrapped in them.
  FutureOr<List<RemoteInputPacketFrame>> _interceptPaste(
    List<RemoteInputPacketFrame> frames,
  ) {
    if (frames.length != 1 ||
        frames.single.eventType != RemoteInputEventType.key) {
      return frames;
    }
    final payload = _keyPayload(frames.single);
    if (payload == null) {
      return frames;
    }
    final down = payload['down'] == true;
    final modifierName = payload['modifierSemantic'];
    if (modifierName is String) {
      final modifier = RemoteInputModifierSemantic.values
          .where((value) => value.name == modifierName)
          .firstOrNull;
      if (modifier != null) {
        if (down) {
          _sinkPressedModifiers.add(modifier);
          _sinkModifierFrames[modifier] = frames.single;
        } else {
          _sinkPressedModifiers.remove(modifier);
        }
      }
      return frames;
    }
    if (payload['keySemantic'] != 'keyV') {
      return frames;
    }
    if (!down && _suppressPasteKeyUp) {
      _suppressPasteKeyUp = false;
      return const <RemoteInputPacketFrame>[];
    }
    final primaryModifier = _targetPlatform == RemoteInputPlatformKind.macos
        ? RemoteInputModifierSemantic.meta
        : RemoteInputModifierSemantic.control;
    if (!down || !_sinkPressedModifiers.contains(primaryModifier)) {
      return frames;
    }
    return _host.preparePaste().then((decision) {
      if (_stopped) return const <RemoteInputPacketFrame>[];
      if (decision.through) return frames;
      _suppressPasteKeyUp = true;
      final replay = decision.replay;
      if (replay != null) {
        final chord = _pasteChord(frames.single, primaryModifier);
        unawaited(
          replay.then((paste) {
            if (paste && !_stopped) _enqueue(chord());
          }),
        );
      }
      return const <RemoteInputPacketFrame>[];
    });
  }

  // Admit packets to this bounded queue without waiting for native execution.
  // Otherwise the serialized WebSocket receiver prevents moves from coalescing.
  void _enqueue(List<RemoteInputPacketFrame> frames) {
    if (_stopped) return;
    for (final frame in frames) {
      if (frame.sessionId != _sessionId) continue;
      if (_appendPendingInjectionFrame(frame)) continue;
      _fail(RemoteInputFailureReason.injection, null);
      return;
    }
    if (!_pumping) unawaited(_drain());
  }

  Future<void> _drain() async {
    _pumping = true;
    try {
      while (!_stopped && _pendingInjectionFrames.isNotEmpty) {
        final entry = _pendingInjectionFrames.removeFirst();
        _activeInjectionEntry = entry;
        final text = entry.frame.eventType == RemoteInputEventType.textCommit;
        try {
          await _host.inject(entry.frame).timeout(_injectionTimeout);
          if (entry.frame.eventType == RemoteInputEventType.mouseMove) {
            _host.injected(entry.stampMicros);
          }
          if (text && !_stopped) {
            _host.textResult(entry.frame.sequence, succeeded: true);
          }
        } catch (error) {
          if (!_stopped) {
            if (text) {
              try {
                _host.textResult(entry.frame.sequence, succeeded: false);
              } catch (_) {}
            }
            _fail(RemoteInputFailureReason.injection, error);
          }
          return;
        } finally {
          if (!_stopped && identical(_activeInjectionEntry, entry)) {
            _activeInjectionEntry = null;
            _retainedInjectionItems--;
            _retainedInjectionBytes -= entry.byteLength;
          }
        }
      }
    } finally {
      _pumping = false;
    }
  }

  void _fail(RemoteInputFailureReason reason, Object? error) {
    if (_stopped) return;
    close();
    _host.failed(reason, error);
  }

  bool _appendPendingInjectionFrame(RemoteInputPacketFrame frame) {
    if (_pendingInjectionFrames.isNotEmpty) {
      final previous = _pendingInjectionFrames.last;
      final coalesced = _coalesceQueuedInjectionFrame(previous.frame, frame);
      if (coalesced != null) {
        final coalescedBytes = _retainedFrameBytes(coalesced);
        final nextRetainedBytes =
            _retainedInjectionBytes - previous.byteLength + coalescedBytes;
        if (nextRetainedBytes > maxPendingBytes) {
          return false;
        }
        previous
          ..frame = coalesced
          ..byteLength = coalescedBytes;
        _retainedInjectionBytes = nextRetainedBytes;
        return true;
      }
    }
    final byteLength = _retainedFrameBytes(frame);
    if (_retainedInjectionItems >= maxPendingItems ||
        byteLength > maxPendingBytes - _retainedInjectionBytes) {
      return false;
    }
    _pendingInjectionFrames.add(
      _PendingInjectionEntry(frame: frame, byteLength: byteLength),
    );
    _retainedInjectionItems++;
    _retainedInjectionBytes += byteLength;
    return true;
  }

  int _retainedFrameBytes(RemoteInputPacketFrame frame) {
    return frame.payload.length +
        frame.sessionId.length * 2 +
        _injectionFrameOverheadBytes;
  }

  RemoteInputPacketFrame? _coalesceQueuedInjectionFrame(
    RemoteInputPacketFrame previous,
    RemoteInputPacketFrame next,
  ) {
    if (previous.sessionId != next.sessionId ||
        previous.eventType != next.eventType) {
      return null;
    }
    return switch (next.eventType) {
      RemoteInputEventType.mouseMove => _coalesceQueuedMouseMove(
        previous,
        next,
      ),
      RemoteInputEventType.mouseWheel => _coalesceQueuedMouseWheel(
        previous,
        next,
      ),
      _ => null,
    };
  }

  RemoteInputPacketFrame? _coalesceQueuedMouseMove(
    RemoteInputPacketFrame previous,
    RemoteInputPacketFrame next,
  ) {
    final previousPayload = _mousePayload(previous);
    final nextPayload = _mousePayload(next);
    if (previousPayload == null || nextPayload == null) {
      return null;
    }
    if (previousPayload['activeStart'] == true ||
        nextPayload['activeStart'] == true ||
        !_payloadsMatchExcept(previousPayload, nextPayload, const <String>{
          'deltaX',
          'deltaY',
          'x',
          'y',
        })) {
      return null;
    }
    final mergedPayload = Map<String, dynamic>.from(nextPayload);
    mergedPayload['activeStart'] = false;
    mergedPayload['deltaX'] =
        _numberPayload(previousPayload['deltaX']) +
        _numberPayload(nextPayload['deltaX']);
    mergedPayload['deltaY'] =
        _numberPayload(previousPayload['deltaY']) +
        _numberPayload(nextPayload['deltaY']);
    return _copyPacketWithPayload(next, mergedPayload);
  }

  RemoteInputPacketFrame? _coalesceQueuedMouseWheel(
    RemoteInputPacketFrame previous,
    RemoteInputPacketFrame next,
  ) {
    final previousPayload = _mousePayload(previous);
    final nextPayload = _mousePayload(next);
    const additiveKeys = <String>{
      'deltaX',
      'deltaY',
      'scrollDeltaX',
      'scrollDeltaY',
      'pointDeltaX',
      'pointDeltaY',
      'fixedDeltaX',
      'fixedDeltaY',
      'preciseDeltaX',
      'preciseDeltaY',
    };
    if (previousPayload == null ||
        nextPayload == null ||
        !_payloadsMatchExcept(previousPayload, nextPayload, additiveKeys)) {
      return null;
    }
    final mergedPayload = Map<String, dynamic>.from(nextPayload);
    var mergedAny = false;
    for (final key in additiveKeys) {
      if (!previousPayload.containsKey(key) && !nextPayload.containsKey(key)) {
        continue;
      }
      mergedPayload[key] =
          _numberPayload(previousPayload[key]) +
          _numberPayload(nextPayload[key]);
      mergedAny = true;
    }
    return mergedAny ? _copyPacketWithPayload(next, mergedPayload) : null;
  }

  bool _payloadsMatchExcept(
    Map<String, dynamic> first,
    Map<String, dynamic> second,
    Set<String> ignoredKeys,
  ) {
    final keys = <String>{...first.keys, ...second.keys}
      ..removeAll(ignoredKeys);
    for (final key in keys) {
      if (!first.containsKey(key) ||
          !second.containsKey(key) ||
          jsonEncode(first[key]) != jsonEncode(second[key])) {
        return false;
      }
    }
    return true;
  }

  RemoteInputPacketFrame _copyPacketWithPayload(
    RemoteInputPacketFrame packet,
    Map<String, dynamic> payload,
  ) {
    return RemoteInputPacketFrame(
      sessionId: packet.sessionId,
      sequence: packet.sequence,
      timestampMicros: packet.timestampMicros,
      eventType: packet.eventType,
      payload: Uint8List.fromList(utf8.encode(jsonEncode(payload))),
    );
  }

  RemoteInputPacketFrame _routeSinkActiveStartPacket(
    RemoteInputPacketFrame packet,
    RemoteInputControlMessage message,
  ) {
    if (packet.sessionId != message.sessionId ||
        packet.eventType != RemoteInputEventType.mouseMove ||
        message.edgeMappings.isEmpty) {
      return packet;
    }
    final payload = _mousePayload(packet);
    if (payload == null || payload['activeStart'] != true) {
      return packet;
    }
    final sourceEdge =
        _sourceEdgeForPayload(payload) ??
        message.sourceEdge ??
        message.layoutEdge;
    if (sourceEdge == null) {
      return packet;
    }
    final sourceCoordinate = _sourceCoordinateForPayload(
      payload,
      message,
      sourceEdge: sourceEdge,
    );
    final routeId = payload['routeId'] as String? ?? '';
    final routeMapping = routeId.isNotEmpty
        ? _edgeMappingForRouteId(routeId, message.edgeMappings)
        : null;
    final coordinateMapping = sourceCoordinate == null
        ? null
        : _edgeMappingForSourceCoordinate(
            sourceCoordinate,
            message.edgeMappings,
            sourceEdge: sourceEdge,
          );
    final mapping = routeMapping ?? coordinateMapping;
    if (mapping == null) {
      return packet;
    }
    final routeEdgeUnit = routeMapping != null && payload['edgeUnit'] is num
        ? _numberPayload(payload['edgeUnit']).clamp(0, 1).toDouble()
        : null;
    final mappedSourceCoordinate = routeEdgeUnit == null
        ? sourceCoordinate ??
              _sourceCoordinateForPayload(
                payload,
                message,
                sourceEdge: mapping.sourceEdge,
              )
        : null;
    if (routeEdgeUnit == null && mappedSourceCoordinate == null) {
      return packet;
    }
    _sinkActiveEdgeMapping = mapping;
    final routedPayload = Map<String, dynamic>.from(payload);
    routedPayload['edgeUnit'] =
        routeEdgeUnit ??
        mapping.edgeUnitForSourceCoordinate(mappedSourceCoordinate!);
    routedPayload['routeId'] = mapping.effectiveRouteId;
    routedPayload['sinkDisplayId'] = mapping.sinkDisplayId;
    routedPayload['sinkEdge'] = mapping.sinkEdge.name;
    routedPayload['sinkSegmentStart'] = mapping.sinkSegmentStart;
    routedPayload['sinkSegmentEnd'] = mapping.sinkSegmentEnd;
    return RemoteInputPacketFrame(
      sessionId: packet.sessionId,
      sequence: packet.sequence,
      timestampMicros: packet.timestampMicros,
      eventType: packet.eventType,
      payload: Uint8List.fromList(utf8.encode(jsonEncode(routedPayload))),
    );
  }

  double? _sourceCoordinateForPayload(
    Map<String, dynamic> payload,
    RemoteInputControlMessage message, {
    required RemoteInputEdge sourceEdge,
  }) {
    final value =
        sourceEdge == RemoteInputEdge.left ||
            sourceEdge == RemoteInputEdge.right
        ? payload['y']
        : payload['x'];
    if (value is num) {
      return value.toDouble();
    }
    if (message.sourceSegmentEnd > message.sourceSegmentStart &&
        payload['edgeUnit'] is num) {
      final edgeUnit = _numberPayload(
        payload['edgeUnit'],
      ).clamp(0, 1).toDouble();
      final matchingMappings = message.edgeMappings
          .where((mapping) => mapping.sourceEdge == sourceEdge)
          .toList(growable: false);
      if (matchingMappings.length == 1) {
        return matchingMappings.single.sourceCoordinateForEdgeUnit(edgeUnit);
      }
      return message.sourceSegmentStart +
          (message.sourceSegmentEnd - message.sourceSegmentStart) * edgeUnit;
    }
    return null;
  }

  RemoteInputEdgeMapping? _edgeMappingForRouteId(
    String routeId,
    List<RemoteInputEdgeMapping> mappings,
  ) {
    for (final mapping in mappings) {
      if (mapping.effectiveRouteId == routeId) {
        return mapping;
      }
    }
    return null;
  }

  RemoteInputEdgeMapping? _edgeMappingForSourceCoordinate(
    double coordinate,
    List<RemoteInputEdgeMapping> mappings, {
    required RemoteInputEdge sourceEdge,
  }) {
    for (final mapping in mappings) {
      if (mapping.sourceEdge != sourceEdge) {
        continue;
      }
      if (mapping.containsSourceCoordinate(coordinate, tolerance: 1)) {
        return mapping;
      }
    }
    return null;
  }

  RemoteInputEdge? _sourceEdgeForPayload(Map<String, dynamic> payload) {
    final edgeName = payload['edge'];
    if (edgeName is! String) {
      return null;
    }
    for (final edge in RemoteInputEdge.values) {
      if (edge.name == edgeName) {
        return edge;
      }
    }
    return null;
  }

  double _sinkEntryDelta(
    RemoteInputPacketFrame packet,
    RemoteInputEdge? layoutEdge,
  ) {
    if (packet.eventType != RemoteInputEventType.mouseMove) {
      return 0;
    }
    final payload = _mousePayload(packet);
    if (payload == null) {
      return 0;
    }
    final deltaX = _numberPayload(payload['deltaX']);
    final deltaY = _numberPayload(payload['deltaY']);
    final edge = (payload['edge'] as String?) ?? layoutEdge?.name ?? 'right';
    switch (edge) {
      case 'left':
        return deltaX < 0 ? -deltaX : 0;
      case 'top':
        return deltaY < 0 ? -deltaY : 0;
      case 'bottom':
        return deltaY > 0 ? deltaY : 0;
      case 'right':
      default:
        return deltaX > 0 ? deltaX : 0;
    }
  }

  Map<String, dynamic>? _mousePayload(RemoteInputPacketFrame packet) {
    try {
      final payload = jsonDecode(utf8.decode(packet.payload));
      if (payload is Map<String, dynamic>) {
        return payload;
      }
      if (payload is Map) {
        return Map<String, dynamic>.from(payload);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  double _numberPayload(Object? value) {
    if (value is num) {
      return value.toDouble();
    }
    return 0;
  }

  bool _isActivationStartPacket(RemoteInputPacketFrame packet) {
    if (packet.eventType != RemoteInputEventType.mouseMove) {
      return false;
    }
    final payload = _mousePayload(packet);
    return payload != null && payload['activeStart'] == true;
  }

  Map<String, dynamic>? _keyPayload(RemoteInputPacketFrame frame) {
    try {
      final decoded = jsonDecode(utf8.decode(frame.payload));
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  RemoteInputPacketFrame _restamped(
    RemoteInputPacketFrame frame, {
    bool down = true,
  }) {
    final payload = _keyPayload(frame) ?? <String, dynamic>{};
    payload['down'] = down;
    return RemoteInputPacketFrame(
      sessionId: frame.sessionId,
      sequence: frame.sequence,
      timestampMicros: DateTime.now().microsecondsSinceEpoch,
      eventType: frame.eventType,
      payload: Uint8List.fromList(utf8.encode(jsonEncode(payload))),
    );
  }

  /// The paste shortcut once more: [pasteDown] and its release, inside the
  /// [modifier]'s press and release unless that is still held down by then.
  List<RemoteInputPacketFrame> Function() _pasteChord(
    RemoteInputPacketFrame pasteDown,
    RemoteInputModifierSemantic modifier,
  ) {
    final modifierDown = _sinkModifierFrames[modifier];
    return () {
      final held = _sinkPressedModifiers.contains(modifier);
      final wrap = !held && modifierDown != null;
      return <RemoteInputPacketFrame>[
        if (wrap) _restamped(modifierDown),
        _restamped(pasteDown),
        _restamped(pasteDown, down: false),
        if (wrap) _restamped(modifierDown, down: false),
      ];
    };
  }
}

final class _PendingInjectionEntry {
  _PendingInjectionEntry({required this.frame, required this.byteLength})
    : stampMicros = frame.timestampMicros;

  RemoteInputPacketFrame frame;
  int byteLength;

  /// The sender's stamp of the oldest move merged into [frame], which waited
  /// the longest.
  final int stampMicros;
}
