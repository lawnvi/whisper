part of 'remote_input_realtime.dart';

// ---- Messages to the realtime isolate ----

class _OpenDatagrams {
  const _OpenDatagrams(this.id, this.mainPort);

  final int id;
  final int mainPort;
}

/// A controlled device's transport: the WebSocket [id] on the main
/// isolate, and the UDP lane beside it when [lane] says so.
class _OpenTransport {
  const _OpenTransport(
    this.id, {
    required this.uri,
    required this.mediaKey,
    required this.accept,
    required this.lane,
  });

  final int id;
  final Uri? uri;
  final Uint8List? mediaKey;
  final RemoteInputControlMessage? accept;
  final bool lane;
}

class _TransportSend {
  const _TransportSend(this.id, this.packet);

  final int id;
  final RemoteInputPacketFrame packet;
}

class _TransportClose {
  const _TransportClose(this.id);

  final int id;
}

class _SocketDone {
  const _SocketDone(this.id, this.reason);

  final int id;
  final PacketTransportTerminationReason reason;
}

class _Answer {
  const _Answer({
    required this.sessionId,
    required this.peerId,
    required this.mediaKey,
    required this.channelBinding,
  });

  final String sessionId;
  final String peerId;
  final Uint8List mediaKey;
  final Uint8List channelBinding;
}

/// Native capture's callback, and how to free what it hands over.
class _NativeCapture {
  const _NativeCapture(this.id, this.setCallback, this.freeBuffer);

  final int id;
  final int setCallback;
  final int freeBuffer;
}

class _ForgetAnswer {
  const _ForgetAnswer(this.sessionId);

  final String sessionId;
}

/// A command to the router; [transportIds] stand for transports.
class _Route {
  const _Route(this.command, {this.id = 0});

  final int id;
  final _RouterCommand command;
}

sealed class _RouterCommand {
  const _RouterCommand();
}

class _Reset extends _RouterCommand {
  const _Reset(this.sessionId);

  final String sessionId;
}

class _Locked extends _RouterCommand {
  const _Locked(this.locked);

  final bool locked;
}

class _SetTarget extends _RouterCommand {
  const _SetTarget(this.peerId, this.sessionId, this.routeIds, this.transport);

  final String peerId;
  final String sessionId;
  final Set<String> routeIds;

  /// 0: not connected.
  final int transport;
}

class _RemoveTarget extends _RouterCommand {
  const _RemoveTarget(this.peerId);

  final String peerId;
}

class _Captured extends _RouterCommand {
  const _Captured(this.packet);

  final RemoteInputPacketFrame packet;
}

class _Release extends _RouterCommand {
  const _Release(this.peerId, this.releaseActivationSequence);

  final String peerId;
  final int releaseActivationSequence;
}

class _Deactivate extends _RouterCommand {
  const _Deactivate();
}

class _TakeBack extends _RouterCommand {
  const _TakeBack();
}

class _HandOff extends _RouterCommand {
  const _HandOff(this.peerId, this.entry);

  final String peerId;
  final Uint8List entry;
}

// ---- Messages to the main isolate ----

class _Reply {
  const _Reply(this.id, this.value);

  final int id;
  final Object? value;
}

/// Send [packet] on the WebSocket [id].
class _SocketSend {
  const _SocketSend(this.id, this.packet);

  final int id;
  final RemoteInputPacketFrame packet;
}

class _LaneData {
  const _LaneData(this.sessionId, this.bytes);

  final String sessionId;
  final Uint8List bytes;
}

class _LaneHealth {
  const _LaneHealth(this.sessionId, this.healthy);

  final String sessionId;
  final bool healthy;
}

class _Activated {
  const _Activated(this.peerId);

  final String peerId;
}

/// A captured event of a session not routed over there.
class _CapturedElsewhere {
  const _CapturedElsewhere(this.packet);

  final RemoteInputPacketFrame packet;
}

/// Keyboard or mouse went or came within the last [_Module.relayEvery].
class _Active {
  const _Active();
}

// ---- The realtime isolate ----

RealtimeModule _inputModule(SendPort main) => _Module(main);

class _Module implements RealtimeModule {
  _Module(this._main);

  static const relayEvery = Duration(milliseconds: 250);

  final SendPort _main;
  final Map<int, RemoteInputPacketTransport> _transports = {};
  final Map<int, _ForwardedSocket> _sockets = {};
  final Map<String, DatagramPath> _answers = {};
  final Map<String, bool> _told = {};
  Timer? _relay;
  _CaptureFeed? _feed;
  RemoteInputInject? _inject;
  final Map<String, _SinkSession> _sinks = {};
  late final RemoteInputSourceRouter _router = RemoteInputSourceRouter(
    sourcePlatform: () => Platform.isMacOS
        ? RemoteInputPlatformKind.macos
        : Platform.isWindows
        ? RemoteInputPlatformKind.windows
        : Platform.isLinux
        ? RemoteInputPlatformKind.linux
        : RemoteInputPlatformKind.unknown,
    onActivated: (peerId) => _main.send(_Activated(peerId)),
  );

  @override
  bool handle(Object? message) {
    switch (message) {
      case _OpenDatagrams(:final id, :final mainPort):
        unawaited(
          RemoteInputDatagrams.bindHere(mainPort: mainPort).then((_) {
            final endpoint = RemoteInputDatagrams.endpoint;
            final port = endpoint == null || endpoint.isClosed
                ? 0
                : endpoint.port;
            _main.send(_Reply(id, port));
          }),
        );
      case _OpenTransport():
        _openTransport(message);
      case _TransportSend(:final id, :final packet):
        _transports[id]?.send(packet);
      case _TransportClose(:final id):
        _sockets.remove(id)?.end(PacketTransportTerminationReason.localClosed);
        unawaited(_transports.remove(id)?.close());
        _watch();
      case _SocketDone(:final id, :final reason):
        _sockets[id]?.end(reason);
      case _Answer():
        _answer(message);
      case _ForgetAnswer(:final sessionId):
        _answers.remove(sessionId)?.close();
        _told.remove(sessionId);
        _watch();
      case _Route(:final id, :final command):
        _routeCommand(id, command);
      case _NativeCapture():
        _feed ??= _CaptureFeed(message, _captured);
        _main.send(_Reply(message.id, null));
      case _NativeInject(:final id, :final injectEvent, :final inject):
        _inject = inject ?? _inject ?? _NativeInjector(injectEvent).inject;
        _main.send(_Reply(id, null));
      case _OpenSink():
        final sessionId = message.routing.sessionId;
        _sinks.remove(sessionId)?.close();
        _sinks[sessionId] = _SinkSession(this, message);
        _watch();
      case _SinkPacket(:final sessionId, :final packet):
        _sinks[sessionId]?.take(packet);
      case _SinkRouting(:final routing):
        _sinks[routing.sessionId]?.pipeline.routing = routing;
      case _SinkScroll(:final sessionId, :final multiplier):
        _sinks[sessionId]?.pipeline.scrollMultiplier = multiplier;
      case _SinkClose(:final sessionId):
        _sinks.remove(sessionId)?.close();
        _watch();
      case _SinkView(:final id, :final sessionId):
        final pipeline = _sinks[sessionId]?.pipeline;
        _main.send(
          _Reply(id, (
            pipeline?.isEarlyEdgeRelease(
                  releaseSequence: message.release,
                  activationSequence: message.activation,
                ) ??
                false,
            pipeline?.latestPacketSequence ?? 0,
            pipeline?.latestActivationSequence ?? 0,
            pipeline?.activeEdgeMapping,
          )),
        );
      case _PasteAnswer(:final sessionId):
        _sinks[sessionId]?.answerPaste(message);
      case _PasteReplay(:final sessionId):
        _sinks[sessionId]?.replayPaste(message);
      default:
        return false;
    }
    return true;
  }

  /// An event from native capture: routed here when it is the routed
  /// session's, to the main isolate otherwise.
  void _captured(RemoteInputPacketFrame packet) {
    final sessionId = _router.sessionId;
    if (sessionId.isNotEmpty && packet.sessionId == sessionId) {
      _router.route(packet);
    } else {
      _main.send(_CapturedElsewhere(packet));
    }
  }

  void _openTransport(_OpenTransport open) {
    final socket = _sockets[open.id] = _ForwardedSocket(open.id, _main);
    final uri = open.uri, key = open.mediaKey, accept = open.accept;
    final lane = open.lane && uri != null && key != null && accept != null
        ? RemoteInputDatagrams.dial(uri: uri, mediaKey: key, accept: accept)
        : null;
    _transports[open.id] = lane == null
        ? socket
        : RemoteInputLaneTransport(socket, lane, report: true);
    _watch();
  }

  void _answer(_Answer answer) {
    final sessionId = answer.sessionId;
    final lane = RemoteInputDatagrams.answer(
      mediaKey: answer.mediaKey,
      channelBinding: answer.channelBinding,
      sessionId: sessionId,
      peerId: answer.peerId,
      onData: (bytes) {
        // Into the pipeline here when the session has one; else to the
        // main isolate's.
        final sink = _sinks[sessionId];
        if (sink == null) {
          _main.send(_LaneData(sessionId, bytes));
          return;
        }
        final RemoteInputPacketFrame packet;
        try {
          packet = RemoteInputPacketFrame.decode(bytes);
        } on FormatException {
          return;
        }
        sink.take(packet, viaLane: true);
      },
    );
    if (lane == null) return;
    _answers.remove(sessionId)?.close();
    _answers[sessionId] = lane;
    _sinks[sessionId]?.hadLane = true;
    _watch();
  }

  void _routeCommand(int id, _RouterCommand command) {
    final router = _router;
    switch (command) {
      case _Reset(:final sessionId):
        router.reset(sessionId: sessionId);
      case _Locked(:final locked):
        router.locked = locked;
      case _SetTarget():
        router.setTarget(
          command.peerId,
          sessionId: command.sessionId,
          routeIds: command.routeIds,
          transport: _transports[command.transport],
        );
      case _RemoveTarget(:final peerId):
        router.removeTarget(peerId);
      case _Captured(:final packet):
        router.route(packet);
      case _Release(:final peerId, :final releaseActivationSequence):
        final release = router.releaseNow(
          peerId,
          releaseActivationSequence: releaseActivationSequence,
        );
        _main.send(
          _Reply(id, (
            release.accepted,
            release.latestSourceSequence,
            release.sourceActivationSequence,
          )),
        );
      case _Deactivate():
        router.deactivate();
      case _TakeBack():
        router.takePointerBack();
      case _HandOff(:final peerId, :final entry):
        router.handOff(peerId, entry: entry);
    }
  }

  /// While anything goes or comes, tells the main isolate that it does
  /// (a transfer holds back for it) and how the answering lanes are.
  void _watch() {
    final busy =
        _transports.isNotEmpty || _answers.isNotEmpty || _sinks.isNotEmpty;
    if (!busy) {
      _relay?.cancel();
      _relay = null;
      return;
    }
    _relay ??= Timer.periodic(relayEvery, (_) {
      if (RemoteInputActivity.within(relayEvery)) _main.send(const _Active());
      for (final MapEntry(key: sessionId, value: lane) in _answers.entries) {
        final healthy = lane.healthy;
        if (_told[sessionId] != healthy) {
          _told[sessionId] = healthy;
          _main.send(_LaneHealth(sessionId, healthy));
        }
      }
    });
  }
}

/// In the realtime isolate: a WebSocket that is on the main isolate.
class _ForwardedSocket implements RemoteInputObservablePacketTransport {
  _ForwardedSocket(this._id, this._main);

  final int _id;
  final SendPort _main;
  final Completer<PacketTransportTermination> _done = Completer();

  @override
  Future<PacketTransportTermination> get done => _done.future;

  void end(PacketTransportTerminationReason reason) {
    if (!_done.isCompleted) {
      _done.complete(PacketTransportTermination(reason));
    }
  }

  @override
  void send(RemoteInputPacketFrame packet) {
    if (_done.isCompleted) return;
    RemoteInputActivity.note();
    _main.send(_SocketSend(_id, packet));
  }

  /// The main isolate closes the WebSocket itself.
  @override
  Future<void> close() async {}
}

typedef _CaptureNative =
    Void Function(Int64, Int64, Pointer<Uint8>, Int32, Int32, Int32);
typedef _SetCallbackC =
    Void Function(Pointer<NativeFunction<_CaptureNative>> callback);
typedef _SetCallbackDart =
    void Function(Pointer<NativeFunction<_CaptureNative>> callback);
typedef _FreeC = Void Function(Pointer<Void> buffer);
typedef _FreeDart = void Function(Pointer<Void> buffer);

/// Native capture's events, called from its own thread
/// (`RemoteInputCaptureThread.swift`) and taken here.
class _CaptureFeed {
  _CaptureFeed(_NativeCapture entry, this._onEvent)
    : _free = Pointer<NativeFunction<_FreeC>>.fromAddress(
        entry.freeBuffer,
      ).asFunction<_FreeDart>() {
    _callable = NativeCallable<_CaptureNative>.listener(_take);
    Pointer<NativeFunction<_SetCallbackC>>.fromAddress(
      entry.setCallback,
    ).asFunction<_SetCallbackDart>()(_callable.nativeFunction);
  }

  final _FreeDart _free;
  final void Function(RemoteInputPacketFrame packet) _onEvent;
  late final NativeCallable<_CaptureNative> _callable;

  static final Map<String, RemoteInputEventType> _types = RemoteInputEventType
      .values
      .asNameMap();

  void _take(
    int sequence,
    int timestampMicros,
    Pointer<Uint8> buffer,
    int sessionLength,
    int typeLength,
    int payloadLength,
  ) {
    if (buffer == nullptr) return;
    final bytes = buffer.asTypedList(
      sessionLength + typeLength + payloadLength,
    );
    final typeEnd = sessionLength + typeLength;
    final sessionId = utf8.decode(bytes.sublist(0, sessionLength));
    final type = utf8.decode(bytes.sublist(sessionLength, typeEnd));
    final payload = bytes.sublist(typeEnd);
    _free(buffer.cast());
    _onEvent(
      RemoteInputPacketFrame(
        sessionId: sessionId,
        sequence: sequence,
        timestampMicros: timestampMicros,
        eventType: _types[type] ?? RemoteInputEventType.release,
        payload: payload,
      ),
    );
  }
}
