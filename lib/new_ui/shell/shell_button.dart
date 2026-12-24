import 'package:flutter/material.dart';
import 'package:whisper/theme/hover_fill.dart';
import 'package:whisper/theme/whisper_icons.dart';
import 'package:whisper/theme/whisper_ui.dart';

enum ShellButtonKind { normal, primary, quiet, danger }

/// DESIGN.md「组件」's one button, `.btn` in the prototype: a capsule 28 high,
/// 36 when [large], 44 and 48 at [touch] size. Its label gives way before it
/// pushes out of a narrow row.
class ShellButton extends StatelessWidget {
  const ShellButton({
    super.key,
    required this.label,
    required this.onTap,
    this.kind = ShellButtonKind.normal,
    this.large = false,
    this.touch = false,
    this.glyph,
    this.color,
    this.inset,
    this.stretch = false,
  });

  final String label;
  final VoidCallback? onTap;
  final ShellButtonKind kind;
  final bool large, touch;
  final WhisperGlyph? glyph;

  /// For a button with a meaning of its own: 删除 in `bad`. A filled one keeps
  /// its white.
  final Color? color;

  /// Beside the label, for buttons sharing a narrow row.
  final double? inset;

  /// As wide as it may be, with the label in the middle.
  final bool stretch;

  @override
  Widget build(BuildContext context) {
    final c = context.wc;
    final type = WhisperType(touch: touch);
    final height = touch ? (large ? 48.0 : 44.0) : (large ? 36.0 : 28.0);
    final beside = inset ?? (touch ? 16.0 : (large ? 20.0 : 13.0));
    final background = switch (kind) {
      ShellButtonKind.normal => c.fill,
      ShellButtonKind.primary => c.accent,
      ShellButtonKind.quiet => Colors.transparent,
      ShellButtonKind.danger => c.badSolid,
    };
    final foreground = switch (kind) {
      ShellButtonKind.normal => color ?? c.ink,
      ShellButtonKind.primary || ShellButtonKind.danger => c.onAccent,
      ShellButtonKind.quiet => color ?? c.accentText,
    };
    final pointed = kind == ShellButtonKind.normal && onTap != null
        ? c.fill2
        : background;
    return Opacity(
      opacity: onTap == null ? .5 : 1,
      child: Pressable(
        onTap: onTap,
        radius: WhisperRadius.capsule,
        // 44 to look at and 48 to hit: what is added is the same colour as what
        // is behind it, there for a finger.
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: touch && !large ? 2 : 0),
          child: HoverFill(
            base: background,
            hover: pointed,
            press: pointed,
            radius: WhisperRadius.capsule,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: beside,
                  vertical: touch ? 4 : 0,
                ),
                child: _content(type, foreground),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(WhisperType type, Color foreground) => Row(
    mainAxisSize: stretch ? MainAxisSize.max : MainAxisSize.min,
    // In the middle when something stretches the button.
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      if (glyph != null) ...[
        WhisperIcon(glyph!, size: touch ? 14 : 13, color: foreground),
        const SizedBox(width: 5),
      ],
      Flexible(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: large ? type.body : type.note,
            fontWeight: FontWeight.w500,
            color: foreground,
          ),
        ),
      ),
    ],
  );
}

/// The filled button of a page with one thing to do.
class ShellFilledButton extends StatelessWidget {
  const ShellFilledButton({
    super.key,
    required this.label,
    required this.onTap,
    this.touch = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool touch;

  @override
  Widget build(BuildContext context) => ShellButton(
    label: label,
    onTap: onTap,
    kind: ShellButtonKind.primary,
    large: true,
    touch: touch,
  );
}
