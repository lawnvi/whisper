import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:whisper/theme/whisper_ui.dart';
import 'package:whisper/theme/whisper_voice_orb.dart';

/// The orb in the middle of the microphone page: a ball of sky with clouds
/// drifting through it (`assets/shaders/voice_orb.frag`). Closed it is grey,
/// smaller and nearly still; open it is in colour, and swells and stirs with
/// what the phone hears, so it is plain that the phone is listening. Round it
/// a glow rises and flickers with the voice, and each word sends out a ring.
///
/// It fills the width it is given; the glow and the rings may reach past its
/// height, over what is above and below.
class VoiceOrb extends StatefulWidget {
  const VoiceOrb({
    super.key,
    required this.level,
    required this.live,
    required this.pressed,
    required this.connecting,
  });

  /// Its height: room for the ball at its loudest, breathing included.
  static const double box =
      WhisperVoiceOrb.size *
      (WhisperVoiceOrb.loud + 2 * WhisperVoiceOrb.connectingBreath);

  /// How far past the ball's radius the glow and the rings are painted.
  static const double _reach = 1 + WhisperVoiceOrb.rippleReach + .15;

  final ValueListenable<double> level;
  final bool live, pressed, connecting;

  @override
  State<VoiceOrb> createState() => _VoiceOrbState();
}

class _VoiceOrbState extends State<VoiceOrb>
    with SingleTickerProviderStateMixin {
  static Future<ui.FragmentProgram?>? _program;

  late final Ticker _ticker = createTicker(_tick);
  final _frame = _OrbFrame();
  final _voice = _Follow(WhisperSprings.follow);
  final _live = _Follow(WhisperSprings.smooth);
  final _press = _Follow(WhisperSprings.snappy, 1);
  final _breath = _Follow(WhisperSprings.smooth, WhisperVoiceOrb.breath);
  ui.FragmentShader? _shader;
  Duration _last = Duration.zero;
  double _clock = 0, _breathPhase = 0;
  double _trough = 0, _lastRipple = double.negativeInfinity;
  bool _still = false;

  static Future<ui.FragmentProgram?> _load() async {
    try {
      return await ui.FragmentProgram.fromAsset(
        'assets/shaders/voice_orb.frag',
      );
    } catch (_) {
      // Without it the orb is a plain gradient that still swells.
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _live.x = _live.target = widget.live ? 1 : 0;
    _frame.live = _live.x;
    unawaited(
      (_program ??= _load()).then((program) {
        if (!mounted || program == null) return;
        setState(() => _shader = program.fragmentShader());
      }),
    );
    unawaited(_ticker.start());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _shader?.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) {
    final dt = math.min(
      (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond,
      .05,
    );
    _last = elapsed;
    if (dt <= 0) return;
    _clock += dt;

    _voice.target = widget.live ? widget.level.value.clamp(0, 1) : 0;
    _live.target = widget.live ? 1 : 0;
    _press.target = widget.pressed ? WhisperVoiceOrb.pressed : 1;
    _breath.target = _still
        ? 0
        : widget.connecting
        ? WhisperVoiceOrb.connectingBreath
        : WhisperVoiceOrb.breath;
    for (final s in [_voice, _live, _press, _breath]) {
      s.step(dt);
    }

    final period = widget.connecting
        ? WhisperLoops.wave
        : WhisperVoiceOrb.breathe;
    _breathPhase +=
        dt *
        2 *
        math.pi *
        Duration.microsecondsPerSecond /
        period.inMicroseconds;
    final live = _live.x, voice = _voice.x;
    _ripple(voice);
    if (!_still) {
      _frame.drift +=
          dt *
          (ui.lerpDouble(
                WhisperVoiceOrb.driftAsleep,
                WhisperVoiceOrb.driftLive,
                live,
              )! +
              WhisperVoiceOrb.driftVoice * voice);
    }
    _frame
      ..voice = voice
      ..live = live
      ..aura =
          live *
          (WhisperVoiceOrb.auraSilent +
              (1 - WhisperVoiceOrb.auraSilent) * voice)
      ..scale =
          ui.lerpDouble(WhisperVoiceOrb.asleep, 1, live)! *
              _press.x *
              (1 + (WhisperVoiceOrb.loud - 1) * voice) +
          _breath.x * math.sin(_breathPhase)
      ..changed();
  }

  /// A ring goes out when the voice jumps up from where it last fell to.
  void _ripple(double voice) {
    final life =
        WhisperLoops.wave.inMicroseconds / Duration.microsecondsPerSecond;
    _frame.ripples.removeWhere((r) => _clock - r.born > life);
    for (final r in _frame.ripples) {
      r.progress = (_clock - r.born) / life;
    }
    _trough = math.min(_trough, voice);
    final gap =
        WhisperVoiceOrb.rippleGap.inMicroseconds /
        Duration.microsecondsPerSecond;
    if (_still ||
        voice < WhisperVoiceOrb.rippleFloor ||
        voice - _trough < WhisperVoiceOrb.rippleOnset ||
        _clock - _lastRipple < gap) {
      return;
    }
    _frame.ripples.add(_Ripple(_clock, voice));
    _lastRipple = _clock;
    _trough = voice;
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: const Size(double.infinity, VoiceOrb.box),
      painter: _OrbPainter(
        _frame,
        _shader,
        asleep: Theme.of(context).brightness == Brightness.dark
            ? WhisperVoiceOrb.asleepDark
            : -WhisperVoiceOrb.asleepLight,
      ),
    ),
  );
}

/// What the painter draws this frame.
class _OrbFrame extends ChangeNotifier {
  double scale = WhisperVoiceOrb.asleep, drift = 0, voice = 0, live = 0;
  double aura = 0;
  final ripples = <_Ripple>[];

  void changed() => notifyListeners();
}

class _Ripple {
  _Ripple(this.born, this.strength);

  final double born, strength;
  double progress = 0;
}

/// A value that goes after its target on a spring, keeping its speed when the
/// target moves, stepped by the frame instead of an AnimationController so
/// that one ticker drives them all.
class _Follow {
  _Follow(this.spring, [this.x = 0]) : target = x;

  final SpringDescription spring;
  double x, target, v = 0;

  void step(double dt) {
    if (x == target && v == 0) return;
    final s = SpringSimulation(spring, x, target, v);
    x = s.x(dt);
    v = s.dx(dt);
    if ((x - target).abs() < 1e-4 && v.abs() < 1e-3) {
      x = target;
      v = 0;
    }
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter(this.frame, this.shader, {required this.asleep})
    : super(repaint: frame);

  static const _colors = [
    WhisperVoiceOrb.top,
    WhisperVoiceOrb.mid,
    WhisperVoiceOrb.deep,
    WhisperVoiceOrb.swirl,
    WhisperVoiceOrb.cloud,
  ];

  final _OrbFrame frame;
  final ui.FragmentShader? shader;

  /// Where grey goes while closed: toward white (below 0) or black.
  final double asleep;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = WhisperVoiceOrb.size * frame.scale / 2;
    _paintRipples(canvas, center, radius);
    final shader = this.shader;
    if (shader == null) {
      final box = Rect.fromCircle(center: center, radius: radius);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = ui.Gradient.linear(box.topCenter, box.bottomCenter, [
            for (final c in _colors.take(3)) _asleep(c),
          ]),
      );
      return;
    }
    final area = Rect.fromCenter(
      center: center,
      width: size.width,
      height: 2 * radius * VoiceOrb._reach,
    );
    shader
      ..setFloat(0, center.dx - area.left)
      ..setFloat(1, center.dy - area.top)
      ..setFloat(2, radius)
      ..setFloat(3, frame.drift)
      ..setFloat(4, frame.voice)
      ..setFloat(5, frame.live)
      ..setFloat(6, asleep)
      ..setFloat(7, frame.aura);
    var i = 8;
    for (final c in _colors) {
      shader
        ..setFloat(i++, c.r)
        ..setFloat(i++, c.g)
        ..setFloat(i++, c.b)
        ..setFloat(i++, c.a);
    }
    // The shader reads coordinates from the corner of what it fills.
    canvas
      ..save()
      ..translate(area.left, area.top)
      ..drawRect(Offset.zero & area.size, Paint()..shader = shader)
      ..restore();
  }

  void _paintRipples(Canvas canvas, Offset center, double radius) {
    for (final r in frame.ripples) {
      final left = 1 - r.progress;
      final out = 1 - left * left * left;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5)
        ..strokeWidth = ui.lerpDouble(4, 1.5, r.progress)!
        ..color = WhisperVoiceOrb.mid.withValues(
          alpha: left * left * .6 * r.strength * frame.live,
        );
      canvas.drawCircle(
        center,
        radius * (1 + WhisperVoiceOrb.rippleReach * out),
        paint,
      );
    }
  }

  /// [c] as grey as the shader makes it while closed.
  Color _asleep(Color c) {
    final grey = .299 * c.r + .587 * c.g + .114 * c.b;
    final toward = asleep < 0 ? 1.0 : 0.0;
    final g = grey + (toward - grey) * asleep.abs();
    return Color.lerp(
      Color.from(alpha: 1, red: g, green: g, blue: g),
      c,
      frame.live,
    )!;
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      old.shader != shader || old.asleep != asleep || old.frame != frame;
}
