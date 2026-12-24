import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/socket/svrmanager.dart';
import 'package:whisper/state/connection_attempt.dart';
import 'package:whisper/state/connection_coordinator.dart';
import 'package:whisper/state/peer_endpoint.dart';

/// How a connection the user asked for ended.
sealed class PeerConnectOutcome {
  const PeerConnectOutcome();
}

final class PeerConnected extends PeerConnectOutcome {
  const PeerConnected(this.device);

  /// As stored once it authenticated.
  final DeviceData device;
}

/// Another attempt for the same device is still running, and goes on.
final class PeerConnectBusy extends PeerConnectOutcome {
  const PeerConnectBusy();
}

final class PeerConnectFailed extends PeerConnectOutcome {
  const PeerConnectFailed(this.reason);

  final ConnectionAttemptReason reason;
}

/// Given up on purpose: nothing to tell the user.
final class PeerConnectCancelled extends PeerConnectOutcome {
  const PeerConnectCancelled();
}

/// Connecting to a device because the user asked to, from whichever page.
/// Knows every address the device was seen at and keeps [ConnectionCoordinator]
/// up to date, also when the page that asked is gone by the time it ends.
/// Reconnecting without being asked is `PeerReconnectController`'s.
class PeerConnectFlow {
  PeerConnectFlow({
    required Future<ConnectionAttemptResult> Function(
      ConnectionAttemptRequest request,
    )
    dial,
    required bool Function(String peerId) isConnectedTo,
    required Future<DeviceData?> Function(String peerId) fetchDevice,
  }) : _dial = dial,
       _isConnectedTo = isConnectedTo,
       _fetchDevice = fetchDevice;

  static final PeerConnectFlow shared = PeerConnectFlow(
    dial: (request) => WsSvrManager().connectToServer(request),
    isConnectedTo: (peerId) => WsSvrManager().isConnectedTo(peerId),
    fetchDevice: (peerId) => LocalDatabase().fetchDevice(peerId),
  );

  final Future<ConnectionAttemptResult> Function(ConnectionAttemptRequest)
  _dial;
  final bool Function(String peerId) _isConnectedTo;
  final Future<DeviceData?> Function(String peerId) _fetchDevice;
  final ConnectionAttemptTracker _attempts = ConnectionAttemptTracker();

  ConnectionCoordinator get _coordinator => ConnectionCoordinator();

  /// [peerId] is empty when only an address is known. [chosen] is false for
  /// getting back a connection that dropped, which says nothing about which
  /// device the user prefers.
  Future<PeerConnectOutcome> connect({
    required String host,
    required int port,
    String peerId = '',
    String publicKeyHash = '',
    bool chosen = true,
  }) async {
    final target = peerId.isEmpty
        ? 'endpoint:${host.trim()}:$port'
        : _peerTarget(peerId);
    if (_attempts.isRunning(target)) return const PeerConnectBusy();
    final generation = _attempts.begin(target);
    try {
      if (peerId.isNotEmpty) {
        if (chosen) await _coordinator.markManualSelection(peerId);
        _coordinator.markConnecting(peerId);
      }
      final result = await _attempt(
        requestId: '$target:$generation',
        host: host,
        port: port,
        peerId: peerId,
        publicKeyHash: publicKeyHash,
      );
      if (!_attempts.isCurrent(target, generation)) {
        return const PeerConnectCancelled();
      }
      if (result.isAuthenticated) {
        final device = await _fetchDevice(result.peerId);
        if (!_attempts.isCurrent(target, generation)) {
          return const PeerConnectCancelled();
        }
        if (device != null && _isConnectedTo(result.peerId)) {
          _rememberAddress(device);
          _coordinator.markConnected(device);
          return PeerConnected(device);
        }
        return _failed(peerId, ConnectionAttemptReason.transportClosed);
      }
      if (result.reason == ConnectionAttemptReason.duplicateRequest) {
        // The one in the way may end without anything clearing the row's
        // 正在连接, so it is cleared here; connecting marks it again.
        if (peerId.isNotEmpty) _coordinator.markDisconnected(peerId: peerId);
        return const PeerConnectBusy();
      }
      final failed = _failed(peerId, result.reason);
      return result.status == ConnectionAttemptStatus.cancelled
          ? const PeerConnectCancelled()
          : failed;
    } finally {
      _attempts.complete(target, generation);
    }
  }

  /// What an attempt for [peerId] finds from now on is not acted on.
  void cancel(String peerId) => _attempts.cancel(_peerTarget(peerId));

  void cancelAll() => _attempts.cancelAll();

  static String _peerTarget(String peerId) => 'peer:$peerId';

  Future<ConnectionAttemptResult> _attempt({
    required String requestId,
    required String host,
    required int port,
    required String peerId,
    required String publicKeyHash,
  }) async {
    try {
      final endpoint = PeerEndpoint(host: host, port: port);
      return await _dial(
        ConnectionAttemptRequest(
          requestId: requestId,
          endpoint: endpoint,
          fallbackEndpoints: peerId.isEmpty
              ? const <PeerEndpoint>[]
              : _coordinator
                    .candidateEndpointsFor(peerId, primary: endpoint)
                    .skip(1)
                    .toList(growable: false),
          expectedPeerId: peerId,
          expectedPublicKeyHash: publicKeyHash,
          mode: ConnectionAttemptMode.interactive,
        ),
      );
    } on ArgumentError {
      return ConnectionAttemptResult.networkFailure(
        requestId: requestId,
        reason: ConnectionAttemptReason.invalidEndpoint,
      );
    }
  }

  PeerConnectFailed _failed(String peerId, ConnectionAttemptReason reason) {
    // Without a device there is nothing to mark: a null peer id would mark
    // every connected one.
    if (peerId.isNotEmpty) {
      _coordinator.markDisconnected(peerId: peerId, error: reason.name);
    }
    return PeerConnectFailed(reason);
  }

  void _rememberAddress(DeviceData device) {
    try {
      _coordinator.rememberWorkingEndpoint(
        device.uid,
        PeerEndpoint(host: device.host, port: device.port),
      );
    } on ArgumentError {
      // A stored address that cannot be dialed is not worth remembering.
    }
  }
}
