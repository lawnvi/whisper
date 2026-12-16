import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:whisper/new_ui/input/input_controller.dart';
import 'package:whisper/new_ui/input/input_footer.dart';
import 'package:whisper/new_ui/input/input_rules.dart';
import 'package:whisper/new_ui/shell/shell_parts.dart';
import 'package:whisper/remote_input/remote_input_layout.dart';
import 'package:whisper/theme/whisper_ui.dart';

const _displayGap = 2.0;
const _statusMinHeight = 44.0;

/// `.scr`: one device's screens. They move and are chosen together; each
/// display carries the name, never the gap between two.
class InputScreenBlock extends StatefulWidget {
  const InputScreenBlock({
    super.key,
    required this.screen,
    required this.scale,
    required this.held,
    required this.selected,
    required this.selfName,
    required this.onTap,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDragCancel,
    required this.onNudge,
  });

  final InputScreen screen;
  final double scale;
  final bool held, selected;
  final String selfName;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onDragStart;
  final ValueChanged<Offset> onDragUpdate;
  final VoidCallback onDragEnd, onDragCancel;
  final void Function(int dx, int dy)? onNudge;

  @override
  State<InputScreenBlock> createState() => _InputScreenBlockState();
}

class _InputScreenBlockState extends State<InputScreenBlock> {
  final _focus = FocusNode(debugLabel: 'screen');
  bool _focused = false;

  /// Focus that came from a click shows no ring: the ring is for finding
  /// one's way with the keyboard.
  bool _byPointer = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space) {
      widget.onTap();
      return KeyEventResult.handled;
    }
    final step = HardwareKeyboard.instance.isShiftPressed ? 400 : 100;
    final nudge = widget.onNudge;
    if (nudge == null) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowLeft) {
      nudge(-step, 0);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      nudge(step, 0);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      nudge(0, -step);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      nudge(0, step);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  String? _statusText(BuildContext context) {
    final l10n = context.shellL10n;
    return switch (widget.screen.status) {
      InputScreenStatus.none => null,
      InputScreenStatus.waiting => l10n.inputStatusWaiting,
      InputScreenStatus.notConnected => l10n.inputStatusNotConnected,
      InputScreenStatus.controlling => l10n.mobileControlActive,
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.wc;
    final l10n = context.shellL10n;
    final screen = widget.screen;
    final scale = widget.scale;
    final name = screen.isSelf
        ? (widget.selfName.isEmpty ? screen.name : widget.selfName)
        : screen.name;
    final status = _statusText(context);
    final block = Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        SpringBuilder(
          value: widget.held ? 1 : 0,
          spring: WhisperSprings.snappy,
          animateWhenReduced: true,
          builder: (context, lifted, _) => Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              for (final display in screen.displays)
                _Display(
                  rect: inputDisplayRect(display, screen.bounds, scale),
                  self: screen.isSelf,
                  selected: widget.selected,
                  lifted: lifted.clamp(0.0, 1.0),
                ),
            ],
          ),
        ),
        // Every display says whose it is; the main one, with the menu bar,
        // also how it is.
        for (final display in screen.displays)
          _DisplayLabel(
            rect: inputDisplayRect(display, screen.bounds, scale),
            name: name,
            status: identical(display, screen.main) ? status : null,
          ),
        // Around each display, as the selection is on each.
        if (_focused && !widget.selected)
          for (final display in screen.displays)
            Positioned.fromRect(
              rect: inputDisplayRect(display, screen.bounds, scale).inflate(3),
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(WhisperRadius.xs + 3),
                    border: Border.all(
                      color: c.accent.withValues(alpha: .45),
                      width: 3,
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
    final draggable = widget.onDragStart != null;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: l10n.inputScreenLabel(name, inputResolutionText(context, screen)),
      child: Focus(
        focusNode: _focus,
        onKeyEvent: _onKey,
        onFocusChange: (focused) => setState(() {
          if (!focused) _byPointer = false;
          _focused =
              focused &&
              !_byPointer &&
              FocusManager.instance.highlightMode ==
                  FocusHighlightMode.traditional;
        }),
        child: MouseRegion(
          cursor: !draggable
              ? SystemMouseCursors.basic
              : widget.held
              ? SystemMouseCursors.grabbing
              : SystemMouseCursors.grab,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _byPointer = true;
              _focus.requestFocus();
              widget.onTap();
            },
            onPanStart: draggable
                ? (details) => widget.onDragStart!(details.globalPosition)
                : null,
            onPanUpdate: draggable
                ? (details) => widget.onDragUpdate(details.globalPosition)
                : null,
            onPanEnd: draggable ? (_) => widget.onDragEnd() : null,
            onPanCancel: draggable ? widget.onDragCancel : null,
            child: block,
          ),
        ),
      ),
    );
  }
}

/// One display of a device drawn at [scale], in the device's block; the
/// displays after the first leave a gap before them.
Rect inputDisplayRect(
  RemoteInputScreenRect display,
  RemoteInputScreenRect bounds,
  double scale,
) {
  final left = (display.left - bounds.left) * scale;
  final top = (display.top - bounds.top) * scale;
  final gapX = display.left > bounds.left ? _displayGap : 0.0;
  final gapY = display.top > bounds.top ? _displayGap : 0.0;
  return Rect.fromLTWH(
    left + gapX,
    top + gapY,
    math.max(1, display.width * scale - gapX),
    math.max(1, display.height * scale - gapY),
  );
}

/// The name in the middle of one display, and under it, on the main
/// display, the status.
class _DisplayLabel extends StatelessWidget {
  const _DisplayLabel({
    required this.rect,
    required this.name,
    required this.status,
  });

  final Rect rect;
  final String name;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final status = this.status;
    return Positioned.fromRect(
      rect: rect,
      child: IgnorePointer(
        child: rect.height < 20
            ? null
            : Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _Label(
                        text: name,
                        size: const WhisperType(touch: false).note,
                        weight: FontWeight.w600,
                      ),
                      if (status != null && rect.height >= _statusMinHeight)
                        Opacity(
                          opacity: .92,
                          child: _Label(
                            text: status,
                            size: const WhisperType(touch: false).tiny,
                            weight: FontWeight.w400,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({required this.text, required this.size, required this.weight});

  final String text;
  final double size;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: TextAlign.center,
    style: TextStyle(
      fontSize: size,
      fontWeight: weight,
      height: 1.25,
      leadingDistribution: TextLeadingDistribution.even,
      color: context.wc.ink,
    ),
  );
}

/// `.disp`: wallpaper, the white bar of a menu bar, a shade over both.
class _Display extends StatelessWidget {
  const _Display({
    required this.rect,
    required this.self,
    required this.selected,
    required this.lifted,
  });

  final Rect rect;
  final bool self, selected;
  final double lifted;

  @override
  Widget build(BuildContext context) {
    final c = context.wc;
    final radius = BorderRadius.circular(WhisperRadius.xs);
    return Positioned.fromRect(
      rect: rect,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: self ? c.tint : c.raised,
          borderRadius: radius,
          // On the screen itself, so there is no gap to it.
          border: Border.all(
            color: selected ? c.accent : c.border,
            width: selected ? 2 : .5,
            strokeAlign: BorderSide.strokeAlignInside,
          ),
          boxShadow: [
            ...WhisperScreens.shadow,
            for (final shadow in WhisperScreens.lifted)
              shadow.copyWith(
                color: shadow.color.withValues(alpha: shadow.color.a * lifted),
              ),
          ],
        ),
      ),
    );
  }
}
