import 'package:whisper/theme/whisper_ui.dart';
import 'package:flutter/material.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/state/server_start_failure.dart';
import 'package:whisper/widget/glass_dialog.dart';
import 'package:whisper/helper/helper.dart' show isDesktop;

enum ServerStartRecovery { retry, settings }

Future<ServerStartRecovery?> showServerStartFailureDialog(
  BuildContext context, {
  required Object? error,
  required int port,
}) {
  return showWhisperDialog<ServerStartRecovery>(
    context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      final theme = Theme.of(context);
      final palette = context.wc;
      final description = switch (classifyServerStartFailure(error)) {
        ServerStartFailure.addressInUse => l10n.serverPortInUse(port),
        ServerStartFailure.permissionDenied => l10n.serverPermissionDenied,
        ServerStartFailure.unavailable => l10n.serverUnavailableHelp,
      };
      return AlertDialog(
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 420),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: palette.raised,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        scrollable: true,
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        actionsPadding: const EdgeInsets.fromLTRB(12, 0, 16, 12),
        actionsOverflowButtonSpacing: 4,
        titleTextStyle: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.onSurface,
          fontSize: WhisperType(touch: !isDesktop()).head,
          fontWeight: FontWeight.w600,
        ),
        contentTextStyle: theme.textTheme.bodyMedium?.copyWith(
          color: palette.ink2,
          height: 1.5,
        ),
        title: Text(l10n.startServerFailed),
        content: Text(description),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: palette.ink2),
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(context, ServerStartRecovery.settings),
            child: Text(l10n.setting),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ServerStartRecovery.retry),
            child: Text(l10n.retry),
          ),
        ],
      );
    },
  );
}
