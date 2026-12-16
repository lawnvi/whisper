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
      default:
        return false;
    }
    return true;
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
      onData: (bytes) => _main.send(_LaneData(sessionId, bytes)),
    );
    if (lane == null) return;
    _answers.remove(sessionId)?.close();
    _answers[sessionId] = lane;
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
    final busy = _transports.isNotEmpty || _answers.isNotEmpty;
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
