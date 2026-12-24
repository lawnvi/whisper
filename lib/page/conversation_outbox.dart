import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:whisper/helper/desktop_clipboard_image.dart';
import 'package:whisper/helper/helper.dart';
import 'package:whisper/helper/toast.dart';
import 'package:whisper/helper/whisper_file_picker.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/new_ui/shell/shell_device_drop.dart';
import 'package:whisper/page/conversation_drafts.dart';
import 'package:whisper/page/conversation_log.dart';
import 'package:whisper/socket/svrmanager.dart';
import 'package:whisper/state/self_notes.dart';
import 'package:whisper/web_transfer/web_transfer_coordinator.dart';
import 'package:whisper/web_transfer/web_transfer_visitor.dart';
import 'package:whisper/widget/media_message_preview.dart';

/// Everything that leaves a conversation: typed text, the clipboard, pasted,
/// picked and dropped files. Holds what is pasted but not sent yet, and knows
/// the three places it can go: a device, a browser, or 本机, where sending means
/// it goes in the list and nowhere else.
class ConversationOutbox extends ChangeNotifier {
  ConversationOutbox({
    required this.peerId,
    required this.restoreConnection,
    required this.onNote,
    required this.say,
    ComposerDraft? draft,
  }) : _files = draft?.files ?? const [],
       _images = draft?.images ?? const [];

  final String peerId;

  /// Connects again if the connection dropped. Whether there is one now.
  final Future<bool> Function() restoreConnection;

  /// A note was added to 本机.
  final void Function(MessageData note) onNote;

  /// Tells the user something, if the page is still there.
  final void Function(
    String Function(AppLocalizations l10n) words, {
    AppToastTone tone,
  })
  say;

  /// The conversation is 本机. Known once this device's own id is read.
  bool toSelf = false;

  final _socket = WsSvrManager();
  final _web = WebTransferCoordinator.shared;
  final _notes = SelfNotes(LocalDatabase());

  List<ClipboardFileDraft> _files;
  List<ClipboardImageDraft> _images;
  bool _busy = false;
  bool _sendingText = false;
  bool _pickingWhileConnected = false;
  bool _disposed = false;

  /// Counts what changes the pasted things, so a slow read of the clipboard
  /// does not bring back what was removed meanwhile.
  int _pasteGeneration = 0;

  /// Pasted files or pictures waiting to be sent: never both.
  List<ClipboardFileDraft> get files => _files;
  List<ClipboardImageDraft> get images => _images;

  /// Files are being picked, read or handed over.
  bool get busy => _busy;

  /// The file picker is open and there was a connection when it opened. On
  /// Android the app is in the background meanwhile and may lose it.
  bool get pickingWhileConnected => _pickingWhileConnected;

  bool get _toBrowser => isWebVisitorUid(peerId);

  bool get canSend =>
      toSelf || _socket.isConnectedTo(peerId) || _web.canSend(peerId);

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _change(VoidCallback change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  void _setBusy(bool busy) => _change(() => _busy = busy);

  void _fail(String Function(AppLocalizations l10n) words) =>
      say(words, tone: AppToastTone.error);

  /// Sends what is in the composer, once even when asked twice.
  Future<bool> sendTyped(String text) async {
    if (_sendingText) return false;
    _sendingText = true;
    try {
      return await _sendText(text);
    } finally {
      _sendingText = false;
    }
  }

  /// The button says when it worked. Nothing to send has to be said in words.
  Future<bool> sendClipboard() async {
    final text = (await getClipboardText() ?? '').trim();
    if (text.isEmpty) {
      say((l10n) => l10n.shellTrayClipboardEmpty);
      return false;
    }
    return _sendText(text, fromClipboard: true);
  }

  Future<bool> _sendText(String typed, {bool fromClipboard = false}) async {
    final text = typed.trim();
    if (text.isEmpty) return false;
    try {
      if (toSelf) {
        onNote(await _notes.addText(peerId, text));
        return true;
      }
      if (_toBrowser) return await _web.sendText(peerId, text);
      final sent =
          _socket.isConnectedTo(peerId) &&
          await _socket.sendMessageTo(peerId, text, clipboard: fromClipboard);
      if (!sent) _fail((l10n) => l10n.messageSendFailed);
      return sent;
    } catch (error) {
      logConversationFailure(ConversationOperationKind.sendText, error);
      _fail((l10n) => l10n.messageSendFailed);
      return false;
    }
  }

  /// [draft] files live in a temporary folder, a screenshot for one.
  Future<bool> _sendFile(String path, {bool draft = false}) async {
    if (_toBrowser) return _web.sendFile(peerId, path, draft: draft);
    if (!toSelf) return _socket.sendFileTo(peerId, path);
    onNote(await _notes.addFile(peerId, path, draft: draft));
    return true;
  }

  Future<void> _sendPicked(PickedTransferFile item) async {
    if (!toSelf && !_toBrowser) {
      await _socket.sendPickedFileTo(peerId, item);
      return;
    }
    final path = item.path ?? item.androidContentUri ?? '';
    if (toSelf) {
      onNote(
        await _notes.addFile(peerId, path, name: item.name, size: item.size),
      );
    } else {
      await _web.sendFile(peerId, path, name: item.name, size: item.size);
    }
  }

  /// Sends a folder as one transfer. Scanning a large tree takes a moment,
  /// during which the composer shows that it is busy.
  Future<bool> _sendFolder(String path) async {
    if (_toBrowser) {
      _fail((l10n) => l10n.webTransferNoFolders);
      return false;
    }
    _setBusy(true);
    final FolderSendOutcome outcome;
    try {
      outcome = await _socket.sendFolderTo(peerId, path);
    } finally {
      _setBusy(false);
    }
    if (outcome == FolderSendOutcome.sent) return true;
    _fail((l10n) => folderSendFailureText(l10n, outcome));
    return false;
  }

  Future<void> pickFolder() async {
    if (!canSend || toSelf) return;
    try {
      final path = await WhisperFilePicker.pickFolder();
      if (path == null || _disposed) return;
      await _sendFolder(path);
    } catch (error) {
      logConversationFailure(ConversationOperationKind.pickFiles, error);
      _fail((l10n) => l10n.filePickerOpenFailed);
    }
  }

  Future<void> pickFiles() async {
    if (!canSend) return;
    final wasConnected = _socket.isConnectedTo(peerId);
    _pickingWhileConnected = wasConnected;
    try {
      if (wasConnected) await _socket.refreshConnectionLiveness(peerId);
      _setBusy(true);
      final picked = await WhisperFilePicker.pickFiles(allowMultiple: true);
      if (picked.isEmpty) return;
      if (wasConnected && !await restoreConnection()) {
        _fail((l10n) => l10n.connectFailed);
        return;
      }
      for (final item in picked) {
        await _sendPicked(item);
      }
    } catch (error) {
      logConversationFailure(ConversationOperationKind.pickFiles, error);
      _fail((l10n) => l10n.filePickerOpenFailed);
    } finally {
      _pickingWhileConnected = false;
      _setBusy(false);
    }
  }

  /// Files and folders let go over the conversation. Stops at the first that
  /// cannot go.
  Future<void> sendDropped(List<String> paths) async {
    if (paths.isEmpty || !canSend) return;
    try {
      for (final path in paths) {
        final type = await FileSystemEntity.type(path, followLinks: false);
        if (type == FileSystemEntityType.directory && !toSelf) {
          if (!await _sendFolder(path)) return;
        } else if (type != FileSystemEntityType.file ||
            !await _sendFile(path)) {
          _fail((l10n) => l10n.fileDropRejected);
          return;
        }
      }
    } catch (error) {
      logConversationFailure(ConversationOperationKind.sendDroppedFiles, error);
      _fail((l10n) => l10n.fileDropRejected);
    }
  }

  /// Takes files or a picture off the clipboard to wait here, or returns the
  /// text on it for the composer to insert.
  Future<String?> paste() async {
    if (!isDesktop() || !canSend) return null;
    final generation = ++_pasteGeneration;
    bool outdated() => _disposed || generation != _pasteGeneration;
    try {
      final files = await const DesktopClipboardFileReader().readFileDrafts(
        retainRemoteFiles: true,
      );
      if (outdated()) return null;
      if (files.isNotEmpty) {
        if (files.every(_isPicture)) {
          _addImages(files.map(_asPicture));
        } else {
          _change(() {
            _files = files;
            _images = const [];
          });
        }
        return null;
      }

      final image = await const DesktopClipboardImageReader().readImageDraft();
      if (outdated()) return null;
      if (image != null) {
        _addImages([image]);
        return null;
      }

      final text = await getClipboardText();
      return outdated() ? null : text;
    } catch (error) {
      logConversationFailure(ConversationOperationKind.readClipboard, error);
      return null;
    }
  }

  static bool _isPicture(ClipboardFileDraft file) =>
      mediaFileKindFor(name: file.fileName, path: file.path) ==
      MediaFileKind.image;

  static ClipboardImageDraft _asPicture(ClipboardFileDraft file) =>
      ClipboardImageDraft(
        path: file.path,
        fileName: file.fileName,
        size: file.size,
        bytes: Uint8List(0),
      );

  void _addImages(Iterable<ClipboardImageDraft> added) => _change(() {
    _files = const [];
    _images = [..._images, ...added];
  });

  void clearFiles() {
    _pasteGeneration++;
    if (_files.isEmpty) return;
    _change(() => _files = const []);
  }

  void removeImage(int index) {
    _pasteGeneration++;
    if (index < 0 || index >= _images.length) return;
    _change(() => _images = [..._images]..removeAt(index));
  }

  /// [marked] goes instead of [draft], if that is still here.
  void replaceImage(ClipboardImageDraft draft, ClipboardImageDraft marked) =>
      _change(() {
        _images = [
          for (final item in _images) identical(item, draft) ? marked : item,
        ];
      });

  Future<void> sendFiles() async {
    final drafts = _files;
    if (drafts.isEmpty || !canSend) return;
    _setBusy(true);
    var sent = 0;
    try {
      while (sent < drafts.length && await _sendFile(drafts[sent].path)) {
        sent++;
      }
    } catch (error) {
      logConversationFailure(
        ConversationOperationKind.sendClipboardFiles,
        error,
      );
    }
    _change(() {
      _files = drafts.sublist(sent);
      _busy = false;
    });
    if (sent < drafts.length) _fail((l10n) => l10n.clipboardFilesSendFailed);
  }

  Future<void> sendImages() async {
    final drafts = _images;
    if (drafts.isEmpty || !canSend) return;
    _setBusy(true);
    final sent = <String>{};
    var failed = false;
    try {
      for (final draft in drafts) {
        if (!await _sendFile(draft.path, draft: true)) {
          failed = true;
          break;
        }
        sent.add(draft.path);
      }
    } catch (error) {
      logConversationFailure(
        ConversationOperationKind.sendClipboardImage,
        error,
      );
      failed = true;
    }
    _change(() {
      _images = [
        for (final draft in _images)
          if (!sent.contains(draft.path)) draft,
      ];
      _busy = false;
    });
    if (failed) _fail((l10n) => l10n.clipboardImageSendFailed);
  }
}
