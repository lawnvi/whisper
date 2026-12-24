import 'package:flutter/material.dart';
import 'package:whisper/theme/whisper_ui.dart';

/// A colour that follows the pointer: [hover] under it, [press] while down.
/// Springs, so it never jumps. What a touch screen does not have, it never
/// shows.
class HoverFill extends StatefulWidget {
  const HoverFill({
    super.key,
    required this.child,
    this.base,
    this.hover,
    this.press,
    this.radius = 0,
  });

  final Widget child;
  final Color? base, hover, press;
  final double radius;

  @override
  State<HoverFill> createState() => _HoverFillState();
}

class _HoverFillState extends State<HoverFill> {
  bool _hovered = false, _down = false;

  void _setDown(bool down) {
    if (down != _down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: Listener(
      onPointerDown: (_) => _setDown(true),
      onPointerUp: (_) => _setDown(false),
      onPointerCancel: (_) => _setDown(false),
      child: SpringBuilder(
        value: _hovered ? 1 : 0,
        spring: WhisperSprings.snappy,
        animateWhenReduced: true,
        child: widget.child,
        builder: (context, h, child) => SpringBuilder(
          value: _down ? 1 : 0,
          spring: WhisperSprings.snappy,
          animateWhenReduced: true,
          child: child,
          builder: (context, p, child) {
            final hover = widget.hover ?? widget.base;
            final over = Color.lerp(widget.base, hover, h.clamp(0.0, 1.0));
            final color = widget.press == null
                ? over
                : Color.lerp(over, widget.press, p.clamp(0.0, 1.0));
            return DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(widget.radius),
              ),
              child: child,
            );
          },
        ),
      ),
    ),
  );
}
