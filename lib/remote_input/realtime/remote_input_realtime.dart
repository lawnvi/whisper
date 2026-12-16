import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:whisper/realtime/realtime_isolate.dart';
import 'package:whisper/remote_input/remote_input_activity.dart';
import 'package:whisper/remote_input/remote_input_datagrams.dart';
import 'package:whisper/remote_input/remote_input_failure_reason.dart';
import 'package:whisper/remote_input/remote_input_key_translation.dart';
import 'package:whisper/remote_input/remote_input_lane.dart';
import 'package:whisper/remote_input/remote_input_lane_report.dart';
import 'package:whisper/remote_input/remote_input_packet_transport.dart';
import 'package:whisper/remote_input/remote_input_protocol.dart';
import 'package:whisper/remote_input/remote_input_sink_pipeline.dart';
import 'package:whisper/remote_input/remote_input_source_router.dart';
import 'package:whisper/socket/datagram_endpoint.dart';
import 'package:whisper/socket/packet_byte_transport.dart';

part 'remote_input_realtime_module.dart';
part 'remote_input_realtime_sink.dart';

/// Where a controlling workspace's events are routed: in the realtime
/// isolate where that runs, beside the transports; here otherwise.
RemoteInputRouting remoteInputRouting({
  required RemoteInputPlatformKind Function() sourcePlatform,
  required void Function(String peerId) onActivated,
}) => RemoteInputRealtime.shared.running
    ? RemoteInputRealtime.shared.routing(onActivated: onActivated)
    : RemoteInputSourceRouter(
        sourcePlatform: sourcePlatform,
        onActivated: onActivated,
      );

/// A controlled session's pipeline: a desktop's in the realtime isolate
/// where native injection can be called from there; a phone's, which is not
/// a pointer crossing, and every other, on this isolate.
Future<RemoteInputSink> openRemoteInputSink({
  required RemoteInputControlMessage routing,
  required bool manual,
  required RemoteInputPlatformKind targetPlatform,
  required RemoteInputPlatformKind sourcePlatform,
  required RemoteInputKeyTranslator? keyTranslator,
  required double scrollMultiplier,
  required RemoteInputSinkHost host,
  required Duration injectionTimeout,
  required bool tracePackets,
  required Future<Map<String, Object?>?> Function() entryPoints,
}) async {
  final realtime = RemoteInputRealtime.shared;
  if (!manual && await realtime.attachInjection(entryPoints)) {
    return realtime.sink(
      routing: routing,
      targetPlatform: targetPlatform,
      sourcePlatform: sourcePlatform,
      keyTranslator: keyTranslator,
      scrollMultiplier: scrollMultiplier,
      host: host,
      tracePackets: tracePackets,
    );
  }
  return RemoteInputSinkPipeline(
    routing: routing,
    manual: manual,
    targetPlatform: targetPlatform,
    sourcePlatform: sourcePlatform,
    keyTranslator: keyTranslator,
    scrollMultiplier: scrollMultiplier,
    host: host,
    injectionTimeout: injectionTimeout,
    tracePackets: tracePackets,
  );
}

/// Injects one event natively, there; false when it could not.
typedef RemoteInputInject = bool Function(RemoteInputPacketFrame frame);

/// Keyboard and mouse in the realtime isolate (`lib/realtime/`): the UDP
/// socket and its lanes, and where the controlling side's events go
/// ([RemoteInputSourceRouter]). WebSockets stay on this isolate, and what
/// goes by them is handed across; UDP is the way that does not wait for
/// this isolate.
///
/// Only on the desktop, and only once [start] has attached it; otherwise
/// everything stays on this isolate as before.
final class RemoteInputRealtime {
  RemoteInputRealtime._();

  static final RemoteInputRealtime shared = RemoteInputRealtime._();

  Future<SendPort?>? _starting;
  SendPort? _commands;
  int _nextId = 0;
  final Map<int, Completer<Object?>> _replies = {};
  final Map<int, RemoteInputPacketTransport> _sockets = {};
  final Map<String, _AnswerLane> _answers = {};
  _Routing? _routing;
  void Function(RemoteInputPacketFrame packet)? _deliverCaptured;
  Future<void>? _capturing;
  Future<bool>? _injecting;
  final Map<String, _RemoteSink> _sinks = {};

  bool get running => _commands != null;

  /// Attaches the module; false where it does not run.
  Future<bool> start() async {
    if (!Platform.isMacOS && !Platform.isWindows && !Platform.isLinux) {
      return false;
    }
    return await (_starting ??= _attach()) != null;
  }

  Future<SendPort?> _attach() async {
    try {
      return _commands = await RealtimeIsolate.shared.attach(
        _inputModule,
        _take,
      );
    } catch (_) {
      return null;
    }
  }

  Future<T> _ask<T>(Object Function(int id) command) {
    final id = ++_nextId;
    final reply = _replies[id] = Completer<Object?>();
    _commands!.send(command(id));
    return reply.future.then((value) => value as T);
  }

  void _send(Object message) => _commands?.send(message);

  /// Opens the UDP socket there; its port, or 0 when it could not.
  Future<int> openDatagrams(int mainPort) =>
      _ask<int>((id) => _OpenDatagrams(id, mainPort));

  /// The transport to a controlled device: [socket] here, and over there
  /// the UDP lane that [accept] names when [lane].
  RemoteInputObservablePacketTransport transport(
    RemoteInputObservablePacketTransport socket, {
    Uri? uri,
    Uint8List? mediaKey,
    RemoteInputControlMessage? accept,
    bool lane = false,
  }) => _transport(
    socket,
    uri: uri,
    mediaKey: mediaKey,
    accept: accept,
    lane: lane,
  );

  _Transport _transport(
    RemoteInputObservablePacketTransport socket, {
    Uri? uri,
    Uint8List? mediaKey,
    RemoteInputControlMessage? accept,
    bool lane = false,
  }) {
    final id = ++_nextId;
    _sockets[id] = socket;
    _send(
      _OpenTransport(
        id,
        uri: uri,
        mediaKey: mediaKey,
        accept: accept,
        lane: lane,
      ),
    );
    unawaited(
      socket.done.then((termination) {
        _send(_SocketDone(id, termination.reason));
      }),
    );
    return _Transport(this, id, socket);
  }

  /// The answering end of a controlling device's lane; [onData] gets what
  /// comes on it.
  DatagramPath answer({
    required Uint8List mediaKey,
    required Uint8List channelBinding,
    required String sessionId,
    required String peerId,
    required void Function(Uint8List payload) onData,
  }) {
    _send(
      _Answer(
        sessionId: sessionId,
        peerId: peerId,
        mediaKey: mediaKey,
        channelBinding: channelBinding,
      ),
    );
    final lane = _answers[sessionId] = _AnswerLane(this, sessionId, onData);
    return lane;
  }

  /// Has the native side hand captured events straight to the realtime
  /// isolate, by the callback [entry] (`ffiEntryPoints`) takes. Those it
  /// does not route itself (no workspace there for their session) come to
  /// [deliver], as they would have by the method channel.
  Future<void> attachCapture(
    Map<String, Object?> entry, {
    required void Function(RemoteInputPacketFrame packet) deliver,
  }) {
    final setCallback = entry['setCaptureCallback'];
    final freeBuffer = entry['freeBuffer'];
    if (!running ||
        setCallback is! int ||
        freeBuffer is! int ||
        setCallback == 0 ||
        freeBuffer == 0) {
      return Future<void>.value();
    }
    _deliverCaptured = deliver;
    return _capturing ??= _ask<void>(
      (id) => _NativeCapture(id, setCallback, freeBuffer),
    );
  }

  /// Has the realtime isolate inject natively, by the function [entries]
  /// name (`ffiEntryPoints`); false where it can not, and sessions are then
  /// injected from this isolate.
  Future<bool> attachInjection(
    Future<Map<String, Object?>?> Function() entries,
  ) {
    if (!running) return Future<bool>.value(false);
    return _injecting ??= () async {
      final address = (await entries())?['injectEvent'];
      if (address is! int || address == 0) return false;
      await _ask<void>((id) => _NativeInject(id, address));
      return true;
    }();
  }

  /// Has the realtime isolate inject with [inject] instead, which runs
  /// there; it must capture only what can be sent to another isolate.
  @visibleForTesting
  Future<void> debugInjectWith(RemoteInputInject inject) {
    _injecting = Future<bool>.value(true);
    return _ask<void>((id) => _NativeInject(id, 0, inject));
  }

  /// A controlled session's pipeline over there ([attachInjection] first).
  /// Its packets go there: the lane's directly, the WebSocket's by
  /// [sinkFor]; what it asks of this isolate goes to [host].
  RemoteInputSink sink({
    required RemoteInputControlMessage routing,
    required RemoteInputPlatformKind targetPlatform,
    required RemoteInputPlatformKind sourcePlatform,
    required RemoteInputKeyTranslator? keyTranslator,
    required double scrollMultiplier,
    required RemoteInputSinkHost host,
    required bool tracePackets,
  }) {
    final sink = _sinks[routing.sessionId] = _RemoteSink(
      this,
      routing.sessionId,
      host,
    );
    _send(
      _OpenSink(
        routing: routing,
        targetPlatform: targetPlatform,
        sourcePlatform: sourcePlatform,
        keyTranslator: keyTranslator,
        scrollMultiplier: scrollMultiplier,
        tracePackets: tracePackets,
      ),
    );
    return sink;
  }

  /// The pipeline over there of [sessionId], if it has one.
  RemoteInputSink? sinkFor(String sessionId) => _sinks[sessionId];

  /// The routing of a controlling workspace, over there.
  RemoteInputRouting routing({
    required void Function(String peerId) onActivated,
  }) => _routing = _Routing(this, onActivated);

  bool _take(Object? message) {
    switch (message) {
      case _Reply(:final id, :final value):
        _replies.remove(id)?.complete(value);
      case _SocketSend(:final id, :final packet):
        _sockets[id]?.send(packet);
      case _LaneData(:final sessionId, :final bytes):
        _answers[sessionId]?.onData(bytes);
      case _LaneHealth(:final sessionId, :final healthy):
        _answers[sessionId]?.healthy = healthy;
      case _Activated(:final peerId):
        _routing?.onActivated(peerId);
      case _Active():
        RemoteInputActivity.note();
      case _CapturedElsewhere(:final packet):
        _deliverCaptured?.call(packet);
      case _SinkActivity(:final sessionId) ||
          _PasteAsk(:final sessionId) ||
          _SinkTextResult(:final sessionId) ||
          _SinkFailed(:final sessionId) ||
          _SinkTraced(:final sessionId):
        _sinks[sessionId]?.take(message!);
      default:
        return false;
    }
    return true;
  }
}

/// A controlled device's transport, as the main isolate holds it.
class _Transport implements RemoteInputObservablePacketTransport {
  _Transport(this._owner, this.id, this._socket);

  final RemoteInputRealtime _owner;
  final int id;
  final RemoteInputObservablePacketTransport _socket;
  bool _closed = false;

  @override
  Future<PacketTransportTermination> get done => _socket.done;

  /// Goes by the lane over there, in order with the routed events.
  @override
  void send(RemoteInputPacketFrame packet) {
    if (!_closed) _owner._send(_TransportSend(id, packet));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _owner._send(_TransportClose(id));
    _owner._sockets.remove(id);
    await _socket.close();
  }
}

/// The answering end of a lane over there, as the main isolate sees it.
class _AnswerLane implements DatagramPath {
  _AnswerLane(this._owner, this._sessionId, this.onData);

  final RemoteInputRealtime _owner;
  final String _sessionId;
  final void Function(Uint8List payload) onData;

  @override
  bool healthy = false;

  @override
  bool send(Uint8List payload) => false;

  @override
  void close() {
    if (identical(_owner._answers[_sessionId], this)) {
      _owner._answers.remove(_sessionId);
      _owner._send(_ForgetAnswer(_sessionId));
    }
  }
}

class _Routing implements RemoteInputRouting {
  _Routing(this._owner, this.onActivated);

  final RemoteInputRealtime _owner;
  final void Function(String peerId) onActivated;

  void _command(_RouterCommand command) => _owner._send(_Route(command));

  @override
  void reset({String sessionId = ''}) => _command(_Reset(sessionId));

  @override
  set locked(bool value) => _command(_Locked(value));

  @override
  void setTarget(
    String peerId, {
    required String sessionId,
    required Set<String> routeIds,
    required RemoteInputPacketTransport? transport,
  }) => _command(
    _SetTarget(peerId, sessionId, routeIds, switch (transport) {
      null => 0,
      _Transport(:final id) => id,
      // Not one of ours (a test's, say): sent on from here.
      final other => _owner._transport(_Plain(other)).id,
    }),
  );

  @override
  void removeTarget(String peerId) => _command(_RemoveTarget(peerId));

  @override
  void route(RemoteInputPacketFrame captured) => _command(_Captured(captured));

  @override
  Future<RemoteInputRouterRelease> release(
    String peerId, {
    int releaseActivationSequence = 0,
  }) async {
    final (bool, int, int) reply = await _owner._ask(
      (id) => _Route(_Release(peerId, releaseActivationSequence), id: id),
    );
    return (
      accepted: reply.$1,
      latestSourceSequence: reply.$2,
      sourceActivationSequence: reply.$3,
    );
  }

  @override
  void deactivate() => _command(const _Deactivate());

  @override
  void takePointerBack() => _command(const _TakeBack());

  @override
  void handOff(String peerId, {required Uint8List entry}) =>
      _command(_HandOff(peerId, entry));
}

/// A transport without an end of its own, which never ends.
class _Plain implements RemoteInputObservablePacketTransport {
  _Plain(this._inner);

  final RemoteInputPacketTransport _inner;

  @override
  Future<PacketTransportTermination> get done => Completer<Never>().future;

  @override
  void send(RemoteInputPacketFrame packet) => _inner.send(packet);

  @override
  Future<void> close() => _inner.close();
}
