import 'dart:async';
import 'dart:isolate';

import 'package:sodium/sodium.dart';
import 'package:whisper/helper/app_log.dart';
import 'package:whisper/socket/aead_engine.dart';
import 'package:whisper/socket/link_delay.dart';

/// One feature's part in the realtime isolate.
abstract interface class RealtimeModule {
  /// Takes [message] if it is this module's.
  bool handle(Object? message);
}

/// Makes a module in the realtime isolate; [main] reaches the main isolate.
/// A top-level function, so that it can be sent there.
typedef RealtimeModuleFactory = RealtimeModule Function(SendPort main);

/// One isolate for the data that must not wait for the main thread, which
/// on the desktop is also the system's main thread and busy whenever the
/// window is: the sound, the microphone, keyboard and mouse. Each feature
/// is a module here, attached when first needed; sessions and control stay
/// on the main isolate.
///
/// It shares the main isolate's heap, so a garbage collection stops it too;
/// in the app those pauses are about a millisecond
/// (`docs/records/2026-12-16-gc-pauses-other-isolate.md`).
final class RealtimeIsolate {
  RealtimeIsolate._();

  static final RealtimeIsolate shared = RealtimeIsolate._();

  Future<SendPort>? _starting;
  final List<bool Function(Object? message)> _listeners = [];
  late final _ReportedLanes _lanes = _ReportedLanes(_command);
  SendPort? _commands;

  /// Starts [module] in the isolate, and the isolate first if it is not
  /// running; [listener] is offered each message from there and says
  /// whether it took it. Gives the port the module's commands go to.
  Future<SendPort> attach(
    RealtimeModuleFactory module,
    bool Function(Object? message) listener,
  ) async {
    final commands = await (_starting ??= _start());
    _listeners.add(listener);
    final attached = ReceivePort();
    commands.send(_Attach(module, attached.sendPort));
    await attached.first;
    return commands;
  }

  void _command(Object message) => _commands?.send(message);

  Future<SendPort> _start() async {
    final receive = ReceivePort('realtime');
    final ready = Completer<SendPort>();
    receive.listen((message) {
      if (message is SendPort && !ready.isCompleted) {
        ready.complete(message);
        return;
      }
      if (message is _LaneReport) {
        _lanes.update(message);
        return;
      }
      if (message is _LogLine) {
        AppLog.shared.write(message.line);
        return;
      }
      for (final listener in _listeners) {
        if (listener(message)) return;
      }
    });
    final Isolate isolate;
    try {
      isolate = await Isolate.spawn(
        _realtimeMain,
        receive.sendPort,
        debugName: 'realtime',
        errorsAreFatal: false,
      );
    } catch (_) {
      receive.close();
      _starting = null;
      rethrow;
    }
    final commands = await ready.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        isolate.kill(priority: Isolate.immediate);
        receive.close();
        _starting = null;
        throw TimeoutException('realtime isolate did not start');
      },
    );
    return _commands = commands;
  }
}

class _Attach {
  const _Attach(this.module, this.reply);

  final RealtimeModuleFactory module;
  final SendPort reply;
}

/// A line for the app's log, written by the main isolate.
class _LogLine {
  const _LogLine(this.line);

  final String line;
}

Future<void> _realtimeMain(SendPort main) async {
  AppLog.shared.forwardTo((line) => main.send(_LogLine(line)));
  try {
    // AEAD acceleration is per isolate; without it the packets go through
    // the much slower pure-Dart cipher.
    WhisperAead.installNativeAcceleration(await SodiumInit.init());
  } catch (_) {
    // Pure-Dart fallback still works.
  }
  final modules = <RealtimeModule>[];
  final lanes = _LaneReporter(main.send)..start();
  final receive = ReceivePort();
  main.send(receive.sendPort);
  receive.listen((message) {
    switch (message) {
      case _Attach(:final module, :final reply):
        modules.add(module(main));
        reply.send(null);
      case _ProbeLanes(:final on):
        lanes.probe(on);
      default:
        for (final module in modules) {
          if (module.handle(message)) return;
        }
    }
  });
}

/// What the lanes in the realtime isolate wait, by device: microseconds,
/// -1 when not known. Sent every [_LaneReporter.every] while it has lanes,
/// and once more, empty, when the last one goes.
class _LaneReport {
  const _LaneReport(this.queueMicros);

  final Map<String, int> queueMicros;
}

/// Whether the main isolate wants the lanes to ask for answers often (a
/// transfer goes by what they say).
class _ProbeLanes {
  const _ProbeLanes(this.on);

  final bool on;
}

/// In the realtime isolate: tells the main isolate what its lanes, in this
/// isolate's own [LinkDelay.shared], wait.
class _LaneReporter {
  _LaneReporter(this._send);

  static const every = Duration(milliseconds: 100);

  final void Function(Object message) _send;
  Timer? _timer;
  bool _had = false;

  void start() => _timer ??= Timer.periodic(every, (_) => _report());

  void _report() {
    final byPeer = LinkDelay.shared.queueingByPeer();
    if (byPeer.isEmpty && !_had) return;
    _had = byPeer.isNotEmpty;
    _send(
      _LaneReport({
        for (final MapEntry(key: peer, value: queue) in byPeer.entries)
          peer: queue?.inMicroseconds ?? -1,
      }),
    );
  }

  void probe(bool on) => LinkDelay.shared.want(#mainIsolate, on);
}

/// On the main isolate: stands in [LinkDelay.shared] for the lanes of the
/// realtime isolate, by what [_LaneReporter] says.
class _ReportedLanes {
  _ReportedLanes(this._send);

  final void Function(Object message) _send;
  final Map<String, _ReportedLane> _lanes = <String, _ReportedLane>{};
  bool? _probing;

  void update(_LaneReport report) {
    for (final peer in _lanes.keys.toList()) {
      if (!report.queueMicros.containsKey(peer)) {
        LinkDelay.shared.detach(_lanes.remove(peer)!);
      }
    }
    final now = DateTime.now();
    for (final MapEntry(key: peer, value: micros)
        in report.queueMicros.entries) {
      final lane = _lanes.putIfAbsent(peer, () {
        final lane = _ReportedLane(this);
        LinkDelay.shared.attach(lane, peerId: peer);
        return lane;
      });
      lane._queue = micros < 0 ? null : Duration(microseconds: micros);
      lane._at = now;
    }
  }

  void _setProbing(bool on) {
    if (on == _probing) return;
    _probing = on;
    _send(_ProbeLanes(on));
  }
}

class _ReportedLane implements TimedLane {
  _ReportedLane(this._owner);

  /// Reports come ten times a second; one this old is from a gone isolate.
  static const _stale = Duration(seconds: 1);

  final _ReportedLanes _owner;
  Duration? _queue;
  DateTime? _at;

  @override
  Duration? get queueing {
    final at = _at;
    return at == null || DateTime.now().difference(at) > _stale ? null : _queue;
  }

  @override
  set probing(bool value) => _owner._setProbing(value);
}
