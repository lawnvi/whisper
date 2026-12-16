import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Reads a file descriptor the platform handed over, at any offset, and
/// closes it: an Android document opened once for a transfer, which the
/// transfer isolate reads without going back to the main isolate for every
/// stretch of it. Whoever holds the reader owns the descriptor.
///
/// Reads block, but are not leaf calls: while the isolate's thread waits on
/// the disk, garbage collection goes on for the other isolates, the main one
/// among them.
final class FileDescriptorReader {
  FileDescriptorReader(this.fd);

  static const int _scratchBytes = 256 * 1024;

  final int fd;
  Pointer<Uint8> _scratch = nullptr;
  bool _closed = false;

  /// Reads exactly [length] bytes from [offset] into [into] at [at].
  void readInto(Uint8List into, int at, int offset, int length) {
    if (_closed) throw StateError('descriptor closed');
    if (_scratch == nullptr) _scratch = malloc<Uint8>(_scratchBytes);
    var done = 0;
    while (done < length) {
      final want = math.min(_scratchBytes, length - done);
      final read = _libc.pread(fd, _scratch, want, offset + done);
      if (read < 0) {
        throw const FileSystemException('transfer source read failed');
      }
      if (read == 0) {
        throw const FileSystemException(
          'Unexpected EOF while reading transfer frame',
        );
      }
      into.setRange(at + done, at + done + read, _scratch.asTypedList(read));
      done += read;
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    if (_scratch != nullptr) {
      malloc.free(_scratch);
      _scratch = nullptr;
    }
    closeFileDescriptor(fd);
  }
}

/// Closes a descriptor that was handed over but never reached a reader.
void closeFileDescriptor(int fd) => _libc.close(fd);

final _Libc _libc = _Libc();

final class _Libc {
  _Libc() : _library = _open() {
    pread = _library
        .lookupFunction<
          IntPtr Function(Int32, Pointer<Uint8>, Size, Int64),
          int Function(int, Pointer<Uint8>, int, int)
        >(Platform.isAndroid ? 'pread64' : 'pread');
    close = _library.lookupFunction<Int32 Function(Int32), int Function(int)>(
      'close',
    );
  }

  final DynamicLibrary _library;
  late final int Function(int fd, Pointer<Uint8> buffer, int count, int offset)
  pread;
  late final int Function(int fd) close;

  static DynamicLibrary _open() => Platform.isAndroid
      ? DynamicLibrary.open('libc.so')
      : DynamicLibrary.process();
}
