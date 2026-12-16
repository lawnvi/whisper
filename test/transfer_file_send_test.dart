import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whisper/socket/transfer_file_send.dart';
import 'package:whisper/socket/whisper_frame_v3.dart';

// The transfer isolate reads the frames of a file it sends and works out
// the file's SHA-256 as it goes; the receiver checks the file against it.
// A resumed send starts part way and resends what was not answered: the
// digest must still be the whole file's, and every frame its own bytes.
// The same holds for a file read through a descriptor the platform handed
// over (an Android `content://` document), which is read with pread.

const _transferId = '71234567-89ab-4cde-8fab-0123456789ab';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('whisper_file_send_');
  });

  tearDown(() => dir.delete(recursive: true));

  for (final viaDescriptor in [false, true]) {
    test('a resumed send with resends frames the right bytes and hashes the '
        'whole file${viaDescriptor ? ', through a descriptor' : ''}', () async {
      final bytes = Uint8List.fromList(
        // Never repeats at frame offsets, so a frame read from the wrong
        // place shows.
        List<int>.generate(300 * 1024, (i) => (i * 2654435761) >> 13 & 255),
      );
      final file = File('${dir.path}/source.bin')..writeAsBytesSync(bytes);
      final session = await FileSendSession.open(
        viaDescriptor
            ? FileSendSpec.descriptor(
                descriptor: _openReadOnly(file.path),
                size: bytes.length,
                hash: true,
              )
            : FileSendSpec(path: file.path, size: bytes.length, hash: true),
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
  }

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

/// What the platform hands over on Android, a descriptor open for reading.
int _openReadOnly(String path) {
  final open = DynamicLibrary.process()
      .lookupFunction<
        Int32 Function(Pointer<Utf8>, Int32),
        int Function(Pointer<Utf8>, int)
      >('open');
  final name = path.toNativeUtf8();
  try {
    final fd = open(name, 0);
    if (fd < 0) throw FileSystemException('open failed', path);
    return fd;
  } finally {
    malloc.free(name);
  }
}
