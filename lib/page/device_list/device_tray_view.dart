import 'package:flutter/widgets.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/model/file_transfer.dart';
import 'package:whisper/state/chat_session_list.dart';

/// What the window knows at this moment that the tray shows as well.
@immutable
class DeviceTrayView {
  const DeviceTrayView({
    required this.l10n,
    required this.locale,
    required this.dark,
    required this.selfId,
    required this.sessions,
    required this.transfers,
  });

  final AppLocalizations l10n;
  final Locale locale;
  final bool dark;
  final String? selfId;
  final List<ChatSessionItem> sessions;

  /// Running or last known file transfers.
  final Iterable<TransferSnapshot> transfers;

  String nameOf(String uid) {
    for (final session in sessions) {
      if (session.device.uid == uid) return session.device.label;
    }
    return uid;
  }

  Iterable<TransferSnapshot> get moving => transfers.where(
    (transfer) => switch (transfer.state) {
      FileTransferState.queued ||
      FileTransferState.negotiating ||
      FileTransferState.transferring ||
      FileTransferState.verifying => true,
      _ => false,
    },
  );
}

String transferFileName(TransferSnapshot transfer) =>
    transfer.finalPath.split(RegExp(r'[/\\]')).last;
