import 'package:flutter/material.dart';
import 'package:whisper/helper/byte_size.dart';
import 'package:whisper/helper/helper.dart';
import 'package:whisper/theme/whisper_icons.dart';
import 'package:whisper/theme/whisper_ui.dart';
import 'package:whisper/widget/subtle_motion.dart';
import 'package:whisper/widget/transfer_motion.dart';

/// The card a conversation shows for a file or a folder that is not
/// previewed as media: what it is, how its transfer stands, and the actions
/// that apply.
class FileMessageCard extends StatelessWidget {
  const FileMessageCard({
    super.key,
    required this.name,
    required this.isFolder,
    required this.problem,
    required this.active,
    required this.verifying,
    required this.progress,
    required this.statusKey,
    required this.statusText,
    required this.cardColor,
    required this.borderColor,
    required this.retryTooltip,
    required this.cancelTooltip,
    this.skippedLabel,
    this.onShowSkipped,
    this.onRetry,
    this.onCancel,
  });

  static const skippedKey = ValueKey('file-message-card-skipped');

  final String name;
  final bool isFolder;

  /// What went wrong, in a word or two ("发送失败"), or null.
  final String? problem;

  /// A transfer is under way, so progress stands in for the icon.
  final bool active;
  final bool verifying;
  final double progress;

  /// Changes whenever the status line should cross-fade to a new text.
  final Object statusKey;

  /// The status line; called with the progress shown while [active]. Under
  /// a [TransferMotion] that is its whole percent, and the speed follows.
  final String Function(double? progress) statusText;
  final Color cardColor;
  final Color borderColor;
  final String retryTooltip;
  final String cancelTooltip;

  /// For a folder some of whose entries were left out: how many, as text.
  final String? skippedLabel;
  final VoidCallback? onShowSkipped;
  final VoidCallback? onRetry;
  final VoidCallback? onCancel;

  /// The status line while a transfer moves. Under a [TransferMotion] it
  /// rebuilds when the whole percent or the speed changes; without one it
  /// stands at [progress].
  Widget _movingStatus(TextStyle style) => Builder(
    builder: (context) {
      final motion = TransferMotionScope.maybeOf(context);
      if (motion == null || verifying) {
        return Text(statusText(progress), style: style);
      }
      return ListenableBuilder(
        listenable: Listenable.merge([motion.percent, motion.speed]),
        builder: (context, _) {
          final speed = motion.speed.value;
          final status = statusText(motion.percent.value / 100);
          return Text(
            speed == null || speed <= 0
                ? status
                : '$status · ${formatSize(speed.round())}/s',
            style: style,
          );
        },
      );
    },
  );

  /// The bar: it repaints on its own under a [TransferMotion].
  Widget _movingBar() => Builder(
    builder: (context) {
      final motion = TransferMotionScope.maybeOf(context);
      if (verifying) return const WhisperProgressBar(value: 1);
      return motion == null
          ? WhisperProgressBar(value: progress.clamp(0, 1))
          : WhisperProgressBar.following(motion.fraction);
    },
  );

  /// `.fcard`: paper, a name on one line, then size and progress. The sheet stays
  /// the same whatever happens to the transfer; only the words say so.
  Widget _buildNew(BuildContext context) {
    final c = context.wc;
    final touch = !isDesktop();
    final type = WhisperType(touch: touch);
    final second = TextStyle(
      fontSize: type.note,
      color: c.ink2Glass,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final skippedLabel = this.skippedLabel;
    // A small icon and a word or two in the warning colour; the rest of the
    // line stays secondary, as a whole line in amber looks dirty.
    Widget warned(String text, {bool warn = false, String? problem}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (warn) ...[
          WhisperIcon(WhisperGlyph.warn, size: 12, color: c.warn),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                if (problem != null) ...[
                  TextSpan(
                    text: problem,
                    style: TextStyle(
                      color: c.warn,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const TextSpan(text: ' · '),
                ],
                TextSpan(text: text),
              ],
            ),
            overflow: TextOverflow.ellipsis,
            style: second,
          ),
        ),
      ],
    );
    Widget iconAction(WhisperGlyph glyph, String label, VoidCallback onTap) =>
        Pressable(
          onTap: onTap,
          radius: WhisperRadius.xs,
          label: label,
          child: SizedBox.square(
            dimension: touch ? 48 : 28,
            child: Center(
              child: WhisperIcon(glyph, size: 14, color: c.ink2Glass),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.bubble,
        borderRadius: BorderRadius.circular(WhisperRadius.bubble),
      ),
      child: Row(
        children: [
          isFolder
              ? const WhisperFolderArt(size: 30)
              : const WhisperDocArt(size: 30),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: type.body,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
                    color: c.ink,
                  ),
                ),
                WhisperAnimatedSwitcher(
                  value: statusKey,
                  alignment: Alignment.centerLeft,
                  child: active
                      ? _movingStatus(second)
                      : warned(
                          statusText(null),
                          warn: problem != null,
                          problem: problem,
                        ),
                ),
                if (active) ...[const SizedBox(height: 6), _movingBar()],
                if (skippedLabel != null)
                  Pressable(
                    key: skippedKey,
                    onTap: onShowSkipped,
                    radius: WhisperRadius.xs,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: warned(skippedLabel, warn: true),
                    ),
                  ),
              ],
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: 11),
            iconAction(WhisperGlyph.flip, retryTooltip, onRetry!),
          ],
          if (onCancel != null) ...[
            const SizedBox(width: 11),
            iconAction(WhisperGlyph.x, cancelTooltip, onCancel!),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _buildNew(context);
  }
}
