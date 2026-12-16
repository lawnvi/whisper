import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:whisper/helper/native_streaming_sha256.dart';
import 'package:whisper/socket/file_path_policy.dart';
import 'package:whisper/socket/file_transfer_v3.dart'
    show fileTransferV3FramePayloadSize;
import 'package:whisper/socket/transfer_folder_receive.dart';
import 'package:whisper/socket/whisper_frame_v3.dart';

export 'package:whisper/socket/transfer_folder_receive.dart'
    show FolderReceiveSpec;

// A file arriving over `/transfer` is checked, written and hashed in the
// transfer isolate, where its frames are decrypted: its bytes never cross to
// the main isolate. The main isolate opens and closes the receive and hears
// how far it got; acknowledgements, the database and what comes after the
// last byte stay there. See docs/internals/thread-layout.md.

/// What the main isolate hands the transfer isolate to receive one file.
/// The temp file is already exactly [offset] long.
final class FileReceiveSpec {
  const FileReceiveSpec({
    required this.transferId,
    required this.peerId,
    required this.generation,
    required this.root,
    required this.tempPath,
    required this.size,
    required this.offset,
    required this.maxPayload,
    required this.ackInterval,
  });

  final String transferId;
  final String peerId;
  final int generation;

  /// The download root the temp path must stay under.
  final String root;
  final String tempPath;
  final int size;
  final int offset;

  /// The chunk size agreed with the sender.
  final int maxPayload;

  /// Bytes between acknowledgements agreed with the sender.
  final int ackInterval;
}

/// Something about one receive, from the transfer isolate.
sealed class FileReceiveEvent {
  const FileReceiveEvent(this.receiveId, this.transferId, this.peerId);

  final int receiveId;
  final String transferId;
  final String peerId;
}

/// How far it has got, at most every [FileReceiveSession.progressEvery].
final class FileReceiveProgress extends FileReceiveEvent {
  const FileReceiveProgress(
    super.receiveId,
    super.transferId,
    super.peerId, {
    required this.received,
  });

  final int received;
}

/// Everything up to [durable] is on disk: acknowledge it to the sender.
final class FileReceiveDurable extends FileReceiveEvent {
  const FileReceiveDurable(
    super.receiveId,
    super.transferId,
    super.peerId, {
    required this.durable,
  });

  final int durable;
}

/// The last byte is on disk and the file closed; [sha256] is what came.
final class FileReceiveSealed extends FileReceiveEvent {
  const FileReceiveSealed(
    super.receiveId,
    super.transferId,
    super.peerId, {
    required this.sha256,
  });

  final String sha256;
}

/// A frame already acknowledged came again: say again how far it got. Only
/// a folder's route posts this; a file says [FileReceiveDurable] instead.
final class FileReceiveRepeat extends FileReceiveEvent {
  const FileReceiveRepeat(super.receiveId, super.transferId, super.peerId);
}

/// Writing or hashing failed; nothing more is taken.
final class FileReceiveFailed extends FileReceiveEvent {
  const FileReceiveFailed(
    super.receiveId,
    super.transferId,
    super.peerId, {
    required this.written,
  });

  final int written;
}

/// The sender broke the order frames must keep; nothing more is taken. The
/// main isolate closes the peer's bulk channel, as it does for such a frame
/// it handles itself.
final class FileReceiveRejected extends FileReceiveEvent {
  const FileReceiveRejected(
    super.receiveId,
    super.transferId,
    super.peerId, {
    required this.reason,
  });

  final FileReceiveVerdict reason;
}

/// Commands from the main isolate, each answered by [FileReceiveAnswer].
final class FileReceiveOpen {
  const FileReceiveOpen(this.requestId, this.receiveId, this.spec);

  final int requestId;
  final int receiveId;

  /// A [FileReceiveSpec], or a `FolderReceiveSpec` for a folder's route.
  final Object spec;
}

final class FileReceiveClose {
  const FileReceiveClose(this.requestId, this.receiveId, {required this.flush});

  final int requestId;
  final int receiveId;
  final bool flush;
}

/// A frame for an open receive that reached the main isolate some other
/// way, over `/chat` or on a channel it did not expect. Answered once its
/// bytes are written, so the frame's channel waits for the disk.
final class FileReceiveForward {
  const FileReceiveForward(this.requestId, this.receiveId, this.frame);

  final int requestId;
  final int receiveId;
  final TransferableTypedData frame;
}

final class FileReceiveAnswer {
  const FileReceiveAnswer(this.requestId, {required this.ok, this.written = 0});

  final int requestId;
  final bool ok;

  /// For a close: how much reached the file.
  final int written;
}

/// What the file transfer engine needs from the transfer isolate.
abstract interface class IncomingFileWorker {
  /// Whether file data from [peerId] on connection [generation] comes
  /// through the transfer isolate: both ends use `/transfer`. The channel
  /// itself opens only once the sender starts.
  bool receivesFilesFrom(String peerId, int generation);

  /// Opens the receive in the transfer isolate: true once it takes frames.
  Future<bool> openFileReceive(int receiveId, FileReceiveSpec spec);

  /// Routes a folder's stream from the transfer isolate to its writer;
  /// closed with [closeFileReceive].
  Future<bool> openFolderReceive(int receiveId, FolderReceiveSpec spec);

  /// Closes it and returns how much reached the file, or null without one.
  Future<int?> closeFileReceive(int receiveId, {required bool flush});

  /// Hands it a frame that reached the main isolate.
  Future<bool> forwardFileFrame(int receiveId, Uint8List frame);
}

/// What became of a frame.
enum FileReceiveVerdict {
  accepted,
  duplicate,
  flags,
  offset,
  payload,
  size,
  sequence,
}

/// The order a received stream's frames must keep, as
/// `WireInputPolicy.validateFileData` checks it on the main isolate.
final class ReceiveFrameOrder {
  ReceiveFrameOrder({
    required String transferId,
    required this.size,
    required this.maxPayload,
    required int offset,
  }) : received = offset,
       answered = offset,
       _idBytes = Uint8List.fromList(transferId.codeUnits);

  final int size;
  final int maxPayload;
  final Uint8List _idBytes;

  /// Where the next frame starts.
  int received;

  /// What has been acknowledged: a frame wholly before it is a duplicate.
  int answered;
  int sequence = 0;

  /// Whether [frame], a checked fileData frame, is for this stream.
  bool matches(Uint8List frame) {
    const at = 32;
    final id = _idBytes;
    for (var i = 0; i < id.length; i++) {
      if (frame[at + i] != id[i]) return false;
    }
    return id.length == WhisperFrameV3.transferIdFieldLength ||
        frame[at + id.length] == 0;
  }

  /// Whether [frame] is the very next one: what lets another channel take
  /// over from the one the frames came on.
  bool continues(Uint8List frame) {
    final view = ByteData.sublistView(frame);
    return view.getUint32(24) == sequence && view.getUint64(16) == received;
  }

  FileReceiveVerdict check(Uint8List frame) {
    final view = ByteData.sublistView(frame);
    final offset = view.getUint64(16);
    final length = frame.length - WhisperFrameV3.headerLength;
    if (view.getUint16(6) != 0) return FileReceiveVerdict.flags;
    if (offset < 0) return FileReceiveVerdict.offset;
    if (length <= 0 || length > fileTransferV3FramePayloadSize) {
      return FileReceiveVerdict.payload;
    }
    if (offset > size || length > size - offset) {
      return FileReceiveVerdict.size;
    }
    if (length > maxPayload) return FileReceiveVerdict.payload;
    if (view.getUint32(24) != sequence) return FileReceiveVerdict.sequence;
    if (offset < answered && offset + length <= answered) {
      return FileReceiveVerdict.duplicate;
    }
    if (offset != received) return FileReceiveVerdict.offset;
    return FileReceiveVerdict.accepted;
  }
}

/// A stream received in the transfer isolate: a file it writes itself, or a
/// folder it hands on to the isolate that writes it.
abstract interface class TransferReceive {
  String get peerId;
  int get generation;

  /// The channel its frames come on: the first that brings the next one.
  abstract int? channelId;

  bool matches(Uint8List frame);
  bool continues(Uint8List frame);

  /// Takes one fileData frame, whose header and length the channel has
  /// checked. [done] runs once its bytes are taken care of, so the channel
  /// reads on only as fast as the disk takes them.
  FileReceiveVerdict accept(Uint8List frame, void Function() done);

  /// Stops taking frames; returns how much was written.
  Future<int> close({required bool flush});
}

/// One file being received in the transfer isolate. Checks each frame as
/// `WireInputPolicy.validateFileData` does on the main isolate, writes it in
/// order without holding up the next, hashes it, and decides when to make
/// what is written durable and have it acknowledged, by [IncomingAckClock].
final class FileReceiveSession implements TransferReceive {
  FileReceiveSession._(
    this.receiveId,
    this.spec,
    this._file,
    this._hash,
    this._post,
    this._clock,
  ) : _order = ReceiveFrameOrder(
        transferId: spec.transferId,
        size: spec.size,
        maxPayload: spec.maxPayload,
        offset: spec.offset,
      ),
      _written = spec.offset;

  static const Duration progressEvery = Duration(milliseconds: 100);
  static const int _prefixChunk = 4 * 1024 * 1024;

  final int receiveId;
  final FileReceiveSpec spec;
  final RandomAccessFile _file;
  final NativeStreamingSha256 _hash;
  final void Function(FileReceiveEvent event) _post;
  final IncomingAckClock _clock;
  final ReceiveFrameOrder _order;
  final Stopwatch _sinceProgress = Stopwatch();

  @override
  String get peerId => spec.peerId;

  @override
  int get generation => spec.generation;

  @override
  int? channelId;

  int _written;
  Future<void> _tail = Future<void>.value();
  bool _closed = false;
  bool _fileClosed = false;

  /// No more frames are taken: the last one came, or one broke the order.
  bool _stopped = false;

  /// Writing failed: nothing more is written.
  bool _failed = false;

  /// Opens the temp file for appending and hashes what it already holds.
  static Future<FileReceiveSession> open(
    int receiveId,
    FileReceiveSpec spec,
    void Function(FileReceiveEvent event) post, {
    IncomingAckClock? clock,
  }) async {
    if (spec.offset < 0 ||
        spec.offset >= spec.size ||
        spec.maxPayload <= 0 ||
        spec.ackInterval <= 0) {
      throw ArgumentError('invalid file receive');
    }
    Future<File> validated() => revalidateTransferTempFile(
      root: Directory(spec.root),
      transferId: spec.transferId,
      expectedPath: spec.tempPath,
    );
    var file = await validated();
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw FileSystemException('transfer temp is not a regular file');
    }
    file = await validated();
    final writer = await file.open(mode: FileMode.writeOnlyAppend);
    final hash = NativeStreamingSha256();
    try {
      if (await writer.length() != spec.offset) {
        throw FileSystemException('transfer temp length changed');
      }
      await _hashPrefix(await validated(), spec.offset, hash);
    } catch (_) {
      hash.dispose();
      await writer.close();
      rethrow;
    }
    return FileReceiveSession._(
      receiveId,
      spec,
      writer,
      hash,
      post,
      clock ?? IncomingAckClock(),
    );
  }

  static Future<void> _hashPrefix(
    File file,
    int end,
    NativeStreamingSha256 hash,
  ) async {
    if (end == 0) return;
    final reader = await file.open();
    try {
      final buffer = Uint8List(math.min(end, _prefixChunk));
      var done = 0;
      while (done < end) {
        final read = await reader.readInto(
          buffer,
          0,
          math.min(buffer.length, end - done),
        );
        if (read <= 0) {
          throw FileSystemException('transfer temp ended early');
        }
        hash.add(Uint8List.sublistView(buffer, 0, read));
        done += read;
      }
    } finally {
      await reader.close();
    }
  }

  @override
  bool matches(Uint8List frame) => _order.matches(frame);

  @override
  bool continues(Uint8List frame) => _order.continues(frame);

  @override
  FileReceiveVerdict accept(Uint8List frame, void Function() done) {
    if (_closed || _stopped) {
      done();
      return FileReceiveVerdict.accepted;
    }
    final offset = ByteData.sublistView(frame).getUint64(16);
    final length = frame.length - WhisperFrameV3.headerLength;
    final verdict = _order.check(frame);
    if (verdict == FileReceiveVerdict.duplicate) {
      _order.sequence += 1;
      _post(
        FileReceiveDurable(
          receiveId,
          spec.transferId,
          spec.peerId,
          durable: _order.answered,
        ),
      );
      done();
      return verdict;
    }
    if (verdict != FileReceiveVerdict.accepted) {
      _stop();
      _post(
        FileReceiveRejected(
          receiveId,
          spec.transferId,
          spec.peerId,
          reason: verdict,
        ),
      );
      done();
      return verdict;
    }
    _order.sequence += 1;
    final end = offset + length;
    _order.received = end;
    try {
      _hash.add(Uint8List.sublistView(frame, WhisperFrameV3.headerLength));
    } on Object {
      _fail();
      done();
      return verdict;
    }
    _tail = _tail
        .then((_) async {
          if (_failed || _fileClosed) return;
          try {
            // From the frame itself, past its header: no copy of the bytes.
            await _file.writeFrom(frame, WhisperFrameV3.headerLength);
            _written = end;
          } on Object {
            _fail();
          }
        })
        .whenComplete(done);
    if (end >= spec.size) {
      _seal();
      return verdict;
    }
    if (!_sinceProgress.isRunning || _sinceProgress.elapsed >= progressEvery) {
      _sinceProgress
        ..reset()
        ..start();
      _post(
        FileReceiveProgress(
          receiveId,
          spec.transferId,
          spec.peerId,
          received: end,
        ),
      );
    }
    if (_clock.due(
      spec.transferId,
      received: end,
      answered: _order.answered,
      interval: spec.ackInterval,
    )) {
      _offer(end);
    } else {
      _clock.remind(spec.transferId, _offerLate);
    }
    return verdict;
  }

  /// Makes everything up to [offset] durable, then has it acknowledged.
  void _offer(int offset) {
    _order.answered = offset;
    _clock.answered(spec.transferId);
    _tail = _tail.then((_) async {
      if (_failed || _fileClosed) return;
      try {
        await _file.flush();
      } on Object {
        _fail();
        return;
      }
      _post(
        FileReceiveDurable(
          receiveId,
          spec.transferId,
          spec.peerId,
          durable: offset,
        ),
      );
    });
  }

  /// No frame came for a moment after some still unanswered: the sender may
  /// be waiting for this answer before it sends more.
  void _offerLate() {
    if (_closed || _stopped) return;
    final received = _order.received;
    if (received <= _order.answered || received >= spec.size) return;
    _offer(received);
  }

  void _seal() {
    _stopped = true;
    _clock.forget(spec.transferId);
    _tail = _tail.then((_) async {
      if (_failed || _fileClosed || _written != spec.size) return;
      try {
        await _file.flush();
        await _closeFile();
        final digest = _hash.close();
        _post(
          FileReceiveSealed(
            receiveId,
            spec.transferId,
            spec.peerId,
            sha256: digest,
          ),
        );
      } on Object {
        _fail();
      }
    });
  }

  void _stop() {
    _stopped = true;
    _clock.forget(spec.transferId);
  }

  void _fail() {
    if (_failed) return;
    _failed = true;
    _stop();
    _post(
      FileReceiveFailed(
        receiveId,
        spec.transferId,
        spec.peerId,
        written: _written,
      ),
    );
  }

  Future<void> _closeFile() async {
    if (_fileClosed) return;
    _fileClosed = true;
    await _file.close();
  }

  /// Waits for the writes already taken, optionally makes them durable,
  /// closes the file and returns how much reached it.
  @override
  Future<int> close({required bool flush}) async {
    _closed = true;
    _clock.forget(spec.transferId);
    await _tail;
    if (!_fileClosed) {
      try {
        if (flush) await _file.flush();
      } on Object {
        // Reported by the write that failed, or nothing to make durable.
      } finally {
        try {
          await _closeFile();
        } on Object {
          // The handle is gone either way.
        }
      }
    }
    _hash.dispose();
    return _written;
  }
}

/// When a receiver says how far it has got. By bytes alone (the interval
/// agreed with the sender, 32 MiB between computers) a slow link goes a long
/// time without a word, and the sender takes the silence for a peer that is
/// gone and disconnects. So while data keeps coming it also answers once
/// [every], which lets the sender see how fast the link really is.
final class IncomingAckClock {
  IncomingAckClock({
    this.every = const Duration(seconds: 1),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// A pause in what comes this long means the sender is waiting.
  static const idle = Duration(milliseconds: 20);

  /// The first answer comes once this much is in, without waiting a
  /// second: it tells the sender how fast the link is before it sends more.
  static const firstAfter = 128 * 1024;

  final Duration every;
  final DateTime Function() _now;
  final Map<String, DateTime> _since = <String, DateTime>{};
  final Set<String> _answeredOnce = <String>{};

  /// Whether [received] bytes, against [answered] when it last said so,
  /// call for an answer now.
  bool due(
    String transferId, {
    required int received,
    required int answered,
    required int interval,
  }) {
    if (received <= answered) return false;
    if (received - answered >= interval) return true;
    if (!_answeredOnce.contains(transferId) &&
        received - answered >= firstAfter) {
      return true;
    }
    final since = _since.putIfAbsent(transferId, _now);
    return _now().difference(since) >= every;
  }

  final Map<String, Timer> _reminders = <String, Timer>{};

  /// Calls [answer] once no frame has come for [idle], unless one goes
  /// first. The sender stops and waits for an answer whenever it has as much
  /// on its way as it allows itself; answering then, rather than a second
  /// later, is what lets it open up quickly on a fast link.
  void remind(String transferId, void Function() answer) {
    _reminders.remove(transferId)?.cancel();
    _reminders[transferId] = Timer(idle, () {
      _reminders.remove(transferId);
      answer();
    });
  }

  void answered(String transferId) {
    _since[transferId] = _now();
    _answeredOnce.add(transferId);
    _reminders.remove(transferId)?.cancel();
  }

  void forget(String transferId) {
    _since.remove(transferId);
    _answeredOnce.remove(transferId);
    _reminders.remove(transferId)?.cancel();
  }
}
