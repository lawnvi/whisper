import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../helper/helper.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/whisper_ui.dart';
import '../../widget/glass_dialog.dart';

/// Asks before something that cannot be undone (deleting for good). It names
/// what is affected; the destructive button is red. True when confirmed.
Future<bool> showFilesConfirm(
  BuildContext context, {
  required String title,
  required String detail,
  required String confirmLabel,
  List<String> names = const [],
  IconData icon = CupertinoIcons.trash,
}) async {
  unawaited(HapticFeedback.mediumImpact());
  final confirmed = await showWhisperDialog<bool>(
    context,
    builder: (context) {
      void answer(bool value) => Navigator.of(context).pop(value);
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () => answer(false),
          const SingleActivator(LogicalKeyboardKey.enter): () => answer(true),
          const SingleActivator(LogicalKeyboardKey.numpadEnter): () =>
              answer(true),
        },
        child: Focus(
          autofocus: true,
          child: WhisperAlertDialog(
            icon: Icon(icon, size: 28, color: context.wc.bad),
            title: title,
            content: _Affected(detail: detail, names: names),
            actions: [
              WhisperDialogButton(
                label: AppLocalizations.of(context)!.cancel,
                onPressed: () => answer(false),
              ),
              WhisperDialogButton(
                label: confirmLabel,
                destructive: true,
                onPressed: () => answer(true),
              ),
            ],
          ),
        ),
      );
    },
  );
  return confirmed ?? false;
}

class _Affected extends StatelessWidget {
  const _Affected({required this.detail, required this.names});

  final String detail;
  final List<String> names;

  static const _shown = 3;

  @override
  Widget build(BuildContext context) {
    final c = context.wc;
    final more = names.length - _shown;
    final note = WhisperType(touch: !isDesktop()).note;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(detail),
        if (names.isNotEmpty) ...[
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.fill,
              borderRadius: BorderRadius.circular(WhisperRadius.s),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final name in names.take(_shown))
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.start,
                      style: TextStyle(fontSize: note, color: c.ink),
                    ),
                  if (more > 0)
                    Text(
                      AppLocalizations.of(context)!.remoteFilesAndMore(more),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
