import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:whisper/theme/whisper_ui.dart';

/// Progress: a 4 high bar. The fill follows a spring, or with [following]
/// moves as that value does without rebuilding (a transfer's
/// `TransferMotion`).
///
/// A spring's fill has a soft highlight passing over it while it runs, not
/// when full or with reduced motion. A transfer's has a gloss that stands
/// still instead: a lighter top and a glow at its head, moving only with
/// the fill. A passing highlight redraws the whole window on every frame,
/// and a transfer runs for minutes: passes every few seconds took the
/// raster thread from 8% to 40%.
class WhisperProgressBar extends StatefulWidget {
  const WhisperProgressBar({super.key, required double this.value})
    : following = null;

  const WhisperProgressBar.following(
    ValueListenable<double> this.following, {
    super.key,
  }) : value = null;

  final double? value;
  final ValueListenable<double>? following;

  @override
  State<WhisperProgressBar> createState() => _WhisperProgressBarState();
}

class _WhisperProgressBarState extends State<WhisperProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sheen = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  void _sync() {
    final value = widget.value;
    final run =
        value != null && value < 1 && !MediaQuery.disableAnimationsOf(context);
    if (run && !_sheen.isAnimating) _sheen.repeat();
    if (!run && _sheen.isAnimating) _sheen.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(WhisperProgressBar old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _sheen.dispose();
    super.dispose();
  }

  Widget _paint(ValueListenable<double> value) {
    final c = context.wc;
    return CustomPaint(
      size: const Size(double.infinity, 4),
      painter: _ProgressBarPainter(
        value: value,
        sheen: _sheen,
        gloss: widget.following != null,
        track: c.fill2,
        fill: c.accent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final following = widget.following;
    return RepaintBoundary(
      child: following != null
          ? _paint(following)
          : SpringBuilder(
              value: widget.value!.clamp(0.0, 1.0),
              builder: (context, v, _) =>
                  _paint(AlwaysStoppedAnimation(v.clamp(0.0, 1.0))),
            ),
    );
  }
}

class _ProgressBarPainter extends CustomPainter {
  _ProgressBarPainter({
    required this.value,
    required this.sheen,
    required this.gloss,
    required this.track,
    required this.fill,
  }) : super(repaint: Listenable.merge([value, sheen]));

  /// The head glows this long, at most half the fill.
  static const _head = 28.0;

  final ValueListenable<double> value;
  final AnimationController sheen;
  final bool gloss;
  final Color track, fill;

  @override
  void paint(Canvas canvas, Size size) {
    final bar = Offset.zero & size;
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(bar, const Radius.circular(2)))
      ..drawRect(bar, Paint()..color = track);
    final width = size.width * value.value.clamp(0.0, 1.0);
    if (width > 0) {
      final filled = Rect.fromLTWH(0, 0, width, size.height);
      canvas.drawRect(filled, Paint()..color = fill);
      if (gloss) {
        canvas.drawRect(
          filled,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Radix.whiteA4, Radix.whiteA0],
            ).createShader(filled),
        );
        final head = Rect.fromLTRB(
          width - (width / 2 < _head ? width / 2 : _head),
          0,
          width,
          size.height,
        );
        canvas.drawRect(
          head,
          Paint()
            ..shader = const LinearGradient(
              colors: [Radix.whiteA0, Radix.whiteA6],
            ).createShader(head),
        );
      }
      if (sheen.isAnimating) {
        final shift = width * (-1 + 2 * sheen.value);
        canvas
          ..clipRect(filled)
          ..drawRect(
            filled.shift(Offset(shift, 0)),
            Paint()
              ..shader = const LinearGradient(
                colors: [Radix.whiteA0, Radix.whiteA7, Radix.whiteA0],
              ).createShader(filled.shift(Offset(shift, 0))),
          );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ProgressBarPainter old) =>
      old.value != value ||
      old.gloss != gloss ||
      old.track != track ||
      old.fill != fill;
}
