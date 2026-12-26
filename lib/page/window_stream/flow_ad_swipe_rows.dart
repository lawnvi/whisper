import 'dart:async';

import 'package:flutter/material.dart';
import 'package:whisper/theme/whisper_icons.dart';
import 'package:whisper/theme/whisper_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../window_stream/ad_swipe_setting.dart';
import 'flow_ad_swipe_words.dart';

/// The ad swipe in 更多: its switch, how often to look and for which words.
/// The menu stays open while they change, and the rows keep their height, on
/// or off.
class AdSwipeRows extends StatelessWidget {
  const AdSwipeRows({super.key, required this.setting, this.touch = false});

  final AdSwipeSetting setting;
  final bool touch;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = WhisperType(touch: touch);
    return ListenableBuilder(
      listenable: setting,
      builder: (context, _) {
        void toggle() => unawaited(setting.setOn(!setting.on));
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: toggle,
              child: _row(
                context,
                l10n.windowStreamAdSwipe,
                WhisperSwitch(
                  value: setting.on,
                  onChanged: (_) => toggle(),
                  label: l10n.windowStreamAdSwipe,
                ),
              ),
            ),
            IgnorePointer(
              ignoring: !setting.on,
              child: ExcludeFocus(
                excluding: !setting.on,
                child: Opacity(
                  opacity: setting.on ? 1 : .5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _row(
                        context,
                        l10n.windowStreamAdSwipeInterval,
                        LiquidSegmented<int>(
                          segments: {
                            for (final seconds in AdSwipeSetting.intervals)
                              seconds: l10n.windowStreamAdSwipeSeconds(seconds),
                          },
                          selected: setting.seconds,
                          onChanged: (value) =>
                              unawaited(setting.setSeconds(value)),
                          height: touch ? 34 : 26,
                          hitExtend: touch ? 7 : 0,
                          fontSize: type.note,
                          segmentPadding: 9,
                        ),
                      ),
                      _wordsRow(context, l10n),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// The words that set it off, and the way to change them.
  Widget _wordsRow(BuildContext context, AppLocalizations l10n) => Pressable(
    scale: 1,
    radius: WhisperRadius.menuRow,
    label: l10n.windowStreamAdSwipeWords,
    onTap: () => unawaited(showAdSwipeWords(context, setting, touch: touch)),
    child: _row(
      context,
      l10n.windowStreamAdSwipeWords,
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // The words never make the menu wider.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Text(
              AdSwipeSetting.join(setting.words),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: WhisperType(touch: touch).body,
                height: 1.3,
                color: context.wc.ink2,
              ),
            ),
          ),
          const SizedBox(width: 6),
          WhisperIcon(
            WhisperGlyph.right,
            size: 13,
            weight: 2,
            color: context.wc.ink3,
          ),
        ],
      ),
    ),
  );

  /// As [PanelMenuRow] measures its own.
  Widget _row(BuildContext context, String label, Widget end) => Container(
    constraints: BoxConstraints(minHeight: touch ? 48 : 34),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: WhisperType(touch: touch).body,
              height: 1.3,
              color: context.wc.ink,
            ),
          ),
        ),
        const SizedBox(width: 12),
        end,
      ],
    ),
  );
}
