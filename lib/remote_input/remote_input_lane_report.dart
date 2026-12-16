import 'dart:async';

import 'package:whisper/helper/loop_lag.dart';
import 'package:whisper/helper/privacy_log.dart';
import 'package:whisper/remote_input/remote_input_lane.dart';

/// Says every few seconds, while the pointer is being moved, how its moves
/// fared at this end and how late this device's own event loop ran. With
/// the pacer's lines (`transfer_pacing`) the log then tells where a pointer
/// that lagged during a transfer was held up: on the sending device, on the
/// way, or here.
final class RemoteInputLaneReport {
  RemoteInputLaneReport(
    this.side,
    this._take, {
    Duration every = const Duration(seconds: 5),
  }) {
    _timer = Timer.periodic(every, (_) {
      final window = _take();
      if (window == null) {
        // The pointer rests: nothing to watch the event loop for.
        _lag.stop();
        _watched = false;
        return;
      }
      privacyLog.event(PrivacyEvent.remoteInputLane, {
        PrivacyField.role: side,
        PrivacyField.running: true,
        // Watched only from the second stretch of moves on.
        if (_watched) PrivacyField.loopLagMs: _lag.takeWorstMs(),
        ...window,
      });
      _lag.start();
      _watched = true;
    });
  }

  final RemoteInputLaneSide side;
  final Map<PrivacyField, Object>? Function() _take;
  final LoopLag _lag = LoopLag();
  late final Timer _timer;
  bool _watched = false;

  void close() {
    _timer.cancel();
    _lag.stop();
  }
}

/// How long the moves of a few seconds waited: at the sending end from
/// the input device to being sent, at the receiving end longer on the way
/// than the quickest of the session. Fewer than [least] say nothing.
final class MoveWaits {
  MoveWaits() : _fields = _waitFields;

  /// Times until the move was injected rather than received.
  MoveWaits.injected() : _fields = _injectFields;

  static const _waitFields = [
    PrivacyField.waitP50Ms,
    PrivacyField.waitP95Ms,
    PrivacyField.waitP99Ms,
    PrivacyField.waitMaxMs,
  ];
  static const _injectFields = [
    PrivacyField.injectP50Ms,
    PrivacyField.injectP95Ms,
    PrivacyField.injectP99Ms,
    PrivacyField.injectMaxMs,
  ];

  final List<PrivacyField> _fields;
  final List<int> _ms = [];
  static const least = 20;

  void add(int ms) {
    if (_ms.length < 4096) _ms.add(ms);
  }

  /// The count and the waits of the moves since the last call, less
  /// [quickest], or null when there were too few.
  Map<PrivacyField, Object>? take({int quickest = 0}) {
    if (_ms.length < least) {
      _ms.clear();
      return null;
    }
    _ms.sort();
    int at(double fraction) =>
        _ms[((_ms.length - 1) * fraction).round()] - quickest;
    final fields = <PrivacyField, Object>{
      if (identical(_fields, _waitFields)) PrivacyField.count: _ms.length,
      _fields[0]: at(0.5),
      _fields[1]: at(0.95),
      _fields[2]: at(0.99),
      _fields[3]: at(1),
    };
    _ms.clear();
    return fields;
  }
}

/// How long each move took from its sender's clock to being injected
/// here, above the quickest of the session: what the receiving end of the
/// lane times, plus waiting for the injection itself.
final class InjectedMoves {
  final MoveWaits _waits = MoveWaits.injected();
  int? _quickestMs;

  /// [stampMicros] is the move's time on the sender's clock; 0 is unknown.
  void add(int stampMicros, {int? nowMicros}) {
    if (stampMicros == 0) return;
    final ms =
        (nowMicros ?? DateTime.now().microsecondsSinceEpoch) ~/ 1000 -
        stampMicros ~/ 1000;
    _waits.add(ms);
    final quickest = _quickestMs;
    if (quickest == null || ms < quickest) _quickestMs = ms;
  }

  Map<PrivacyField, Object>? take() => _waits.take(quickest: _quickestMs ?? 0);
}

/// What the receiving end of a session's lane saw, once, as it closes.
void logReceiverLane(RemoteInputLaneMerger merger, {required bool withLane}) {
  privacyLog.event(PrivacyEvent.remoteInputLane, {
    PrivacyField.role: RemoteInputLaneSide.receiver,
    PrivacyField.enabled: withLane,
    PrivacyField.waitP50Ms: merger.moveWaitMs(0.5),
    PrivacyField.waitP95Ms: merger.moveWaitMs(0.95),
    PrivacyField.waitP99Ms: merger.moveWaitMs(0.99),
    PrivacyField.waitMaxMs: merger.moveWaitMs(1),
    PrivacyField.viaLane: merger.viaLane,
    PrivacyField.viaSocket: merger.viaSocket,
    PrivacyField.laneFirst: merger.laneFirst,
    PrivacyField.socketFirst: merger.socketFirst,
    PrivacyField.lateP50Ms: merger.socketLateMs(0.5),
    PrivacyField.lateP95Ms: merger.socketLateMs(0.95),
    PrivacyField.lateMaxMs: merger.socketLateMs(1),
  });
}
