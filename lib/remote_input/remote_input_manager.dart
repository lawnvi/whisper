import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:whisper/remote_input/realtime/remote_input_realtime.dart';
import 'package:whisper/remote_input/remote_input_datagrams.dart';
import 'package:whisper/remote_input/remote_input_lane.dart';
import 'package:whisper/remote_input/remote_input_lane_report.dart';
import 'package:whisper/remote_input/remote_input_lifecycle.dart';
import 'package:whisper/remote_input/remote_input_protocol.dart';
import 'package:whisper/socket/datagram_endpoint.dart';
import 'package:whisper/socket/media_channel_dial.dart';
import 'package:whisper/socket/media_channel_registry.dart';
import 'package:whisper/socket/packet_byte_transport.dart';
import 'package:whisper/socket/session_upgrade_token_registry.dart';

typedef RemoteInputPacketCallback =
    FutureOr<void> Function(RemoteInputPacketFrame packet);
typedef RemoteClipboardSessionCleaner =
    Future<void> Function({required String peerId, required String sessionId});

enum RemoteInputSessionState { offering, connected, stopped, failed }

class RemoteInputSession {
  const RemoteInputSession({
    required this.sessionId,
    required this.sourcePeerId,
    required this.sinkPeerId,
    required this.layoutEdge,
    required this.releaseHotkey,
    required this.state,
    this.mode = RemoteInputMode.edgeTraversal,
    this.remoteClipboardV1 = false,
  });

  final String sessionId;
  final String sourcePeerId;
  final String sinkPeerId;
  final RemoteInputEdge? layoutEdge;
  final String releaseHotkey;
  final RemoteInputSessionState state;
  final RemoteInputMode mode;
  final bool remoteClipboardV1;

  RemoteInputSession copyWith({RemoteInputSessionState? state}) {
    return RemoteInputSession(
      sessionId: sessionId,
      sourcePeerId: sourcePeerId,
      sinkPeerId: sinkPeerId,
      layoutEdge: layoutEdge,
      releaseHotkey: releaseHotkey,
      state: state ?? this.state,
      mode: mode,
      remoteClipboardV1: remoteClipboardV1,
    );
  }
}

class RemoteInputManager {
  static const int maxPacketPayloadBytes = 64 * 1024;
  static const int maxChannelMessageBytes =
      maxPacketPayloadBytes + AuthenticatedMediaPacketEnvelope.overheadBytes;

  RemoteInputManager({this.onPacket, Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  static final RemoteInputManager shared = RemoteInputManager();

  RemoteInputPacketCallback? onPacket;
  void Function(String sessionId)? onSessionClosed;
  final RemoteInputLifecycle lifecycle = RemoteInputLifecycle();
  RemoteClipboardSessionCleaner? _sessionCleaner;
  final Map<String, String> _sessionPeerIds = <String, String>{};
  final Map<String, Future<void>> _sessionCloses = <String, Future<void>>{};
  final Uuid _uuid;
  final Map<String, RemoteInputSession> _sessions =
      <String, RemoteInputSession>{};

  /// Sessions this side accepted with a UDP lane.
  final Set<String> _datagramSessions = <String>{};

  /// The lanes of those sessions, once their WebSocket is attached.
  final Map<String, DatagramPath> _answerLanes = <String, DatagramPath>{};

  /// Whether the controlling side's UDP lane for [sessionId] is answering;
  /// null when that session has none. See `RemoteInputControllerWatch`.
  bool? controllerLaneHealthy(String sessionId) =>
      _answerLanes[sessionId]?.healthy;

  @visibleForTesting
  void debugSetControllerLane(String sessionId, DatagramPath lane) =>
      _answerLanes[sessionId] = lane;

  /// The moves injected for each attached session, for its lane report.
  final Map<String, InjectedMoves> _injected = <String, InjectedMoves>{};

  /// A move of [sessionId], stamped [stampMicros] by its sender, has just
  /// been injected.
  void noteInjected(String sessionId, int stampMicros) =>
      _injected[sessionId]?.add(stampMicros);

  void _forgetLane(String sessionId, DatagramPath? lane) {
    if (lane != null && identical(_answerLanes[sessionId], lane)) {
      _answerLanes.remove(sessionId);
    }
    lane?.close();
  }

  final MediaChannelRegistry _channels = MediaChannelRegistry(
    MediaRoute.input,
    maxPayloadBytes: maxPacketPayloadBytes,
  );

  RemoteInputSession? session(String sessionId) => _sessions[sessionId];
  int get activeChannelCount => _channels.activeCount;
  bool get hasActiveChannels => _channels.activeCount > 0;
  bool get isClosingChannels => _channels.isClosing;

  void configureSessionCleanup(RemoteClipboardSessionCleaner cleanup) {
    _sessionCleaner = cleanup;
  }

  RemoteInputControlMessage createOffer({
    required String sourcePeerId,
    required String sinkPeerId,
    RemoteInputEdge? layoutEdge,
    RemoteInputMode mode = RemoteInputMode.edgeTraversal,
    required String releaseHotkey,
    String sourcePlatform = '',
    String sinkPlatform = '',
    String sourceDisplayId = '',
    RemoteInputEdge? sourceEdge,
    int sourceSegmentStart = 0,
    int sourceSegmentEnd = 0,
    String sinkDisplayId = '',
    RemoteInputEdge? sinkEdge,
    int sinkSegmentStart = 0,
    int sinkSegmentEnd = 0,
    List<RemoteInputEdgeMapping> edgeMappings =
        const <RemoteInputEdgeMapping>[],
    bool remoteClipboardV1 = false,
  }) {
    final sessionId = _uuid.v4();
    _sessionPeerIds[sessionId] = sinkPeerId;
    _sessions[sessionId] = RemoteInputSession(
      sessionId: sessionId,
      sourcePeerId: sourcePeerId,
      sinkPeerId: sinkPeerId,
      layoutEdge: layoutEdge,
      mode: mode,
      releaseHotkey: releaseHotkey,
      state: RemoteInputSessionState.offering,
      remoteClipboardV1: remoteClipboardV1,
    );
    return RemoteInputControlMessage(
      action: RemoteInputControlAction.offer,
      mode: mode,
      sessionId: sessionId,
      sourcePeerId: sourcePeerId,
      sinkPeerId: sinkPeerId,
      layoutEdge: layoutEdge,
      releaseHotkey: releaseHotkey,
      transport: RemoteInputTransport.websocket,
      path: '/input',
      sourcePlatform: sourcePlatform,
      sinkPlatform: sinkPlatform,
      sourceDisplayId: sourceDisplayId,
      sourceEdge: sourceEdge,
      sourceSegmentStart: sourceSegmentStart,
      sourceSegmentEnd: sourceSegmentEnd,
      sinkDisplayId: sinkDisplayId,
      sinkEdge: sinkEdge,
      sinkSegmentStart: sinkSegmentStart,
      sinkSegmentEnd: sinkSegmentEnd,
      edgeMappings: edgeMappings,
      remoteClipboardV1: remoteClipboardV1,
      datagrams:
          mode == RemoteInputMode.edgeTraversal &&
          RemoteInputDatagrams.canOffer,
    );
  }

  RemoteInputControlMessage acceptOffer(
    RemoteInputControlMessage offer, {
    String sinkPlatform = '',
    bool remoteClipboardV1 = false,
  }) {
    if (offer.mode == RemoteInputMode.edgeTraversal &&
        offer.layoutEdge == null) {
      return RemoteInputControlMessage(
        action: RemoteInputControlAction.error,
        sessionId: offer.sessionId,
        sourcePeerId: offer.sourcePeerId,
        sinkPeerId: offer.sinkPeerId,
        errorMessage: 'remote input offer missing layout edge',
      );
    }
    _sessionPeerIds[offer.sessionId] = offer.sourcePeerId;
    _sessions[offer.sessionId] = RemoteInputSession(
      sessionId: offer.sessionId,
      sourcePeerId: offer.sourcePeerId,
      sinkPeerId: offer.sinkPeerId,
      layoutEdge: offer.layoutEdge,
      mode: offer.mode,
      releaseHotkey: offer.releaseHotkey,
      state: RemoteInputSessionState.connected,
      remoteClipboardV1: offer.remoteClipboardV1 && remoteClipboardV1,
    );
    final datagramPort = RemoteInputDatagrams.portForAccept(offer);
    if (datagramPort > 0) _datagramSessions.add(offer.sessionId);
    return RemoteInputControlMessage(
      action: RemoteInputControlAction.accept,
      datagramPort: datagramPort,
      sessionId: offer.sessionId,
      sourcePeerId: offer.sourcePeerId,
      sinkPeerId: offer.sinkPeerId,
      transport: offer.transport,
      path: offer.path,
      layoutEdge: offer.layoutEdge,
      mode: offer.mode,
      sourceDisplayId: offer.sourceDisplayId,
      sourceEdge: offer.sourceEdge,
      sourceSegmentStart: offer.sourceSegmentStart,
      sourceSegmentEnd: offer.sourceSegmentEnd,
      sinkDisplayId: offer.sinkDisplayId,
      sinkEdge: offer.sinkEdge,
      sinkSegmentStart: offer.sinkSegmentStart,
      sinkSegmentEnd: offer.sinkSegmentEnd,
      edgeMappings: offer.edgeMappings,
      releaseHotkey: offer.releaseHotkey,
      sourcePlatform: offer.sourcePlatform,
      sinkPlatform: sinkPlatform.isNotEmpty ? sinkPlatform : offer.sinkPlatform,
      remoteClipboardV1: offer.remoteClipboardV1 && remoteClipboardV1,
    );
  }

  void handleControlMessage(RemoteInputControlMessage message) {
    switch (message.action) {
      case RemoteInputControlAction.offer:
        if (message.mode == RemoteInputMode.manual ||
            message.layoutEdge != null) {
          _sessions[message.sessionId] = RemoteInputSession(
            sessionId: message.sessionId,
            sourcePeerId: message.sourcePeerId,
            sinkPeerId: message.sinkPeerId,
            layoutEdge: message.layoutEdge,
            mode: message.mode,
            releaseHotkey: message.releaseHotkey,
            state: RemoteInputSessionState.offering,
            remoteClipboardV1: message.remoteClipboardV1,
          );
        }
        break;
      case RemoteInputControlAction.accept:
        final current = _sessions[message.sessionId];
        final layoutEdge = message.layoutEdge ?? current?.layoutEdge;
        _sessions[message.sessionId] = RemoteInputSession(
          sessionId: message.sessionId,
          sourcePeerId: message.sourcePeerId,
          sinkPeerId: message.sinkPeerId,
          layoutEdge: layoutEdge,
          mode: message.mode,
          releaseHotkey: message.releaseHotkey.isNotEmpty
              ? message.releaseHotkey
              : current?.releaseHotkey ?? '',
          state: RemoteInputSessionState.connected,
          remoteClipboardV1:
              current?.remoteClipboardV1 == true && message.remoteClipboardV1,
        );
        break;
      case RemoteInputControlAction.release:
      case RemoteInputControlAction.textResult:
      case RemoteInputControlAction.routes:
      case RemoteInputControlAction.dialBack:
        break;
      case RemoteInputControlAction.stop:
      case RemoteInputControlAction.reject:
        stopSession(message.sessionId);
        break;
      case RemoteInputControlAction.error:
        final current = _sessions[message.sessionId];
        if (current != null) {
          _sessions[message.sessionId] = current.copyWith(
            state: RemoteInputSessionState.failed,
          );
        }
        break;
    }
  }

  Future<void> stopSession(String sessionId) {
    final existing = _sessionCloses[sessionId];
    if (existing != null) return existing;
    final current = _sessions[sessionId];
    if (current != null) {
      _sessions[sessionId] = current.copyWith(
        state: RemoteInputSessionState.stopped,
      );
    }
    final peerId = _sessionPeerIds.remove(sessionId);
    _datagramSessions.remove(sessionId);
    final cleaner = _sessionCleaner;
    final completer = Completer<void>();
    final closing = completer.future;
    _sessionCloses[sessionId] = closing;
    unawaited(closing.catchError((Object _) {}));
    unawaited(
      Future.wait<void>([
            if (cleaner != null && peerId != null)
              Future<void>.sync(
                () => cleaner(peerId: peerId, sessionId: sessionId),
              ),
            closeSessionChannels(
              sessionId,
              peerId: current?.sourcePeerId,
              namespace: 'remote-input',
            ),
          ])
          .then<void>(
            (_) => completer.complete(),
            onError: (Object error, StackTrace stackTrace) =>
                completer.completeError(error, stackTrace),
          )
          .whenComplete(() {
            if (identical(_sessionCloses[sessionId], closing)) {
              _sessionCloses.remove(sessionId);
            }
          }),
    );
    return closing;
  }

  Future<void> closeSessionChannels(
    String sessionId, {
    String? peerId,
    String? namespace,
  }) => _channels.closeSession(sessionId, peerId: peerId, namespace: namespace);

  Future<void> closePeerChannels(String peerId) => _channels.closePeer(peerId);

  Future<void> closeSupersededPeerChannels(
    String peerId, {
    required Uint8List mediaMacKey,
  }) => _channels.closeSuperseded(peerId, mediaMacKey: mediaMacKey);

  FutureOr<void> handlePacketBytes(
    Uint8List bytes, {
    String? expectedSessionId,
  }) {
    final packet = RemoteInputPacketFrame.decode(bytes);
    if (expectedSessionId != null && packet.sessionId != expectedSessionId) {
      throw const FormatException('remote input packet session mismatch');
    }
    return _deliver(packet);
  }

  FutureOr<void> _deliver(RemoteInputPacketFrame packet) {
    final activeSession = _sessions[packet.sessionId];
    if (activeSession?.state != RemoteInputSessionState.connected) {
      return Future<void>.value();
    }
    final callback = onPacket;
    if (callback == null) {
      return Future<void>.value();
    }
    return callback(packet);
  }

  /// [attachChannel] for a session whose packets are merged and injected
  /// in the realtime isolate: its lane is answered there and sends there.
  bool _attachToRealtime(
    WebSocketChannel channel, {
    required SessionUpgradeClaim claim,
    required RemoteInputPacketFrame Function(Uint8List bytes) framed,
  }) {
    final lane = _datagramSessions.contains(claim.sessionId)
        ? claim.withMediaPacketContext(
            (mediaMacKey, channelBinding) => RemoteInputDatagrams.answer(
              mediaKey: mediaMacKey,
              channelBinding: channelBinding,
              sessionId: claim.sessionId,
              peerId: claim.peerId,
              // Lane packets of a session with a pipeline stay over there.
              onData: (_) {},
            ),
          )
        : null;
    if (lane != null) _answerLanes[claim.sessionId] = lane;
    try {
      final attached = _channels.attach(
        channel,
        claim: claim,
        onPacket: (payload) => _deliver(framed(payload)),
        onClosing: () {
          if (_sessions[claim.sessionId]?.state ==
              RemoteInputSessionState.connected) {
            stopSession(claim.sessionId);
            onSessionClosed?.call(claim.sessionId);
          }
        },
        onClosed: (_) => _forgetLane(claim.sessionId, lane),
      );
      if (!attached) _forgetLane(claim.sessionId, lane);
      return attached;
    } catch (_) {
      _forgetLane(claim.sessionId, lane);
      rethrow;
    }
  }

  bool canAttachClaim(
    SessionUpgradeClaim claim, {
    bool Function(SessionUpgradeClaim claim)? claimValidator,
  }) {
    if (!_channels.isForRoute(claim) ||
        claimValidator?.call(claim) == false ||
        _channels.hasChannelFor(claim)) {
      return false;
    }
    final session = _sessions[claim.sessionId];
    return session?.state == RemoteInputSessionState.connected &&
        session?.sourcePeerId == claim.peerId;
  }

  bool attachChannel(
    WebSocketChannel channel, {
    required SessionUpgradeClaim claim,
    bool Function(SessionUpgradeClaim claim)? claimValidator,
  }) {
    if (!canAttachClaim(claim, claimValidator: claimValidator)) {
      unawaited(channel.sink.close().catchError((Object _) {}));
      return false;
    }
    RemoteInputPacketFrame framed(Uint8List bytes) {
      final packet = RemoteInputPacketFrame.decode(bytes);
      if (packet.sessionId != claim.sessionId) {
        throw const FormatException('remote input packet session mismatch');
      }
      return packet;
    }

    // A session injected from the realtime isolate merges its packets there:
    // the lane's go straight to it, the WebSocket's by [onPacket].
    if (RemoteInputRealtime.shared.sinkFor(claim.sessionId) != null) {
      return _attachToRealtime(channel, claim: claim, framed: framed);
    }
    // Packets from both ways go through one merger and then one at a time
    // into the session, as the WebSocket alone always did.
    Future<void> tail = Future<void>.value();
    final merger = RemoteInputLaneMerger(
      (packet) => tail = tail.then((_) => _deliver(packet)),
    );
    final injected = _injected[claim.sessionId] = InjectedMoves();
    final report = RemoteInputLaneReport(RemoteInputLaneSide.receiver, () {
      final window = merger.takeWindow();
      final injection = injected.take();
      return window == null ? null : {...window, ...?injection};
    });
    final lane = _datagramSessions.contains(claim.sessionId)
        ? claim.withMediaPacketContext(
            (mediaMacKey, channelBinding) => RemoteInputDatagrams.answer(
              mediaKey: mediaMacKey,
              channelBinding: channelBinding,
              sessionId: claim.sessionId,
              peerId: claim.peerId,
              onData: (bytes) {
                final RemoteInputPacketFrame packet;
                try {
                  packet = framed(bytes);
                } on FormatException {
                  return;
                }
                merger.accept(packet, viaLane: true);
                // A failure is the WebSocket's to report, at its next
                // message; it must not go unhandled meanwhile.
                unawaited(tail.catchError((Object _) {}));
              },
            ),
          )
        : null;
    if (lane != null) _answerLanes[claim.sessionId] = lane;
    void cleanUp() {
      report.close();
      if (identical(_injected[claim.sessionId], injected)) {
        _injected.remove(claim.sessionId);
      }
      _forgetLane(claim.sessionId, lane);
    }

    try {
      final attached = _channels.attach(
        channel,
        claim: claim,
        onPacket: (payload) {
          merger.accept(framed(payload));
          return tail;
        },
        onClosing: () {
          if (_sessions[claim.sessionId]?.state ==
              RemoteInputSessionState.connected) {
            stopSession(claim.sessionId);
            onSessionClosed?.call(claim.sessionId);
          }
        },
        onClosed: (_) {
          logReceiverLane(merger, withLane: lane != null);
          cleanUp();
        },
      );
      if (!attached) cleanUp();
      return attached;
    } catch (_) {
      cleanUp();
      rethrow;
    }
  }

  Future<void> closeChannels() => _channels.closeAll();
}
