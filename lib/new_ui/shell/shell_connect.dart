import 'dart:async';

import 'package:flutter/material.dart';
import 'package:whisper/helper/toast.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/new_ui/shell/shell_connection_check.dart';
import 'package:whisper/state/connection_diagnostic.dart';
import 'package:whisper/state/peer_connect_flow.dart';
import 'package:whisper/widget/glass_dialog.dart';

/// Connects through [PeerConnectFlow] and says why when it does not work, with
/// [onRetry] where trying again can help. The device once connected, null
/// otherwise. [canShow] says whether the page that asked is still in front;
/// the attempt itself goes on without it.
Future<DeviceData?> connectWithFeedback(
  BuildContext context, {
  required String host,
  required int port,
  String peerId = '',
  String publicKeyHash = '',
  bool chosen = true,
  bool Function()? canShow,
  required Future<void> Function() onRetry,
}) async {
  final outcome = await PeerConnectFlow.shared.connect(
    host: host,
    port: port,
    peerId: peerId,
    publicKeyHash: publicKeyHash,
    chosen: chosen,
  );
  if (outcome case PeerConnected(:final device)) return device;
  if (!context.mounted || !(canShow?.call() ?? true)) return null;
  final l10n = AppLocalizations.of(context)!;
  switch (outcome) {
    case PeerConnected() || PeerConnectCancelled():
      break;
    case PeerConnectBusy():
      showAppToast(l10n.connectAlreadyInProgress);
    case PeerConnectFailed(:final reason):
      final stage = ConnectionDiagnostic.fromReason(reason).stage;
      showConnectionFailure(
        context,
        stage,
        description: connectionFailureText(l10n, reason),
        onRetry: switch (stage) {
          ConnectionDiagnosticStage.identity ||
          ConnectionDiagnosticStage.version => null,
          _ => onRetry,
        },
      );
  }
  return null;
}

/// Why connecting did not work: [description], or what [stage] says.
void showConnectionFailure(
  BuildContext context,
  ConnectionDiagnosticStage stage, {
  Future<void> Function()? onRetry,
  String? description,
}) {
  final l10n = AppLocalizations.of(context)!;
  showWhisperDialog<void>(
    context,
    builder: (dialogContext) => WhisperGlassDialog(
      constraints: const BoxConstraints(
        minWidth: 300,
        maxWidth: 440,
        maxHeight: 620,
      ),
      title: Row(
        children: <Widget>[
          Icon(
            stage == ConnectionDiagnosticStage.identity
                ? Icons.shield_outlined
                : Icons.wifi_find_rounded,
            color: Theme.of(dialogContext).colorScheme.error,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.connectionDiagnosticTitle,
              style: Theme.of(
                dialogContext,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
      content: Text(description ?? connectionDiagnosticText(l10n, stage)),
      actions: <Widget>[
        WhisperDialogButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          label: l10n.cancel,
        ),
        if (onRetry != null)
          WhisperDialogButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              unawaited(onRetry());
            },
            label: l10n.retry,
            prominent: true,
          ),
      ],
    ),
  );
}
