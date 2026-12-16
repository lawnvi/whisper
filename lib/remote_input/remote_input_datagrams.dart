import 'package:flutter/foundation.dart';
import 'package:whisper/remote_input/realtime/remote_input_realtime.dart';
import 'package:whisper/remote_input/remote_input_protocol.dart';
import 'package:whisper/socket/datagram_endpoint.dart';
import 'package:whisper/socket/link_delay.dart';
import 'package:whisper/socket/media_channel_dial.dart';
import 'package:whisper/socket/media_datagrams.dart';
import 'package:whisper/socket/whisper_ports.dart';

/// The UDP side of keyboard and mouse sharing (`remote_input_lane.dart`):
/// one socket for the whole app, opened when sharing can start, and the
/// lane of each session on it. On the desktop the socket is in the realtime
/// isolate ([RemoteInputRealtime]); elsewhere here. Without the socket
/// everything goes by the WebSocket as before.
abstract final class RemoteInputDatagrams {
  static DatagramEndpoint? _endpoint;
  static Future<void>? _opening;

  /// The port of the socket in the realtime isolate; 0: none there.
  static int _realtimePort = 0;

  static DatagramEndpoint? get endpoint => _endpoint;

  /// Opens the socket once, on the number of [mainPort] when that is free
  /// (`WhisperPorts`): in the realtime isolate where it runs, here
  /// otherwise. Failing leaves the WebSocket only.
  static Future<void> open({int mainPort = 0}) => _opening ??= () async {
    final realtime = RemoteInputRealtime.shared;
    if (await realtime.start()) {
      _realtimePort = await realtime.openDatagrams(mainPort);
      return;
    }
    await bindHere(mainPort: mainPort);
  }();

  /// Opens the socket on this isolate (the realtime isolate, or the main
  /// one where that does not run).
  static Future<void> bindHere({int mainPort = 0}) async {
    if (_endpoint?.isClosed == false) return;
    try {
      _endpoint = await DatagramEndpoint.bind(
        port: WhisperPorts.inputDatagrams(mainPort),
        tries: WhisperPorts.tries,
      );
    } on Object {
      _endpoint = null;
    }
  }

  @visibleForTesting
  static Future<void> close() async {
    final endpoint = _endpoint;
    _endpoint = null;
    _opening = null;
    _realtimePort = 0;
    await endpoint?.close();
  }

  /// The socket's port, wherever it is; 0: none.
  static int get port {
    if (_realtimePort > 0) return _realtimePort;
    final endpoint = _endpoint;
    return endpoint == null || endpoint.isClosed ? 0 : endpoint.port;
  }

  /// Whether an offer may say this side can send by UDP.
  static bool get canOffer => port > 0;

  /// The port an accept of [offer] names, or 0 for the WebSocket only.
  static int portForAccept(RemoteInputControlMessage offer) {
    if (!offer.datagrams || offer.mode != RemoteInputMode.edgeTraversal) {
      return 0;
    }
    return port;
  }

  /// The dialing side's lane to what [accept] named, or null when it named
  /// nothing or the address is not one UDP can reach the same way.
  static DatagramLane? dial({
    required Uri uri,
    required Uint8List mediaKey,
    required RemoteInputControlMessage accept,
  }) => MediaDatagrams.dial(
    _endpoint,
    MediaRoute.input,
    uri: uri,
    mediaKey: mediaKey,
    sessionId: accept.sessionId,
    port: accept.datagramPort,
    delay: LinkDelay.shared,
    peerId: accept.sinkPeerId,
  );

  /// The answering side's lane for one session, once its WebSocket is
  /// authenticated and so the shared secrets are known.
  static DatagramPath? answer({
    required Uint8List mediaKey,
    required Uint8List channelBinding,
    required String sessionId,
    required String peerId,
    required void Function(Uint8List payload) onData,
  }) => _realtimePort > 0
      ? RemoteInputRealtime.shared.answer(
          mediaKey: mediaKey,
          channelBinding: channelBinding,
          sessionId: sessionId,
          peerId: peerId,
          onData: onData,
        )
      : MediaDatagrams.answer(
          _endpoint,
          MediaRoute.input,
          mediaKey: mediaKey,
          channelBinding: channelBinding,
          sessionId: sessionId,
          onData: onData,
          delay: LinkDelay.shared,
          peerId: peerId,
        );
}
