/// What a controller workspace is made of and what it reports: target
/// requests, snapshots and the edge-overlap check. The coordinator that moves
/// them is in remote_input_workspace_coordinator.dart, which exports this.
import 'package:whisper/remote_input/remote_input_protocol.dart';

typedef RemoteInputPeerControlSender =
    void Function(String peerId, RemoteInputControlMessage control);
typedef RemoteInputWorkspaceSessionIdFactory = String Function();

enum RemoteInputWorkspaceRole { idle, controller, controlled }

enum RemoteInputWorkspaceStatus { idle, offering, armed, active, failed }

enum RemoteInputWorkspaceTargetStatus { offering, connected, failed, stopped }

enum RemoteInputWorkspaceDiagnosticKind {
  transportConnectFailed,
  transportClosed,
  platformDiagnostic,
  platformError,
}

class RemoteInputWorkspaceTargetRequest {
  const RemoteInputWorkspaceTargetRequest({
    required this.peerId,
    required this.peerName,
    required this.host,
    required this.port,
    required this.layoutEdge,
    required this.releaseHotkey,
    required this.isMutuallyTrusted,
    required this.remoteCanInject,
    this.path = '/input',
    this.sourceDisplayId = '',
    this.sourceEdge,
    this.sourceSegmentStart = 0,
    this.sourceSegmentEnd = 0,
    this.sinkDisplayId = '',
    this.sinkEdge,
    this.sinkSegmentStart = 0,
    this.sinkSegmentEnd = 0,
    this.edgeMappings = const <RemoteInputEdgeMapping>[],
    this.injectionMappings = const <RemoteInputEdgeMapping>[],
  });

  final String peerId;
  final String peerName;
  final String host;
  final int port;
  final RemoteInputEdge layoutEdge;
  final String releaseHotkey;
  final bool isMutuallyTrusted;
  final bool remoteCanInject;
  final String path;
  final String sourceDisplayId;
  final RemoteInputEdge? sourceEdge;
  final int sourceSegmentStart;
  final int sourceSegmentEnd;
  final String sinkDisplayId;
  final RemoteInputEdge? sinkEdge;
  final int sinkSegmentStart;
  final int sinkSegmentEnd;
  final List<RemoteInputEdgeMapping> edgeMappings;
  final List<RemoteInputEdgeMapping> injectionMappings;

  RemoteInputWorkspaceTargetRequest copyWith({
    String? peerName,
    String? host,
    int? port,
    bool? isMutuallyTrusted,
    bool? remoteCanInject,
    List<RemoteInputEdgeMapping>? edgeMappings,
    List<RemoteInputEdgeMapping>? injectionMappings,
  }) {
    return RemoteInputWorkspaceTargetRequest(
      peerId: peerId,
      peerName: peerName ?? this.peerName,
      host: host ?? this.host,
      port: port ?? this.port,
      layoutEdge: layoutEdge,
      releaseHotkey: releaseHotkey,
      isMutuallyTrusted: isMutuallyTrusted ?? this.isMutuallyTrusted,
      remoteCanInject: remoteCanInject ?? this.remoteCanInject,
      path: path,
      sourceDisplayId: sourceDisplayId,
      sourceEdge: sourceEdge,
      sourceSegmentStart: sourceSegmentStart,
      sourceSegmentEnd: sourceSegmentEnd,
      sinkDisplayId: sinkDisplayId,
      sinkEdge: sinkEdge,
      sinkSegmentStart: sinkSegmentStart,
      sinkSegmentEnd: sinkSegmentEnd,
      edgeMappings: edgeMappings ?? this.edgeMappings,
      injectionMappings: injectionMappings ?? this.injectionMappings,
    );
  }
}

class RemoteInputWorkspaceTargetSnapshot {
  const RemoteInputWorkspaceTargetSnapshot({
    required this.peerId,
    required this.peerName,
    required this.sessionId,
    required this.status,
    this.errorMessage = '',
  });

  final String peerId;
  final String peerName;
  final String sessionId;
  final RemoteInputWorkspaceTargetStatus status;
  final String errorMessage;

  bool get isLive =>
      status == RemoteInputWorkspaceTargetStatus.offering ||
      status == RemoteInputWorkspaceTargetStatus.connected;

  bool get isConnected => status == RemoteInputWorkspaceTargetStatus.connected;

  RemoteInputWorkspaceTargetSnapshot copyWith({
    String? sessionId,
    RemoteInputWorkspaceTargetStatus? status,
    String? errorMessage,
  }) {
    return RemoteInputWorkspaceTargetSnapshot(
      peerId: peerId,
      peerName: peerName,
      sessionId: sessionId ?? this.sessionId,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

class RemoteInputWorkspaceSnapshot {
  const RemoteInputWorkspaceSnapshot({
    required this.role,
    required this.status,
    this.workspaceSessionId = '',
    this.sourcePeerId = '',
    this.controllerPeerId = '',
    this.activePeerId = '',
    this.errorMessage = '',
    this.targets = const <String, RemoteInputWorkspaceTargetSnapshot>{},
    this.captureLocked = false,
  });

  const RemoteInputWorkspaceSnapshot.idle()
    : role = RemoteInputWorkspaceRole.idle,
      status = RemoteInputWorkspaceStatus.idle,
      workspaceSessionId = '',
      sourcePeerId = '',
      controllerPeerId = '',
      activePeerId = '',
      errorMessage = '',
      targets = const <String, RemoteInputWorkspaceTargetSnapshot>{},
      captureLocked = false;

  final RemoteInputWorkspaceRole role;
  final RemoteInputWorkspaceStatus status;
  final String workspaceSessionId;
  final String sourcePeerId;
  final String controllerPeerId;
  final String activePeerId;
  final String errorMessage;
  final Map<String, RemoteInputWorkspaceTargetSnapshot> targets;

  /// The pointer stays on this device: sessions and connections are kept, but
  /// nothing is captured, so no edge is crossed until it is unlocked. Lasts as
  /// long as the workspace does.
  final bool captureLocked;

  bool get isControllerLive =>
      role == RemoteInputWorkspaceRole.controller &&
      status != RemoteInputWorkspaceStatus.idle &&
      status != RemoteInputWorkspaceStatus.failed;

  bool get isControlledLive =>
      role == RemoteInputWorkspaceRole.controlled &&
      status != RemoteInputWorkspaceStatus.idle &&
      status != RemoteInputWorkspaceStatus.failed;

  Iterable<String> get connectedTargetPeerIds => targets.values
      .where((target) => target.isConnected)
      .map((target) => target.peerId);

  Iterable<String> get liveTargetPeerIds => targets.values
      .where((target) => target.isLive)
      .map((target) => target.peerId);

  RemoteInputWorkspaceSnapshot copyWith({
    RemoteInputWorkspaceRole? role,
    RemoteInputWorkspaceStatus? status,
    String? workspaceSessionId,
    String? sourcePeerId,
    String? controllerPeerId,
    String? activePeerId,
    String? errorMessage,
    Map<String, RemoteInputWorkspaceTargetSnapshot>? targets,
    bool? captureLocked,
  }) {
    return RemoteInputWorkspaceSnapshot(
      role: role ?? this.role,
      status: status ?? this.status,
      workspaceSessionId: workspaceSessionId ?? this.workspaceSessionId,
      sourcePeerId: sourcePeerId ?? this.sourcePeerId,
      controllerPeerId: controllerPeerId ?? this.controllerPeerId,
      activePeerId: activePeerId ?? this.activePeerId,
      errorMessage: errorMessage ?? this.errorMessage,
      targets: targets ?? this.targets,
      captureLocked: captureLocked ?? this.captureLocked,
    );
  }
}

class RemoteInputWorkspaceLayoutValidationResult {
  const RemoteInputWorkspaceLayoutValidationResult({
    this.conflictingPeerIds = const <String>{},
  });

  final Set<String> conflictingPeerIds;
  bool get hasConflict => conflictingPeerIds.isNotEmpty;
}

class RemoteInputWorkspaceLayoutValidator {
  const RemoteInputWorkspaceLayoutValidator._();

  static RemoteInputWorkspaceLayoutValidationResult validateTargets(
    List<RemoteInputWorkspaceTargetRequest> targets,
  ) {
    final segments = <_WorkspaceLayoutSegment>[];
    for (final target in targets) {
      for (final mapping in effectiveMappingsForTarget(target)) {
        segments.add(
          _WorkspaceLayoutSegment(
            peerId: target.peerId,
            displayId: mapping.sourceDisplayId,
            edge: mapping.sourceEdge,
            start: mapping.sourceSegmentStart,
            end: mapping.sourceSegmentEnd,
          ),
        );
      }
    }
    final conflicts = <String>{};
    final grouped = <String, List<_WorkspaceLayoutSegment>>{};
    for (final segment in segments) {
      grouped.putIfAbsent(segment.key, () => []).add(segment);
    }
    for (final group in grouped.values) {
      group.sort((left, right) => left.start.compareTo(right.start));
      for (var i = 1; i < group.length; i++) {
        final previous = group[i - 1];
        final current = group[i];
        if (current.start < previous.end) {
          conflicts
            ..add(previous.peerId)
            ..add(current.peerId);
        }
      }
    }
    return RemoteInputWorkspaceLayoutValidationResult(
      conflictingPeerIds: conflicts,
    );
  }

  static List<RemoteInputEdgeMapping> effectiveMappingsForTarget(
    RemoteInputWorkspaceTargetRequest target,
  ) {
    if (target.edgeMappings.isNotEmpty) {
      return target.edgeMappings;
    }
    if (target.sourceSegmentEnd <= target.sourceSegmentStart) {
      return const <RemoteInputEdgeMapping>[];
    }
    return [
      RemoteInputEdgeMapping(
        sourceDisplayId: target.sourceDisplayId,
        sourceEdge: target.sourceEdge ?? target.layoutEdge,
        sourceSegmentStart: target.sourceSegmentStart,
        sourceSegmentEnd: target.sourceSegmentEnd,
        sinkDisplayId: target.sinkDisplayId,
        sinkEdge: target.sinkEdge ?? _oppositeEdge(target.layoutEdge),
        sinkSegmentStart: target.sinkSegmentStart,
        sinkSegmentEnd: target.sinkSegmentEnd,
      ),
    ];
  }

  static RemoteInputEdge _oppositeEdge(RemoteInputEdge edge) {
    switch (edge) {
      case RemoteInputEdge.left:
        return RemoteInputEdge.right;
      case RemoteInputEdge.right:
        return RemoteInputEdge.left;
      case RemoteInputEdge.top:
        return RemoteInputEdge.bottom;
      case RemoteInputEdge.bottom:
        return RemoteInputEdge.top;
    }
  }
}

class RemoteInputWorkspaceException implements Exception {
  const RemoteInputWorkspaceException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _WorkspaceLayoutSegment {
  const _WorkspaceLayoutSegment({
    required this.peerId,
    required this.displayId,
    required this.edge,
    required this.start,
    required this.end,
  });

  final String peerId;
  final String displayId;
  final RemoteInputEdge edge;
  final int start;
  final int end;

  String get key => '$displayId|${edge.name}';
}
