import 'dart:io';

import 'package:whisper/helper/helper.dart' show isDesktop;
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/model/file_transfer.dart';
import 'package:whisper/model/message.dart';
import 'package:whisper/state/transfer_progress.dart';
import 'package:whisper/widget/media_message_preview.dart';

/// What a conversation knows about the files in it: how far each transfer is,
/// where the file ended up, and whether it is still there.
class ConversationFiles {
  final Map<String, TransferSnapshot> _transfers = {};

  /// Asking the disk on the UI thread is slow on Android, where shared storage
  /// goes through FUSE, and this is asked for every file message on every build.
  /// Remembered until a transfer moves, the app comes back, or a file is opened.
  final Map<String, bool> _knownOnDisk = {};

  TransferSnapshot? transferOf(MessageData message) => _transfers[message.uuid];

  /// Takes what the database holds, unless something newer was heard already.
  /// Whether it was taken.
  bool restore(TransferSnapshot stored) {
    final current = _transfers[stored.transferId];
    if (current != null && current.updatedAt > stored.updatedAt) return false;
    _transfers[stored.transferId] = stored;
    return true;
  }

  /// Takes what a transfer just reported. True when more than how far it got
  /// changed: progress is drawn by the widgets that show it, under
  /// TransferMotion, so the page only rebuilds then.
  bool update(TransferSnapshot snapshot) {
    if (isTerminalFileTransferState(snapshot.state)) forgetDisk();
    final reshaped = changesShape(_transfers[snapshot.transferId], snapshot);
    _transfers[snapshot.transferId] = snapshot;
    return reshaped;
  }

  String pathOf(MessageData message) {
    final transfer = transferOf(message);
    return transfer != null &&
            transfer.state == FileTransferState.completed &&
            transfer.finalPath.isNotEmpty
        ? transfer.finalPath
        : message.path;
  }

  void forgetDisk() => _knownOnDisk.clear();

  /// Whether [path] is still there, as a file or as a received folder.
  bool isOnDisk(String path) {
    if (path.isEmpty) return false;
    return _knownOnDisk.putIfAbsent(
      path,
      () => FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound,
    );
  }

  /// Whether the whole file is here, to copy or drag out of the conversation.
  bool canTakeOut(MessageData message) {
    if (!isDesktop() || !isOnDisk(pathOf(message))) return false;
    final transfer = transferOf(message);
    return transfer == null || transfer.state == FileTransferState.completed;
  }

  /// Whether there is a picture, video or sound to show yet.
  bool hasContent(MessageData message) {
    final path = pathOf(message);
    if (!path.startsWith('content://') && !isOnDisk(path)) return false;
    final transfer = transferOf(message);
    return transfer == null ||
        transfer.direction == FileTransferDirection.outgoing ||
        transfer.state == FileTransferState.completed;
  }

  /// The pictures of the conversation in the order they were sent, to leaf
  /// through from [selected]. [messages] has the newest first.
  ({List<MediaViewerImage> images, int initialIndex}) galleryFrom(
    MessageData selected,
    List<MessageData> messages,
  ) {
    final images = <MediaViewerImage>[];
    var initialIndex = -1;
    for (final message in messages.reversed) {
      if (message.type != MessageEnum.File) continue;
      final path = pathOf(message);
      if (mediaFileKindFor(name: message.name, path: path) !=
              MediaFileKind.image ||
          !hasContent(message)) {
        continue;
      }
      if (_isSame(message, selected)) initialIndex = images.length;
      images.add(MediaViewerImage(path: path, name: message.name));
    }
    if (initialIndex < 0) {
      initialIndex = images.length;
      images.add(MediaViewerImage(path: pathOf(selected), name: selected.name));
    }
    return (images: images, initialIndex: initialIndex);
  }

  static bool _isSame(MessageData a, MessageData b) =>
      identical(a, b) ||
      (b.uuid.isNotEmpty && a.uuid == b.uuid) ||
      (b.id > 0 && a.id == b.id);
}
