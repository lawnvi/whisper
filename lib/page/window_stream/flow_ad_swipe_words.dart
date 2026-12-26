import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:whisper/new_ui/phone/phone_parts.dart';
import 'package:whisper/new_ui/shell/shell_parts.dart';
import 'package:whisper/theme/whisper_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../window_stream/ad_swipe_setting.dart';

/// Asks for the words that set off the ad swipe, over the menu it was opened
/// from. Emptied, it goes back to the usual ones.
Future<void> showAdSwipeWords(
  BuildContext context,
  AdSwipeSetting setting, {
  required bool touch,
}) {
  Widget sheet(BuildContext _) => _WordsSheet(setting: setting, touch: touch);
  return touch
      ? showPhoneSheet<void>(context, builder: sheet)
      : showShellSheet<void>(context, scrolls: false, builder: sheet);
}

class _WordsSheet extends StatefulWidget {
  const _WordsSheet({required this.setting, required this.touch});

  final AdSwipeSetting setting;
  final bool touch;

  @override
  State<_WordsSheet> createState() => _WordsSheetState();
}

class _WordsSheetState extends State<_WordsSheet> {
  late final _text = TextEditingController(
    text: AdSwipeSetting.join(widget.setting.words),
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    unawaited(widget.setting.setWords(AdSwipeSetting.split(_text.text)));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final touch = widget.touch;
    final type = WhisperType(touch: touch);
    final c = context.wc;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.windowStreamAdSwipe,
          style: TextStyle(
            fontSize: type.head,
            fontWeight: FontWeight.w600,
            color: c.ink,
          ),
        ),
        const SizedBox(height: 14),
        ShellField(
          label: l10n.windowStreamAdSwipeWords,
          controller: _text,
          hint: AdSwipeSetting.join(AdSwipeSetting.defaultWords),
          touch: touch,
          autofocus: true,
          inputFormatters: [LengthLimitingTextInputFormatter(200)],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 10),
        Text(
          l10n.windowStreamAdSwipeWordsNote,
          style: TextStyle(fontSize: type.note, height: 1.4, color: c.ink2),
        ),
      ],
    );
    void cancel() => Navigator.of(context).pop();
    final actions = Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (touch) ...[
          Flexible(
            child: PhoneButton(label: l10n.cancel, onTap: cancel),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: PhoneButton(
              label: l10n.shellDone,
              kind: ShellButtonKind.primary,
              onTap: _save,
            ),
          ),
        ] else ...[
          ShellButton(label: l10n.cancel, onTap: cancel),
          const SizedBox(width: 8),
          ShellButton(
            label: l10n.shellDone,
            kind: ShellButtonKind.primary,
            onTap: _save,
          ),
        ],
      ],
    );
    return touch
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [content, const SizedBox(height: 14), actions],
          )
        : ShellSheetBody(content: content, actions: actions);
  }
}
