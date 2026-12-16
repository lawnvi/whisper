import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:whisper/helper/native_streaming_sha256.dart';
import 'package:whisper/socket/whisper_frame_v3.dart';

// A file sent over `/transfer` is read, framed and hashed in the transfer
// isolate, where its frames are encrypted: its bytes never cross from the
// main isolate. The main isolate still decides each frame (pacing, the
// window, the watchdog) and sends only where and how much. See
// docs/internals/thread-layout.md.

/// What the transfer isolate needs to send one file.
final class FileSendSpec {
  const FileSendSpec({
    required this.path,
    required this.size,
    required this.hash,
  });

  final String path;
  final int size;

  /// Whether to work out the file's SHA-256 from what it sends: the sender
  /// did not know it when it offered the file.
  final bool hash;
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
  FileSendSession._(this.spec, this._file, this._hash);

  static const int _hashChunk = 1024 * 1024;

  final FileSendSpec spec;
  final RandomAccessFile _file;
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
    if (spec.size < 0) throw ArgumentError('invalid file send');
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
    if (_buffer.length < total) _buffer = Uint8List(total);
    await _read(_buffer, WhisperFrameV3.headerLength, offset, length);
    final payload = Uint8List.sublistView(
      _buffer,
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
    ).writeHeaderInto(_buffer);
    return Uint8List.sublistView(_buffer, 0, total);
  });

  Future<void> _read(Uint8List into, int at, int offset, int length) async {
    await _file.setPosition(offset);
    var done = 0;
    while (done < length) {
      final read = await _file.readInto(into, at + done, at + length);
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

  Future<void> close() => _serial(() async {
    if (_closed) return;
    _closed = true;
    _hash?.dispose();
    await _file.close();
  });
}
