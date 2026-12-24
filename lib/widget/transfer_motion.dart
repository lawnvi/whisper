import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:whisper/helper/byte_size.dart';
import 'package:whisper/model/file_transfer.dart';
import 'package:whisper/state/transfer_progress.dart';
import 'package:whisper/state/transfer_speed_meter.dart';

/// How far a transfer looks done at a moment, from reports of how far it got
/// that come a few times a second.
///
/// Between reports it goes on at the speed of the last few, so a bar never
/// stands still and then jumps, but never further than one and a half report
/// gaps past the last one, about where the next is due. It eases toward that
/// point instead of snapping to it, and it never goes back: a report behind
/// what is shown is waited for. Only a transfer that starts over, or another
/// size, moves it back, at once.
final class ProgressMotion {
  /// Seconds the shown value takes to close most of the way in.
  static const follow = 0.12;

  /// Report gaps it may run past the last report.
  static const ahead = 1.5;

  int _size = 0;
  int _reported = 0;
  Duration? _reportedAt;
  double? _rate;
  double _gap = 0.1;
  double _shown = 0;
  Duration? _shownAt;

  /// Bytes per second over the last few reports, or null before two.
  double? get rate => _rate;

  /// The share of the whole it moves in a second, or null while unknown.
  double? get fractionPerSecond {
    final rate = _rate;
    return rate == null || _size <= 0 ? null : rate / _size;
  }

  /// [bytes] of [size] were done at [at].
  void report(int bytes, int size, Duration at) {
    final before = _reportedAt;
    if (before == null || size != _size || bytes < _reported) {
      // The first report, another file, or the transfer started over: show
      // where it is, and learn its speed afresh.
      _shown = bytes.toDouble();
      _shownAt = null;
      _rate = null;
    } else {
      final seconds =
          (at - before).inMicroseconds / Duration.microsecondsPerSecond;
      if (seconds >= 0.02) {
        final sample = (bytes - _reported) / seconds;
        final rate = _rate;
        _rate = rate == null ? sample : rate * 0.7 + sample * 0.3;
        _gap = _gap * 0.7 + math.min(seconds, 1.0) * 0.3;
      }
    }
    _size = size;
    _reported = bytes;
    _reportedAt = at;
  }

  double _target(Duration now) {
    final at = _reportedAt;
    var target = _reported.toDouble();
    final rate = _rate;
    if (at != null && rate != null && rate > 0) {
      final since =
          math.max(0, (now - at).inMicroseconds) /
          Duration.microsecondsPerSecond;
      target += rate * math.min(since, _gap * ahead);
    }
    return math.min(target, _size.toDouble());
  }

  /// The fraction to show at [now]; called once a frame.
  double at(Duration now) {
    if (_size <= 0) return 0;
    final last = _shownAt;
    final seconds = last == null
        ? 1 / 60
        : math.max(0, (now - last).inMicroseconds) /
              Duration.microsecondsPerSecond;
    _shownAt = now;
    final target = _target(now);
    final next = _shown + (target - _shown) * (1 - math.exp(-seconds / follow));
    if (next > _shown) _shown = next;
    return _shown / _size;
  }

  /// Whether what is shown still has somewhere to go: false once it has
  /// caught up with a transfer that stopped reporting, so frames can stop.
  bool moving(Duration now) {
    final at = _reportedAt;
    if (at == null || _size <= 0) return false;
    final waited = (now - at).inMicroseconds / Duration.microsecondsPerSecond;
    final settled = _target(now) - _shown < _size / 10000;
    return !(settled && waited > _gap * ahead);
  }
}

/// What [TransferMotion] gives the widgets below it. A bar or a ring repaints
/// from [fraction] on every frame; text rebuilds from [percent], which
/// changes with the whole number, and [speed], once a second.
final class TransferMotionValues {
  TransferMotionValues._();

  final ValueNotifier<double> _fraction = ValueNotifier(0);
  final ValueNotifier<int> _percent = ValueNotifier(0);
  final ValueNotifier<double?> _speed = ValueNotifier(null);

  ValueListenable<double> get fraction => _fraction;
  ValueListenable<int> get percent => _percent;

  /// Bytes per second while it moves, else null.
  ValueListenable<double?> get speed => _speed;

  void _dispose() {
    _fraction.dispose();
    _percent.dispose();
    _speed.dispose();
  }
}

/// Moves the progress of [transferId] smoothly for everything below it, by
/// [TransferMotionScope]. It listens to [TransferProgress], not to the page:
/// the page can stay still while the bar moves.
///
/// It steps when the bar has moved about [step] of its length, under a pixel
/// of a card's bar, not on every frame: at 25 MB/s of a 500 MB file that is
/// about 17 steps a second where frames would be 120, and each frame redraws
/// the whole window. Nothing moves offstage or with animations turned off.
class TransferMotion extends StatefulWidget {
  const TransferMotion({
    super.key,
    required this.transferId,
    required this.child,
  });

  final String transferId;
  final Widget child;

  @override
  State<TransferMotion> createState() => _TransferMotionState();
}

class _TransferMotionState extends State<TransferMotion> {
  static final Stopwatch _clock = Stopwatch()..start();
  static const _speedEvery = Duration(seconds: 1);

  /// Of the whole bar: a 276 wide card bar moves 0.8 at a step.
  static const step = 0.003;
  static const _soonest = Duration(milliseconds: 40);
  static const _latest = Duration(seconds: 1);

  final TransferMotionValues _values = TransferMotionValues._();
  final ProgressMotion _motion = ProgressMotion();

  /// The speed shown: an average over seconds, as reports come unevenly.
  final TransferSpeedMeter _meter = TransferSpeedMeter();
  late ValueListenable<TransferSnapshot?> _reports;
  Timer? _timer;
  bool _still = false;
  bool _shown = true;
  bool _moving = false;
  Duration? _speedAt;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    final shown = TickerMode.of(context);
    if (still != _still || shown != _shown) {
      _still = still;
      _shown = shown;
      _onReport();
    }
  }

  @override
  void didUpdateWidget(TransferMotion old) {
    super.didUpdateWidget(old);
    if (old.transferId != widget.transferId) {
      _reports.removeListener(_onReport);
      _listen();
    }
  }

  void _listen() {
    _reports = TransferProgress.shared.of(widget.transferId)
      ..addListener(_onReport);
    _onReport();
  }

  void _onReport() {
    final snapshot = _reports.value;
    if (snapshot == null) return;
    final now = _clock.elapsed;
    _motion.report(snapshot.committedBytes, snapshot.size, now);
    _meter.add(now.inMilliseconds, snapshot.committedBytes);
    final moving = snapshot.state == FileTransferState.transferring;
    if (moving && !_still && _shown) {
      if (!_moving) {
        _moving = true;
        _tick();
      }
      return;
    }
    _moving = false;
    _timer?.cancel();
    final done =
        snapshot.state == FileTransferState.verifying ||
        snapshot.state == FileTransferState.completed;
    _values._fraction.value = done ? 1 : snapshot.progress.clamp(0, 1);
    _values._percent.value = wholePercent(snapshot);
    _values._speed.value = moving ? _meter.bytesPerSecond?.toDouble() : null;
  }

  void _tick() {
    final now = _clock.elapsed;
    final fraction = _motion.at(now);
    _values._fraction.value = fraction;
    _values._percent.value = (fraction * 100).floor().clamp(0, 99);
    final speedAt = _speedAt;
    if (speedAt == null || now - speedAt >= _speedEvery) {
      _speedAt = now;
      _values._speed.value = _meter.bytesPerSecond?.toDouble();
    }
    if (!_motion.moving(now)) {
      // Caught up with a transfer that stopped reporting: the next report
      // starts it again.
      _moving = false;
      return;
    }
    final perSecond = _motion.fractionPerSecond;
    final wait = perSecond == null || perSecond <= 0
        ? _soonest * 2
        : Duration(microseconds: (step / perSecond * 1e6).round());
    _timer = Timer(
      wait < _soonest ? _soonest : (wait > _latest ? _latest : wait),
      _tick,
    );
  }

  @override
  void dispose() {
    _reports.removeListener(_onReport);
    _timer?.cancel();
    _values._dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      TransferMotionScope._(values: _values, child: widget.child);
}

/// Hands [TransferMotionValues] down without rebuilding anything: the values
/// stay the same object for as long as the transfer does.
class TransferMotionScope extends InheritedWidget {
  const TransferMotionScope._({required this.values, required super.child});

  final TransferMotionValues values;

  static TransferMotionValues? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TransferMotionScope>()?.values;

  @override
  bool updateShouldNotify(TransferMotionScope old) => values != old.values;
}

/// Speed over whole percent, right-aligned, as a page header shows the
/// transfer under way: text that changes once a second and with the whole
/// number, not on every frame.
class TransferFigures extends StatelessWidget {
  const TransferFigures({super.key, required this.style});

  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final motion = TransferMotionScope.maybeOf(context);
    if (motion == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([motion.percent, motion.speed]),
      builder: (context, _) {
        final speed = motion.speed.value;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              speed == null || speed <= 0
                  ? ''
                  : '${formatSize(speed.round())}/s',
              style: style,
            ),
            Text('${motion.percent.value}%', style: style),
          ],
        );
      },
    );
  }
}

/// [value] as it moves under a [TransferMotion], or as given: for an
/// indicator that takes a plain number. Only [build]'s widget rebuilds.
Widget followingFraction(
  BuildContext context,
  double? value,
  Widget Function(double? value) build,
) {
  final motion = value == null ? null : TransferMotionScope.maybeOf(context);
  if (motion == null) return build(value);
  return ValueListenableBuilder<double>(
    valueListenable: motion.fraction,
    builder: (context, shown, _) => build(shown),
  );
}

/// A label that is only a percentage ("37%") follows the whole percent under
/// a [TransferMotion]; any other label stays as it is.
Widget followingPercentLabel(
  BuildContext context,
  String label,
  Widget Function(String label) build,
) {
  final motion = RegExp(r'^\d{1,3}%$').hasMatch(label)
      ? TransferMotionScope.maybeOf(context)
      : null;
  if (motion == null) return build(label);
  return ValueListenableBuilder<int>(
    valueListenable: motion.percent,
    builder: (context, percent, _) => build('$percent%'),
  );
}
