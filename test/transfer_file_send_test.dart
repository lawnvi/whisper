import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:whisper/socket/transfer_file_send.dart';
import 'package:whisper/socket/whisper_frame_v3.dart';

// The transfer isolate reads the frames of a file it sends and works out
// the file's SHA-256 as it goes; the receiver checks the file against it.
// A resumed send starts part way and resends what was not answered: the
// digest must still be the whole file's, and every frame its own bytes.

const _transferId = '71234567-89ab-4cde-8fab-0123456789ab';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('whisper_file_send_');
  });

  tearDown(() => dir.delete(recursive: true));

  test('a resumed send with resends frames the right bytes and hashes the '
      'whole file', () async {
    final bytes = Uint8List.fromList(
      List<int>.generate(300 * 1024, (i) => (i * 31 + 7) & 255),
    );
    final file = File('${dir.path}/source.bin')..writeAsBytesSync(bytes);
    final session = await FileSendSession.open(
      FileSendSpec(path: file.path, size: bytes.length, hash: true),
    );
    addTearDown(session.close);

    // Resumed at 128 KiB, a frame resent from before it, then the rest.
    for (final (offset, length, sequence) in [
      (128 * 1024, 64 * 1024, 0),
      (0, 64 * 1024, 1),
      (192 * 1024, 64 * 1024, 2),
      (192 * 1024, 64 * 1024, 3),
      (256 * 1024, 44 * 1024, 4),
    ]) {
      final frame = WhisperFrameV3.decode(
        Uint8List.fromList(
          await session.frame(
            transferId: _transferId,
            offset: offset,
            length: length,
            sequence: sequence,
          ),
        ),
      );
      expect(frame.type, WhisperFrameType.fileData);
      expect(frame.transferId, _transferId);
      expect((frame.offset, frame.sequence), (offset, sequence));
      expect(frame.payload, bytes.sublist(offset, offset + length));
    }
    expect(await session.digest(), crypto.sha256.convert(bytes).toString());
  });

  test(
    'a source that shrank fails the frame instead of sending short',
    () async {
      final file = File('${dir.path}/source.bin')
        ..writeAsBytesSync(Uint8List(64 * 1024));
      final session = await FileSendSession.open(
        FileSendSpec(path: file.path, size: 64 * 1024, hash: true),
      );
      addTearDown(session.close);
      file.writeAsBytesSync(Uint8List(16 * 1024));
      await expectLater(
        session.frame(
          transferId: _transferId,
          offset: 32 * 1024,
          length: 32 * 1024,
          sequence: 0,
        ),
        throwsA(isA<FileSystemException>()),
      );
    },
  );
}
