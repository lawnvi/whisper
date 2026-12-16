import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:whisper/socket/file_path_policy.dart';
import 'package:whisper/socket/transfer_file_receive.dart';
import 'package:whisper/socket/whisper_frame_v3.dart';

// A file received in the transfer isolate is checked, written and hashed
// there with no one else looking: these hold it to the order the sender must
// keep, a resume from what is already on disk, and a digest of all of it.

const _transferId = '71234567-89ab-4cde-8fab-0123456789ab';
const _chunk = 64 * 1024;

void main() {
  late Directory root;
  late File temp;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('whisper_file_receive_');
    await Directory('${root.path}/.whisper/transfers').create(recursive: true);
    temp = File(await safeTransferTempPath(root, _transferId));
  });

  tearDown(() => root.delete(recursive: true));

  Uint8List bytes(int length, int seed) => Uint8List.fromList(
    List<int>.generate(length, (i) => (i * 7 + seed) & 255),
  );

  Uint8List frame(
    int offset,
    int sequence,
    Uint8List payload, {
    int flags = 0,
  }) => WhisperFrameV3(
    type: WhisperFrameType.fileData,
    transferId: _transferId,
    offset: offset,
    sequence: sequence,
    flags: flags,
    payload: payload,
  ).encode();

  Future<(FileReceiveSession, List<FileReceiveEvent>)> open({
    required int offset,
    required int size,
  }) async {
    final events = <FileReceiveEvent>[];
    final session = await FileReceiveSession.open(
      1,
      FileReceiveSpec(
        transferId: _transferId,
        peerId: 'peer',
        generation: 1,
        root: root.path,
        tempPath: temp.path,
        size: size,
        offset: offset,
        maxPayload: _chunk,
        ackInterval: 2 * _chunk,
      ),
      events.add,
    );
    return (session, events);
  }

  Future<void> settle(List<FileReceiveEvent> events) async {
    for (var i = 0; i < 100; i++) {
      if (events.any((e) => e is FileReceiveSealed || e is FileReceiveFailed)) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  test(
    'a resumed file is written after what was on disk and hashed whole',
    () async {
      final prefix = bytes(100 * 1024, 1);
      await temp.writeAsBytes(prefix, flush: true);
      final parts = [bytes(_chunk, 2), bytes(_chunk, 3), bytes(1000, 4)];
      final size = prefix.length + parts.fold<int>(0, (n, b) => n + b.length);
      final (session, events) = await open(offset: prefix.length, size: size);

      var offset = prefix.length;
      var sequence = 0;
      void send(Uint8List payload) {
        expect(
          session.accept(frame(offset, sequence, payload), () {}),
          FileReceiveVerdict.accepted,
        );
        offset += payload.length;
        sequence += 1;
      }

      send(parts[0]);
      // A frame resent from before the resume point is answered with where
      // the file stands and not written again.
      expect(
        session.accept(frame(0, sequence, bytes(_chunk, 9)), () {}),
        FileReceiveVerdict.duplicate,
      );
      sequence += 1;
      expect(
        events.whereType<FileReceiveDurable>().map((e) => e.durable),
        contains(prefix.length),
      );
      send(parts[1]);
      send(parts[2]);
      await settle(events);

      final whole = [...prefix, ...parts.expand((b) => b)];
      expect(await temp.readAsBytes(), whole);
      final sealed = events.whereType<FileReceiveSealed>().single;
      expect(sealed.sha256, crypto.sha256.convert(whole).toString());
      expect(await session.close(flush: false), size);
    },
  );

  test(
    'a frame out of the sender\'s order stops the file where it was',
    () async {
      final good = bytes(_chunk, 5);
      final cases = <String, (Uint8List, FileReceiveVerdict)>{
        'skipped sequence': (
          frame(_chunk, 2, good),
          FileReceiveVerdict.sequence,
        ),
        'gap in offsets': (
          frame(2 * _chunk, 1, good),
          FileReceiveVerdict.offset,
        ),
        'flags set': (
          frame(_chunk, 1, good, flags: 1),
          FileReceiveVerdict.flags,
        ),
        'over the agreed chunk': (
          frame(_chunk, 1, bytes(_chunk + 1, 6)),
          FileReceiveVerdict.payload,
        ),
        'past the end': (
          frame(_chunk, 1, bytes(_chunk, 7)),
          FileReceiveVerdict.size,
        ),
      };
      for (final MapEntry(key: name, value: (bad, verdict)) in cases.entries) {
        await temp.writeAsBytes(const <int>[], flush: true);
        final size = name == 'past the end' ? _chunk + 10 : 4 * _chunk;
        final (session, events) = await open(offset: 0, size: size);
        expect(
          session.accept(frame(0, 0, good), () {}),
          FileReceiveVerdict.accepted,
        );
        expect(session.accept(bad, () {}), verdict, reason: name);
        // Nothing after it is taken, even a frame that would have fitted.
        session.accept(frame(_chunk, 1, good), () {});
        expect(await session.close(flush: true), _chunk, reason: name);
        expect(await temp.length(), _chunk, reason: name);
        expect(
          events.whereType<FileReceiveRejected>().single.reason,
          verdict,
          reason: name,
        );
        expect(events.whereType<FileReceiveSealed>(), isEmpty, reason: name);
      }
    },
  );
}
