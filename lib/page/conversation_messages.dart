import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:whisper/helper/android_document_picker.dart';
import 'package:whisper/helper/byte_size.dart';
import 'package:whisper/helper/desktop_clipboard_image.dart';
import 'package:whisper/helper/file.dart';
import 'package:whisper/helper/helper.dart';
import 'package:whisper/helper/toast.dart';
import 'package:whisper/helper/transfer_failure_message.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/model/file_transfer.dart';
import 'package:whisper/model/message.dart';
import 'package:whisper/page/conversation_files.dart';
import 'package:whisper/page/conversation_log.dart';
import 'package:whisper/state/folder_message.dart';
import 'package:whisper/theme/whisper_ui.dart';
import 'package:whisper/web_transfer/web_transfer_visitor.dart';
import 'package:whisper/widget/chat_message_list.dart';
import 'package:whisper/widget/desktop_file_drag_source.dart';
import 'package:whisper/widget/file_message_card.dart';
import 'package:whisper/widget/folder_skipped_dialog.dart';
import 'package:whisper/widget/media_message_preview.dart';
import 'package:whisper/widget/message_link_text.dart';
import 'package:whisper/widget/transfer_motion.dart';

/// A text or a notification in a conversation.
class ConversationTextMessage extends StatelessWidget {
  const ConversationTextMessage({
    super.key,
    required this.message,
    required this.mine,
    required this.selecting,
  });

  final MessageData message;
  final bool mine;

  /// Messages are being picked: a click picks this one, nothing else.
  final bool selecting;

  String get _text {
    final content = message.content ?? '';
    if (message.type != MessageEnum.Notification) return content;
    final decoded = jsonDecode(message.content ?? '{}');
    final data = decoded is Map ? decoded : const <String, Object?>{};
    return "【${data['app']}】${data['title']}\n${data['text']}";
  }

  @override
  Widget build(BuildContext context) {
    final c = context.wc;
    final text = _text;
    final style = TextStyle(
      fontSize: WhisperType(touch: !isDesktop()).body,
      height: 1.45,
      color: mine ? c.onTint : c.ink,
    );
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: MessageHoverCopy(
        text: text,
        mine: mine,
        enabled: isDesktop() && !selecting,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: mine ? c.tintHover : c.bubble,
            borderRadius: BorderRadius.circular(WhisperRadius.bubble),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            child: MessageSelectionColors(
              mine: mine,
              child: MessageLinkText(
                text: text,
                style: style,
                linkStyle: style.copyWith(
                  color: mine ? c.onTint : c.accentText,
                  decoration: TextDecoration.underline,
                  decorationColor: mine ? c.onTint : c.accentText,
                ),
                linksEnabled: !selecting,
                onOpen: (uri) => _openLink(context, uri),
                textAlign: TextAlign.left,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openLink(BuildContext context, Uri uri) async {
    final failed = AppLocalizations.of(context)!.messageLinkOpenFailed;
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (error) {
      logConversationFailure(ConversationOperationKind.openLink, error);
    }
    if (!opened && context.mounted) {
      showAppToast(failed, tone: AppToastTone.error);
    }
  }
}

/// A file, folder, picture, video or sound in a conversation, with how its
/// transfer is going.
class ConversationFileMessage extends StatelessWidget {
  const ConversationFileMessage({
    super.key,
    required this.message,
    required this.mine,
    required this.peer,
    required this.connected,
    required this.files,
    required this.onRetry,
    required this.onCancel,
  });

  final MessageData message;
  final bool mine;
  final DeviceData peer;
  final bool connected;
  final ConversationFiles files;
  final void Function(String transferId) onRetry;
  final void Function(String transferId) onCancel;

  @override
  Widget build(BuildContext context) {
    final transfer = files.transferOf(message);
    final state = transfer?.state;
    final ended = state != null && isTerminalFileTransferState(state);
    final outgoing = transfer?.direction == FileTransferDirection.outgoing;
    final stalled =
        state == FileTransferState.paused ||
        state == FileTransferState.waitingReconnect;
    final path = files.pathOf(message);
    final missing =
        !mine &&
        path.isNotEmpty &&
        (transfer == null || state == FileTransferState.completed) &&
        !files.isOnDisk(path);
    final neverArrived =
        mine &&
        !connected &&
        transfer == null &&
        !message.acked &&
        message.timestamp < peer.lastTime;
    final failed =
        neverArrived ||
        missing ||
        state == FileTransferState.failed ||
        state == FileTransferState.canceled;
    final canRetry = outgoing && (state == FileTransferState.failed || stalled);
    final canCancel = transfer != null && !ended && (outgoing || !stalled);
    final retry = canRetry ? () => onRetry(message.uuid) : null;
    final cancel = canCancel ? () => onCancel(message.uuid) : null;

    // A folder is never previewed as media, whatever its name ends in.
    final isFolder = folderOfferOf(message) != null;
    final kind = isFolder
        ? MediaFileKind.other
        : mediaFileKindFor(name: message.name, path: message.path);
    final moving = transfer != null && !ended;
    return DesktopFileDragSource(
      peerId: peer.uid,
      path: path,
      name: message.name,
      enabled: files.canTakeOut(message),
      child: kind == MediaFileKind.other
          ? _card(
              context,
              active: moving && state != FileTransferState.queued,
              isFolder: isFolder,
              missing: missing,
              failed: failed,
              onRetry: retry,
              onCancel: cancel,
            )
          // No bubble behind a picture: it stands on its own.
          : ClipRRect(
              borderRadius: BorderRadius.circular(WhisperRadius.m),
              child: _moving(
                moving,
                MediaMessagePreview(
                  kind: kind,
                  path: path,
                  name: message.name,
                  status: _status(
                    AppLocalizations.of(context)!,
                    sizeUnderWay: false,
                  ),
                  contentAvailable: files.hasContent(message),
                  progress: moving ? transfer.progress : null,
                  verifying: state == FileTransferState.verifying,
                  failed: failed || canRetry,
                  onRetry: retry,
                  onCancel: cancel,
                ),
              ),
            ),
    );
  }

  Widget _card(
    BuildContext context, {
    required bool active,
    required bool isFolder,
    required bool missing,
    required bool failed,
    required VoidCallback? onRetry,
    required VoidCallback? onCancel,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final c = context.wc;
    final transfer = files.transferOf(message);
    final skipped = _skippedEntries;
    return _moving(
      active,
      FileMessageCard(
        name: message.name,
        isFolder: isFolder,
        // Cancelled on purpose: it says so, without the warning.
        problem: missing
            ? l10n.fileMissingHere
            : failed && transfer?.state != FileTransferState.canceled
            ? (mine ? l10n.fileSendFailed : l10n.fileReceiveFailed)
            : null,
        active: active,
        verifying: transfer?.state == FileTransferState.verifying,
        progress: transfer?.progress ?? 0,
        statusKey: (failed, transfer?.state),
        // The page does not rebuild as the bytes move: this reads the latest.
        statusText: (progress) => _status(l10n, progress: progress),
        cardColor: mine ? c.tintHover : c.bubble,
        borderColor: c.sep,
        skippedLabel: skipped > 0 ? l10n.folderSkippedCount(skipped) : null,
        onShowSkipped: () => unawaited(
          showFolderSkippedDialog(
            context,
            transferId: message.uuid,
            skippedCount: skipped,
          ),
        ),
        retryTooltip: l10n.retry,
        cancelTooltip: l10n.cancel,
        onRetry: onRetry,
        onCancel: onCancel,
      ),
    );
  }

  /// Under [TransferMotion] the progress below moves on its own, without the
  /// page rebuilding.
  Widget _moving(bool moving, Widget child) =>
      moving ? TransferMotion(transferId: message.uuid, child: child) : child;

  /// Entries of a folder that were left out, by either device.
  int get _skippedEntries {
    final folder = folderOfferOf(message);
    final transfer = files.transferOf(message);
    if (folder == null ||
        (transfer != null && transfer.state != FileTransferState.completed)) {
      return 0;
    }
    return folder.skippedAtSource + (transfer?.skippedEntries ?? 0);
  }

  /// A file's size, or for a folder how many files it holds and their size.
  String _size(AppLocalizations l10n) {
    final folder = folderOfferOf(message);
    if (folder == null) return formatSize(message.size);
    if (folder.fileCount == 0) return l10n.folderFileCount(0);
    return '${l10n.folderFileCount(folder.fileCount)} · '
        '${formatSize(folder.totalBytes)}';
  }

  /// While a folder is under way its file count reads as progress, such as
  /// "3,214/14,797 files", once the transfer knows how far it has got.
  String _sizeUnderWay(AppLocalizations l10n, TransferSnapshot transfer) {
    final folder = folderOfferOf(message);
    final done = transfer.filesDone;
    if (folder == null || done == null || folder.fileCount == 0) {
      return _size(l10n);
    }
    return '${l10n.folderFileProgress(done.clamp(0, folder.fileCount), folder.fileCount)} · '
        '${formatSize(folder.totalBytes)}';
  }

  /// Without [sizeUnderWay] a moving transfer is only its percentage: a
  /// picture or a sound has no room for the size beside the speed.
  String _status(
    AppLocalizations l10n, {
    double? progress,
    bool sizeUnderWay = true,
  }) {
    final transfer = files.transferOf(message);
    if (transfer == null) {
      // Offered to a browser, which has not fetched it yet.
      return isWebVisitorUid(peer.uid) && message.receiver == peer.uid
          ? l10n.webTransferAwaitingDownload
          : _size(l10n);
    }
    final percent = ((progress ?? transfer.progress) * 100).toStringAsFixed(0);
    return switch (transfer.state) {
      FileTransferState.queued => l10n.fileTransferQueued,
      FileTransferState.negotiating =>
        transfer.committedBytes > 0
            ? l10n.fileTransferPreparingResume(percent)
            : l10n.fileTransferNegotiating,
      FileTransferState.transferring =>
        sizeUnderWay
            ? '${_sizeUnderWay(l10n, transfer)}  $percent%'
            : '$percent%',
      FileTransferState.waitingReconnect => l10n.fileTransferWaitingReconnect(
        percent,
      ),
      FileTransferState.paused => l10n.fileTransferPaused,
      FileTransferState.verifying =>
        transfer.direction == FileTransferDirection.outgoing
            ? l10n.fileTransferWaitingPeerVerification
            : l10n.fileTransferVerifying,
      FileTransferState.completed => _size(l10n),
      FileTransferState.failed => transferFailureMessage(
        l10n,
        transfer.lastError,
      ),
      FileTransferState.canceled => l10n.fileTransferCanceled,
    };
  }
}

/// Opens the file of [message]: pictures, videos and sounds in Whisper, the
/// rest in the system's own app. [messages] are those to leaf through.
void openConversationFile(
  BuildContext context, {
  required MessageData message,
  required List<MessageData> messages,
  required ConversationFiles files,
}) {
  files.forgetDisk();
  final path = files.pathOf(message);
  if (folderOfferOf(message) != null) {
    if (files.isOnDisk(path)) unawaited(openDir(path));
    return;
  }
  final kind = mediaFileKindFor(name: message.name, path: path);
  if (kind == MediaFileKind.video && !files.hasContent(message)) return;
  final isAndroidContentUri = path.startsWith('content://');
  void openOutside() {
    if (isAndroidContentUri) {
      unawaited(AndroidDocumentPicker.shared.openDocument(path));
    } else {
      openFile(path);
    }
  }

  if (kind == MediaFileKind.other ||
      (!isAndroidContentUri && !File(path).existsSync())) {
    openOutside();
    return;
  }
  final gallery = kind == MediaFileKind.image
      ? files.galleryFrom(message, messages)
      : null;
  unawaited(
    showMediaViewer(
      context,
      kind: kind,
      path: path,
      name: message.name,
      imageGallery: gallery?.images,
      initialImageIndex: gallery?.initialIndex ?? 0,
      onOpenExternally: openOutside,
    ),
  );
}

/// Puts the file of [message] on the clipboard, and says whether it worked.
Future<void> copyConversationFile(
  AppLocalizations l10n, {
  required MessageData message,
  required ConversationFiles files,
}) async {
  var copied = false;
  if (files.canTakeOut(message)) {
    final path = files.pathOf(message);
    final isImage =
        folderOfferOf(message) == null &&
        mediaFileKindFor(name: message.name, path: path) == MediaFileKind.image;
    copied = await const DesktopClipboardFileWriter().writeFilePaths(<String>[
      path,
    ], asImage: isImage);
  }
  showAppToast(
    copied ? l10n.fileCopied : l10n.fileCopyFailed,
    tone: copied ? AppToastTone.success : AppToastTone.error,
  );
}
