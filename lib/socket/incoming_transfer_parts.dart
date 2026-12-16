import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:synchronized/synchronized.dart';
import 'package:whisper/model/LocalDatabase.dart'
    show FileTransferAdmission, FileTransferData, MessageData;
import 'package:whisper/model/file_transfer.dart';
import 'package:whisper/model/message.dart';
import 'package:whisper/socket/file_transfer_v3.dart';
import 'package:whisper/socket/folder_transfer_sink.dart';
export 'package:whisper/socket/transfer_file_receive.dart'
    show IncomingAckClock;
import 'package:whisper/socket/whisper_frame_v3.dart';

/// Writes what arrives for one transfer in order, without making the frame
/// that brought it wait for the disk. An error is kept and raised by
/// [drain].
final class IncomingWritePipeline {
  IncomingWritePipeline({required this.writtenOffset});

  Future<void> _tail = Future<void>.value();
  Object? _error;
  StackTrace? _stackTrace;
  int writtenOffset;

  void add(
    RandomAccessFile writer,
    Uint8List payload, {
    required int endOffset,
  }) {
    _tail = _tail.then((_) async {
      if (_error != null) {
        return;
      }
      try {
        await writer.writeFrom(payload);
        writtenOffset = endOffset;
      } catch (error, stackTrace) {
        _error = error;
        _stackTrace = stackTrace;
      }
    });
  }

  Future<void> drain() async {
    await _tail;
    final error = _error;
    if (error != null) {
      Error.throwWithStackTrace(error, _stackTrace ?? StackTrace.current);
    }
  }
}

/// A folder being received: its worker and what has been acknowledged.
final class IncomingFolder {
  IncomingFolder({required this.session, required this.ackedOffset});

  final FolderReceiveSession session;
  int ackedOffset;
  bool ackPending = false;

  /// Repeats the last acknowledgement while the worker is busy, see
  /// the engine.
  Timer? keepAlive;
  bool acknowledgedSinceKeepAlive = false;

  /// Whether the sender was told to send in this session. It was not if
  /// staging already held the whole folder.
  bool announced = false;
}

/// One transfer's operations, one at a time.
final class TransferOperationLane {
  final Lock lock = Lock();
  int users = 0;
}

final class TransferAdmissionRejected implements Exception {
  const TransferAdmissionRejected(this.decision);

  final FileTransferAdmission decision;
}

bool matchesIncomingFileOffer(MessageData persisted, MessageData incoming) {
  return persisted.sender == incoming.sender &&
      persisted.receiver == incoming.receiver &&
      persisted.name == incoming.name &&
      persisted.clipboard == incoming.clipboard &&
      persisted.size == incoming.size &&
      persisted.type == MessageEnum.File &&
      persisted.content == incoming.content &&
      persisted.message == incoming.message &&
      persisted.timestamp == incoming.timestamp &&
      persisted.uuid == incoming.uuid &&
      persisted.md5 == incoming.md5 &&
      persisted.fileTimestamp == incoming.fileTimestamp;
}

FileTransferData incomingTransferDraft(
  MessageData message,
  FileTransferV3Metadata metadata,
) {
  final now = DateTime.now().millisecondsSinceEpoch;
  return FileTransferData(
    transferId: message.uuid,
    messageUuid: message.uuid,
    messageRowId: 0,
    peerUid: message.sender,
    direction: FileTransferDirection.incoming,
    state: FileTransferState.queued,
    finalPath: '',
    tempPath: '',
    size: message.size,
    checksumAlgorithm: metadata.checksumAlgorithm,
    checksumValue: metadata.checksumValue,
    chunkSize: metadata.chunkSize,
    committedBytes: 0,
    resumeProofResetCount: 0,
    lastError: '',
    createdAt: now,
    updatedAt: now,
  );
}

Future<void> closeReceivingTransferHandles({
  required RandomAccessFile? writer,
  required IncomingWritePipeline? writePipeline,
  required IOSink? sink,
  required bool flush,
}) async {
  if (writer != null) {
    try {
      await writePipeline?.drain();
      if (flush) {
        await writer.flush();
      }
    } finally {
      await writer.close();
    }
  }
  if (sink != null) {
    if (flush) {
      await sink.flush();
    }
    await sink.close();
  }
}

Future<void> deleteCanceledIncomingTempPath({
  required bool isFolder,
  required Future<Directory> Function() stagingDirectory,
  required Future<File> Function() tempFile,
  required void Function(Object error) onError,
}) async {
  try {
    if (isFolder) {
      final staging = await stagingDirectory();
      if (await staging.exists()) {
        await staging.delete(recursive: true);
      }
      return;
    }
    var file = await tempFile();
    if (await file.exists()) {
      file = await tempFile();
      await file.delete();
    }
  } catch (error) {
    onError(error);
  }
}

FileTransferV3Control incomingTransferTerminalControl(
  FileTransferData transfer,
) {
  final action = switch (transfer.state) {
    FileTransferState.completed => FileTransferV3Action.complete,
    FileTransferState.canceled => FileTransferV3Action.cancel,
    _ => FileTransferV3Action.error,
  };
  final failureReason = transfer.state == FileTransferState.failed
      ? switch (transfer.lastError) {
          'queue_full' => FileTransferFailureReason.queueFull,
          'storage' => FileTransferFailureReason.storage,
          'integrity' => FileTransferFailureReason.integrity,
          _ => FileTransferFailureReason.receiver,
        }
      : FileTransferFailureReason.none;
  return FileTransferV3Control(
    action: action,
    transferId: transfer.transferId,
    durableOffset: transfer.state == FileTransferState.completed
        ? transfer.size
        : transfer.committedBytes,
    size: transfer.size,
    failureReason: failureReason,
    skippedEntries: transfer.state == FileTransferState.completed
        ? transfer.skippedEntries ?? 0
        : 0,
  );
}

WhisperFrameType whisperFrameTypeForControlAction(
  FileTransferV3Action action,
) => switch (action) {
  FileTransferV3Action.ready => WhisperFrameType.fileReady,
  FileTransferV3Action.ack => WhisperFrameType.fileAck,
  FileTransferV3Action.verify => WhisperFrameType.fileAck,
  FileTransferV3Action.complete => WhisperFrameType.fileComplete,
  FileTransferV3Action.cancel => WhisperFrameType.fileCancel,
  FileTransferV3Action.error => WhisperFrameType.fileError,
};

bool isActiveSupersededOutgoingState(FileTransferState state) =>
    state == FileTransferState.negotiating ||
    state == FileTransferState.transferring ||
    state == FileTransferState.verifying ||
    state == FileTransferState.queued;
