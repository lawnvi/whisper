part of 'remote_input_realtime.dart';

// The controlled side over there: a session's merger, lane report and
// [RemoteInputSinkPipeline], injecting natively from that isolate's thread.
// The WebSocket's packets are handed across; what the pipeline asks of the
// main isolate (the pointer came or went, a paste, a failure) comes back.

// ---- Messages to the realtime isolate ----

/// Native injection, called on that isolate's thread; or, in tests,
/// [inject] in its place.
class _NativeInject {
  const _NativeInject(this.id, this.injectEvent, [this.inject]);

  final int id;
  final int injectEvent;
  final RemoteInputInject? inject;
}

class _OpenSink {
  const _OpenSink({
    required this.routing,
    required this.targetPlatform,
    required this.sourcePlatform,
    required this.keyTranslator,
    required this.scrollMultiplier,
    required this.tracePackets,
  });

  final RemoteInputControlMessage routing;
  final RemoteInputPlatformKind targetPlatform;
  final RemoteInputPlatformKind sourcePlatform;
  final RemoteInputKeyTranslator? keyTranslator;
  final double scrollMultiplier;
  final bool tracePackets;
}

class _SinkPacket {
  const _SinkPacket(this.sessionId, this.packet);

  final String sessionId;
  final RemoteInputPacketFrame packet;
}

class _SinkRouting {
  const _SinkRouting(this.routing);

  final RemoteInputControlMessage routing;
}

class _SinkScroll {
  const _SinkScroll(this.sessionId, this.multiplier);

  final String sessionId;
  final double multiplier;
}

class _SinkClose {
  const _SinkClose(this.sessionId);

  final String sessionId;
}

class _SinkView {
  const _SinkView(this.id, this.sessionId, this.release, this.activation);

  final int id;
  final String sessionId;
  final int release;
  final int activation;
}

class _PasteAnswer {
  const _PasteAnswer(
    this.sessionId,
    this.id, {
    required this.through,
    required this.replay,
  });

  final String sessionId;
  final int id;
  final bool through;
  final bool replay;
}

class _PasteReplay {
  const _PasteReplay(this.sessionId, this.id, this.again);

  final String sessionId;
  final int id;
  final bool again;
}

// ---- Messages to the main isolate ----

class _SinkActivity {
  const _SinkActivity(this.sessionId, this.active);

  final String sessionId;
  final bool active;
}

class _PasteAsk {
  const _PasteAsk(this.sessionId, this.id);

  final String sessionId;
  final int id;
}

class _SinkTextResult {
  const _SinkTextResult(this.sessionId, this.sequence, this.succeeded);

  final String sessionId;
  final int sequence;
  final bool succeeded;
}

class _SinkFailed {
  const _SinkFailed(this.sessionId, this.reason);

  final String sessionId;
  final RemoteInputFailureReason reason;
}

class _SinkTraced {
  const _SinkTraced(this.sessionId, this.count);

  final String sessionId;
  final int count;
}

// ---- The main isolate ----

/// A controlled session's pipeline in the realtime isolate, as the
/// coordinator holds it; [host] is the coordinator's side of it.
class _RemoteSink implements RemoteInputSink {
  _RemoteSink(this._owner, this._sessionId, this.host);

  final RemoteInputRealtime _owner;
  final String _sessionId;
  final RemoteInputSinkHost host;

  /// A packet that came by the WebSocket, for the merger over there.
  @override
  FutureOr<void> accept(RemoteInputPacketFrame packet) {
    _owner._send(_SinkPacket(_sessionId, packet));
  }

  @override
  Future<RemoteInputSinkView> view({
    int releaseSequence = 0,
    int activationSequence = 0,
  }) async {
    final (bool, int, int, RemoteInputEdgeMapping?) reply = await _owner._ask(
      (id) => _SinkView(id, _sessionId, releaseSequence, activationSequence),
    );
    return (
      early: reply.$1,
      latestPacketSequence: reply.$2,
      latestActivationSequence: reply.$3,
      activeEdgeMapping: reply.$4,
    );
  }

  @override
  set routing(RemoteInputControlMessage message) =>
      _owner._send(_SinkRouting(message));

  @override
  set scrollMultiplier(double value) =>
      _owner._send(_SinkScroll(_sessionId, value));

  @override
  void close() {
    if (identical(_owner._sinks[_sessionId], this)) {
      _owner._sinks.remove(_sessionId);
    }
    _owner._send(_SinkClose(_sessionId));
  }

  Future<void> _pasteAsked(int id) async {
    final decision = await host.preparePaste();
    final replay = decision.replay;
    _owner._send(
      _PasteAnswer(
        _sessionId,
        id,
        through: decision.through,
        replay: replay != null,
      ),
    );
    if (replay == null) return;
    final again = await replay.catchError((Object _) => false);
    _owner._send(_PasteReplay(_sessionId, id, again));
  }

  /// One of this session's messages from over there.
  void take(Object message) {
    switch (message) {
      case _SinkActivity(:final active):
        host.activity(active: active);
      case _PasteAsk(:final id):
        unawaited(_pasteAsked(id));
      case _SinkTextResult(:final sequence, :final succeeded):
        host.textResult(sequence, succeeded: succeeded);
      case _SinkFailed(:final reason):
        host.failed(reason, null);
      case _SinkTraced(:final count):
        host.traced(count);
    }
  }
}

// ---- The realtime isolate ----

typedef _InjectC =
    Int32 Function(Pointer<Uint8> buffer, Int32, Int32, Int32, Int64);
typedef _InjectDart =
    int Function(Pointer<Uint8> buffer, int, int, int, int micros);

/// Native injection (`RemoteInputFfi.injectEvent`), on this isolate's
/// thread. Not a leaf call: a garbage collection need not wait for it.
class _NativeInjector {
  _NativeInjector(int address)
    : _inject = Pointer<NativeFunction<_InjectC>>.fromAddress(
        address,
      ).asFunction<_InjectDart>();

  final _InjectDart _inject;
  Pointer<Uint8> _buffer = nullptr;
  int _capacity = 0;

  bool inject(RemoteInputPacketFrame frame) {
    final session = utf8.encode(frame.sessionId);
    final type = utf8.encode(frame.eventType.name);
    final payload = frame.payload;
    final total = session.length + type.length + payload.length;
    if (_capacity < total) {
      if (_buffer != nullptr) malloc.free(_buffer);
      _capacity = total < 256 ? 256 : total;
      _buffer = malloc<Uint8>(_capacity);
    }
    _buffer.asTypedList(_capacity)
      ..setRange(0, session.length, session)
      ..setRange(session.length, session.length + type.length, type)
      ..setRange(session.length + type.length, total, payload);
    return _inject(
          _buffer,
          session.length,
          type.length,
          payload.length,
          frame.timestampMicros,
        ) ==
        0;
  }
}

/// One controlled session over there.
class _SinkSession implements RemoteInputSinkHost {
  _SinkSession(this._module, _OpenSink open)
    : sessionId = open.routing.sessionId {
    pipeline = RemoteInputSinkPipeline(
      routing: open.routing,
      manual: false,
      targetPlatform: open.targetPlatform,
      sourcePlatform: open.sourcePlatform,
      keyTranslator: open.keyTranslator,
      scrollMultiplier: open.scrollMultiplier,
      host: this,
      // Native injection here returns before the call does.
      injectionTimeout: const Duration(seconds: 5),
      tracePackets: open.tracePackets,
    );
    // Packets from both ways go through one merger and then one at a time
    // into the pipeline, as on the main isolate.
    merger = RemoteInputLaneMerger(
      (packet) => _tail = _tail.then((_) => pipeline.accept(packet)),
    );
    _report = RemoteInputLaneReport(RemoteInputLaneSide.receiver, () {
      final window = merger.takeWindow();
      final injection = _injected.take();
      return window == null ? null : {...window, ...?injection};
    });
  }

  final _Module _module;
  final String sessionId;
  late final RemoteInputSinkPipeline pipeline;
  late final RemoteInputLaneMerger merger;
  late final RemoteInputLaneReport _report;
  final InjectedMoves _injected = InjectedMoves();
  Future<void> _tail = Future<void>.value();

  /// Whether the session had a lane, for its summary.
  bool hadLane = false;
  final Map<int, (Completer<RemoteInputPasteDecision>, Completer<bool>)>
  _pastes = {};
  int _nextPaste = 0;

  /// [packet] came by [viaLane] or the WebSocket; it goes in once.
  void take(RemoteInputPacketFrame packet, {bool viaLane = false}) {
    if (packet.sessionId != sessionId) return;
    // Text and heartbeats belong to a phone's session, never injected here.
    if (packet.eventType == RemoteInputEventType.heartbeat ||
        packet.eventType == RemoteInputEventType.textCommit) {
      pipeline.close();
      failed(RemoteInputFailureReason.protocol, null);
      return;
    }
    merger.accept(packet, viaLane: viaLane);
    // A failure is the pipeline's to report; it must not go unhandled.
    unawaited(_tail.catchError((Object _) {}));
  }

  void close() {
    pipeline.close();
    _report.close();
    logReceiverLane(merger, withLane: hadLane);
    for (final (decision, replay) in _pastes.values) {
      if (!decision.isCompleted) {
        decision.complete((through: false, replay: null));
      }
      if (!replay.isCompleted) replay.complete(false);
    }
    _pastes.clear();
  }

  void answerPaste(_PasteAnswer answer) {
    final paste = _pastes[answer.id];
    if (paste == null) return;
    final (decision, replay) = paste;
    if (!answer.replay) _pastes.remove(answer.id);
    decision.complete((
      through: answer.through,
      replay: answer.replay ? replay.future : null,
    ));
  }

  void replayPaste(_PasteReplay message) {
    _pastes.remove(message.id)?.$2.complete(message.again);
  }

  @override
  Future<void> inject(RemoteInputPacketFrame frame) {
    final inject = _module._inject;
    if (inject == null || !inject(frame)) {
      return Future<void>.error(StateError('native injection failed'));
    }
    return Future<void>.value();
  }

  @override
  void injected(int stampMicros) => _injected.add(stampMicros);

  @override
  void activity({required bool active}) =>
      _module._main.send(_SinkActivity(sessionId, active));

  @override
  Future<RemoteInputPasteDecision> preparePaste() {
    final id = ++_nextPaste;
    final decision = Completer<RemoteInputPasteDecision>();
    _pastes[id] = (decision, Completer<bool>());
    _module._main.send(_PasteAsk(sessionId, id));
    return decision.future;
  }

  @override
  void textResult(int sequence, {required bool succeeded}) =>
      _module._main.send(_SinkTextResult(sessionId, sequence, succeeded));

  bool _failed = false;

  @override
  void failed(RemoteInputFailureReason reason, Object? error) {
    if (_failed) return;
    _failed = true;
    _module._main.send(_SinkFailed(sessionId, reason));
  }

  @override
  void traced(int count) => _module._main.send(_SinkTraced(sessionId, count));
}
