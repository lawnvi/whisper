import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:whisper/helper/file_descriptor_reader.dart';
import 'package:whisper/helper/native_streaming_sha256.dart';
import 'package:whisper/socket/whisper_frame_v3.dart';

// A file sent over `/transfer` is read, framed and hashed in the transfer
// isolate, where its frames are encrypted: its bytes never cross from the
// main isolate. A folder's stream comes to it straight from the isolate that
// reads the folder. The main isolate still decides each frame (pacing, the
// window, the watchdog) and sends only where and how much. See
// docs/internals/thread-layout.md.

/// What the transfer isolate needs to send one file or folder.
final class FileSendSpec {
  const FileSendSpec({
    required this.path,
    required this.size,
    required this.hash,
  }) : folder = null,
       descriptor = null;

  /// A document the platform opened once and handed over as [descriptor]
  /// (an Android `content://` file). It belongs to whoever has the spec:
  /// the session that opens it closes it, and anyone who cannot pass it on
  /// calls [release].
  const FileSendSpec.descriptor({
    required int this.descriptor,
    required this.size,
    required this.hash,
  }) : path = '',
       folder = null;

  /// A folder's stream, read by the isolate that takes requests at
  /// [reader] (`folder_transfer_source.dart`).
  const FileSendSpec.folder({required SendPort reader, required this.size})
    : path = '',
      hash = false,
      folder = reader,
      descriptor = null;

  final String path;
  final int size;

  /// Whether to work out the file's SHA-256 from what it sends: the sender
  /// did not know it when it offered the file.
  final bool hash;
  final SendPort? folder;
  final int? descriptor;

  /// Closes [descriptor] when it goes no further.
  void release() {
    final fd = descriptor;
    if (fd != null) closeFileDescriptor(fd);
  }
}

/// One frame of a file the transfer isolate reads itself, as the file
/// transfer engine hands it to the connection.
final class WorkerFileFrame {
  const WorkerFileFrame({
    required this.sendId,
    required this.transferId,
    required this.offset,
    required this.length,
    required this.sequence,
    required this.readHere,
    this.isValid,
  });

  final int sendId;
  final String transferId;
  final int offset;
  final int length;
  final int sequence;

  /// Reads and frames it in this isolate instead, for when it goes over
  /// `/chat`.
  final Future<Object> Function() readHere;

  /// Checked right before it is sent, as `AuthenticatedPayloadBuffer` is.
  final bool Function()? isValid;
}

/// Commands from the main isolate, each answered by [FileSendAnswer].
final class FileSendOpen {
  const FileSendOpen(this.requestId, this.sendId, this.spec);

  final int requestId;
  final int sendId;
  final FileSendSpec spec;
}

/// Read, frame and send one frame on [channelId]: answered once it is
/// written to the socket, as frames from the main isolate are.
final class FileSendFrame {
  const FileSendFrame(
    this.requestId, {
    required this.channelId,
    required this.sendId,
    required this.transferId,
    required this.offset,
    required this.length,
    required this.sequence,
  });

  final int requestId;
  final int channelId;
  final int sendId;
  final String transferId;
  final int offset;
  final int length;
  final int sequence;
}

final class FileSendDigest {
  const FileSendDigest(this.requestId, this.sendId);

  final int requestId;
  final int sendId;
}

final class FileSendClose {
  const FileSendClose(this.requestId, this.sendId);

  final int requestId;
  final int sendId;
}

final class FileSendAnswer {
  const FileSendAnswer(
    this.requestId, {
    required this.ok,
    this.sourceFailed = false,
    this.digest,
  });

  final int requestId;
  final bool ok;

  /// The file could not be read: not the connection's fault.
  final bool sourceFailed;
  final String? digest;
}

/// What the file transfer engine needs from the transfer isolate to send.
abstract interface class OutgoingFileWorker {
  /// Whether file data to [peerId] on connection [generation] goes through
  /// the transfer isolate: both ends use `/transfer`.
  bool sendsFilesTo(String peerId, int generation);

  /// Opens the file in the transfer isolate: true once it can send frames.
  /// Takes a descriptor in [spec] over, sent on or released.
  Future<bool> openFileSend(int sendId, FileSendSpec spec);

  /// The SHA-256 of the whole file, reading what was not sent; null when
  /// it cannot.
  Future<String?> fileSendDigest(int sendId);

  Future<void> closeFileSend(int sendId);
}

/// One file being sent from the transfer isolate. Frames are read in the
/// order the main isolate asks; with [FileSendSpec.hash] it hashes them as
/// they go and reads any part it skipped, so a resent or resumed range does
/// not upset the digest.
final class FileSendSession {
  FileSendSession._(
    this.spec,
    this._file,
    this._folder,
    this._hash, {
    FileDescriptorReader? descriptor,
  }) : _descriptor = descriptor;

  static const int _hashChunk = 1024 * 1024;

  final FileSendSpec spec;

  /// One of the three: the file it reads, the descriptor it reads, or where
  /// a folder's stream is read.
  final RandomAccessFile? _file;
  final FileDescriptorReader? _descriptor;
  final _FolderStreamRead? _folder;
  final NativeStreamingSha256? _hash;
  int _hashedTo = 0;
  Uint8List _buffer = Uint8List(0);
  bool _closed = false;

  // Reads move the file's position: one at a time.
  Future<void> _tail = Future<void>.value();

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  static Future<FileSendSession> open(FileSendSpec spec) async {
    if (spec.size < 0) {
      spec.release();
      throw ArgumentError('invalid file send');
    }
    final folder = spec.folder;
    if (folder != null) {
      return FileSendSession._(spec, null, _FolderStreamRead(folder), null);
    }
    final fd = spec.descriptor;
    if (fd != null) {
      return FileSendSession._(
        spec,
        null,
        null,
        spec.hash ? NativeStreamingSha256() : null,
        descriptor: FileDescriptorReader(fd),
      );
    }
    final file = await File(spec.path).open();
    try {
      if (await file.length() < spec.size) {
        throw const FileSystemException('transfer source shrank');
      }
    } catch (_) {
      await file.close();
      rethrow;
    }
    return FileSendSession._(
      spec,
      file,
      null,
      spec.hash ? NativeStreamingSha256() : null,
    );
  }

  /// One whole `fileData` frame. The bytes are only good until the next
  /// call: the buffer is reused, and the caller encrypts them right away.
  Future<Uint8List> frame({
    required String transferId,
    required int offset,
    required int length,
    required int sequence,
  }) => _serial(() async {
    if (_closed) throw StateError('file send closed');
    if (offset < 0 || length <= 0 || offset + length > spec.size) {
      throw RangeError('frame outside the file');
    }
    final total = WhisperFrameV3.headerLength + length;
    final folder = _folder;
    final Uint8List buffer;
    if (folder != null) {
      // Comes with room for the header already.
      buffer = await folder.read(offset, length);
      if (buffer.length != total) {
        throw const FileSystemException('folder stream read came short');
      }
    } else {
      if (_buffer.length < total) _buffer = Uint8List(total);
      buffer = _buffer;
      await _read(buffer, WhisperFrameV3.headerLength, offset, length);
    }
    final payload = Uint8List.sublistView(
      buffer,
      WhisperFrameV3.headerLength,
      total,
    );
    await _hashThrough(offset, payload);
    WhisperFrameV3(
      type: WhisperFrameType.fileData,
      transferId: transferId,
      offset: offset,
      sequence: sequence,
      payload: payload,
    ).writeHeaderInto(buffer);
    return Uint8List.sublistView(buffer, 0, total);
  });

  Future<void> _read(Uint8List into, int at, int offset, int length) async {
    final descriptor = _descriptor;
    if (descriptor != null) {
      descriptor.readInto(into, at, offset, length);
      return;
    }
    final file = _file!;
    await file.setPosition(offset);
    var done = 0;
    while (done < length) {
      final read = await file.readInto(into, at + done, at + length);
      if (read <= 0) {
        throw const FileSystemException(
          'Unexpected EOF while reading transfer frame',
        );
      }
      done += read;
    }
  }

  /// Adds [payload], read from [offset], when it continues what is hashed,
  /// reading any gap before it first.
  Future<void> _hashThrough(int offset, Uint8List payload) async {
    final hash = _hash;
    if (hash == null || offset + payload.length <= _hashedTo) return;
    if (offset > _hashedTo) await _hashFile(offset);
    if (offset == _hashedTo) {
      hash.add(payload);
      _hashedTo = offset + payload.length;
    }
  }

  /// Hashes the file from where hashing got to up to [end].
  Future<void> _hashFile(int end) async {
    final hash = _hash!;
    final chunk = Uint8List(math.min(_hashChunk, end - _hashedTo));
    while (_hashedTo < end) {
      final length = math.min(chunk.length, end - _hashedTo);
      await _read(chunk, 0, _hashedTo, length);
      hash.add(Uint8List.sublistView(chunk, 0, length));
      _hashedTo += length;
    }
  }

  Future<String> digest() => _serial(() async {
    final hash = _hash;
    if (hash == null || _closed) throw StateError('file send keeps no digest');
    if (_hashedTo < spec.size) await _hashFile(spec.size);
    return hash.close();
  });

  Future<void> close() {
    // A folder read waiting on its reader would hold the close up behind it.
    _folder?.abort();
    return _serial(() async {
      if (_closed) return;
      _closed = true;
      _hash?.dispose();
      _descriptor?.close();
      await _file?.close();
    });
  }
}

/// Reads a folder's stream from the isolate that reads the folder, one
/// stretch at a time.
final class _FolderStreamRead {
  _FolderStreamRead(this._reader) {
    _replies.handler = _onReply;
  }

  final SendPort _reader;
  final RawReceivePort _replies = RawReceivePort();
  Completer<Uint8List>? _pending;
  bool _failed = false;

  static const _failure = FileSystemException('folder transfer source failed');

  Future<Uint8List> read(int offset, int length) {
    if (_failed) return Future<Uint8List>.error(_failure);
    final pending = _pending = Completer<Uint8List>();
    _reader.send(<Object?>[
      'readFor',
      _replies.sendPort,
      offset,
      length,
      WhisperFrameV3.headerLength,
    ]);
    return pending.future;
  }

  void _onReply(Object? message) {
    final pending = _pending;
    _pending = null;
    if (message is List<Object?> && message.first == 'bytes') {
      pending?.complete(
        (message[1]! as TransferableTypedData).materialize().asUint8List(),
      );
      return;
    }
    // The reader stopped: nothing more will come from it.
    _failed = true;
    pending?.completeError(_failure);
  }

  void abort() {
    if (_failed) return;
    _failed = true;
    _replies.close();
    final pending = _pending;
    _pending = null;
    pending?.completeError(_failure);
  }
}
