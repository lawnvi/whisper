import 'dart:collection';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:whisper/socket/transfer_file_receive.dart';
import 'package:whisper/socket/whisper_frame_v3.dart';

// A folder arriving over `/transfer` goes from the transfer isolate, where
// its frames are decrypted, straight to the isolate that writes the folder
// (`folder_receive_session.dart`): its bytes never cross the main isolate.
// The writer keeps reporting progress, checkpoints and the end to the main
// isolate, which acknowledges them as before. The writer works with blocking
// file calls, which is why it keeps its own isolate rather than running in
// the transfer isolate, where they would hold up every other channel.

/// What the main isolate hands the transfer isolate to route one folder.
final class FolderReceiveSpec {
  const FolderReceiveSpec({
    required this.transferId,
    required this.peerId,
    required this.generation,
    required this.size,
    required this.offset,
    required this.maxPayload,
    required this.writer,
  });

  final String transferId;
  final String peerId;
  final int generation;
  final int size;
  final int offset;

  /// The chunk size agreed with the sender.
  final int maxPayload;

  /// Where the folder's writer takes its stream.
  final SendPort writer;
}

/// One folder's stream, checked in the transfer isolate and handed on to
/// its writer. A frame's channel reads on once the writer has taken it, so
/// the network goes only as fast as the disk.
final class FolderReceiveRoute implements TransferReceive {
  FolderReceiveRoute._(this.receiveId, this.spec, this._post)
    : _order = ReceiveFrameOrder(
        transferId: spec.transferId,
        size: spec.size,
        maxPayload: spec.maxPayload,
        offset: spec.offset,
      ) {
    _replies.handler = _onReply;
    spec.writer.send(<Object?>['feeder', _replies.sendPort]);
  }

  /// Takes the folder's stream from [spec.offset]; the writer answers here
  /// from now on instead of on the main isolate.
  factory FolderReceiveRoute.open(
    int receiveId,
    FolderReceiveSpec spec,
    void Function(FileReceiveEvent event) post,
  ) {
    if (spec.offset < 0 || spec.offset >= spec.size || spec.maxPayload <= 0) {
      throw ArgumentError('invalid folder receive');
    }
    return FolderReceiveRoute._(receiveId, spec, post);
  }

  final int receiveId;
  final FolderReceiveSpec spec;
  final void Function(FileReceiveEvent event) _post;
  final ReceiveFrameOrder _order;
  final RawReceivePort _replies = RawReceivePort();
  final Stopwatch _sinceProgress = Stopwatch();

  /// What the writer has not taken yet, in the order it was sent.
  final Queue<({int bytes, void Function() done})> _pending =
      Queue<({int bytes, void Function() done})>();
  int _taken = 0;
  bool _stopped = false;
  bool _closed = false;

  @override
  String get peerId => spec.peerId;

  @override
  int get generation => spec.generation;

  @override
  int? channelId;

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
    final verdict = _order.check(frame);
    if (verdict == FileReceiveVerdict.duplicate) {
      _order.sequence += 1;
      _post(FileReceiveRepeat(receiveId, spec.transferId, spec.peerId));
      done();
      return verdict;
    }
    if (verdict != FileReceiveVerdict.accepted) {
      _stopped = true;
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
    final payload = Uint8List.sublistView(frame, WhisperFrameV3.headerLength);
    final end = _order.received + payload.length;
    _order.received = end;
    _pending.add((bytes: payload.length, done: done));
    spec.writer.send(<Object?>[
      'data',
      TransferableTypedData.fromList(<TypedData>[payload]),
    ]);
    if (end >= spec.size ||
        !_sinceProgress.isRunning ||
        _sinceProgress.elapsed >= FileReceiveSession.progressEvery) {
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
    return verdict;
  }

  void _onReply(Object? message) {
    if (message is! List<Object?> || message.isEmpty) return;
    switch (message.first) {
      case 'consumed':
        _release(message[1]! as int);
      case 'durable':
        final durable = message[1]! as int;
        if (durable > _order.answered) _order.answered = durable;
      case 'stopped':
        // The writer failed or was closed; the main isolate hears why.
        _stopped = true;
        _releaseAll();
    }
  }

  /// The writer has taken [bytes] more of the stream, whole frames at a
  /// time.
  void _release(int bytes) {
    _taken += bytes;
    while (_pending.isNotEmpty && _pending.first.bytes <= _taken) {
      final item = _pending.removeFirst();
      _taken -= item.bytes;
      item.done();
    }
  }

  void _releaseAll() {
    _taken = 0;
    while (_pending.isNotEmpty) {
      _pending.removeFirst().done();
    }
  }

  /// Hands the stream back to the main isolate and lets the channel read
  /// on. What the writer already has, it still writes.
  @override
  Future<int> close({required bool flush}) async {
    if (!_closed) {
      _closed = true;
      spec.writer.send(const <Object?>['feeder', null]);
      _replies.close();
      _releaseAll();
    }
    return _order.received;
  }
}
