import 'package:flutter/material.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/state/server_start_failure.dart';
import 'package:whisper/widget/glass_dialog.dart';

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
      final description = switch (classifyServerStartFailure(error)) {
        ServerStartFailure.addressInUse => l10n.serverPortInUse(port),
        ServerStartFailure.permissionDenied => l10n.serverPermissionDenied,
        ServerStartFailure.unavailable => l10n.serverUnavailableHelp,
      };
      return WhisperAlertDialog(
        title: l10n.startServerFailed,
        content: Text(description),
        actions: [
          WhisperDialogButton(
            label: l10n.retry,
            prominent: true,
            onPressed: () => Navigator.pop(context, ServerStartRecovery.retry),
          ),
          WhisperDialogButton(
            label: l10n.setting,
            onPressed: () =>
                Navigator.pop(context, ServerStartRecovery.settings),
          ),
          WhisperDialogButton(
            label: l10n.cancel,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      );
    },
  );
}
