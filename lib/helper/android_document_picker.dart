import 'package:flutter/services.dart';

class AndroidDocumentFile {
  const AndroidDocumentFile({
    required this.uri,
    required this.name,
    required this.size,
    required this.mimeType,
    required this.lastModified,
  });

  final String uri;
  final String name;
  final int size;
  final String mimeType;
  final int lastModified;

  factory AndroidDocumentFile.fromMap(Map<Object?, Object?> map) {
    return AndroidDocumentFile(
      uri: map['uri'] as String? ?? '',
      name: map['name'] as String? ?? 'document',
      size: (map['size'] as num?)?.toInt() ?? -1,
      mimeType: map['mimeType'] as String? ?? '',
      lastModified: (map['lastModified'] as num?)?.toInt() ?? 0,
    );
  }
}

abstract class AndroidDocumentPickerPlatform {
  Future<List<AndroidDocumentFile>> pickFiles({bool allowMultiple = true});

  Future<Uint8List> readBytes({
    required String uri,
    required int offset,
    required int length,
  });

  Future<AndroidDocumentFile?> metadata(String uri);

  /// Opens [uri] once and hands over its descriptor with the size it has,
  /// for reading it off the main isolate; the caller closes it. Null when
  /// the document cannot be read at any offset (a pipe, a virtual
  /// document), which keeps it to [readBytes].
  Future<({int fd, int size})?> openReadDescriptor(String uri) async => null;

  Future<Uint8List> loadThumbnail({
    required String uri,
    required int width,
    required int height,
  }) async => Uint8List(0);

  Future<bool> openDocument(String uri) async => false;

  /// Opens a local file in another app; false when it couldn't be handed over.
  Future<bool> openFile(String path) async => false;

  /// Sends a file on through the system's share sheet, to another app;
  /// false when it couldn't be handed over.
  Future<bool> shareDocument(String uri) async => false;

  Future<bool> shareFile(String path) async => false;
}

class AndroidDocumentPicker implements AndroidDocumentPickerPlatform {
  AndroidDocumentPicker({
    MethodChannel channel = const MethodChannel(
      'com.vireen.whisper/android_document_picker',
    ),
  }) : _channel = channel;

  static AndroidDocumentPickerPlatform shared = AndroidDocumentPicker();

  final MethodChannel _channel;

  @override
  Future<List<AndroidDocumentFile>> pickFiles({
    bool allowMultiple = true,
  }) async {
    final result = await _channel.invokeListMethod<Object?>(
      'pickFiles',
      <String, Object?>{'allowMultiple': allowMultiple},
    );
    if (result == null) {
      return const <AndroidDocumentFile>[];
    }
    return result
        .whereType<Map<Object?, Object?>>()
        .map(AndroidDocumentFile.fromMap)
        .where((item) => item.uri.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<Uint8List> readBytes({
    required String uri,
    required int offset,
    required int length,
  }) async {
    final result = await _channel.invokeMethod<Uint8List>(
      'readBytes',
      <String, Object?>{'uri': uri, 'offset': offset, 'length': length},
    );
    return result ?? Uint8List(0);
  }

  @override
  Future<({int fd, int size})?> openReadDescriptor(String uri) async {
    final result = await _channel.invokeMapMethod<Object?, Object?>(
      'openReadDescriptor',
      <String, Object?>{'uri': uri},
    );
    final fd = (result?['fd'] as num?)?.toInt();
    final size = (result?['size'] as num?)?.toInt();
    if (fd == null || size == null) return null;
    return (fd: fd, size: size);
  }

  @override
  Future<AndroidDocumentFile?> metadata(String uri) async {
    final result = await _channel.invokeMapMethod<Object?, Object?>(
      'metadata',
      <String, Object?>{'uri': uri},
    );
    if (result == null) {
      return null;
    }
    return AndroidDocumentFile.fromMap(result);
  }

  @override
  Future<Uint8List> loadThumbnail({
    required String uri,
    required int width,
    required int height,
  }) async {
    final result = await _channel.invokeMethod<Uint8List>(
      'loadThumbnail',
      <String, Object?>{'uri': uri, 'width': width, 'height': height},
    );
    return result ?? Uint8List(0);
  }

  @override
  Future<bool> openDocument(String uri) async {
    return await _channel.invokeMethod<bool>('openDocument', <String, Object?>{
          'uri': uri,
        }) ??
        false;
  }

  @override
  Future<bool> openFile(String path) async {
    return await _channel.invokeMethod<bool>('openFile', <String, Object?>{
          'path': path,
        }) ??
        false;
  }

  @override
  Future<bool> shareDocument(String uri) async {
    return await _channel.invokeMethod<bool>('shareDocument', <String, Object?>{
          'uri': uri,
        }) ??
        false;
  }

  @override
  Future<bool> shareFile(String path) async {
    return await _channel.invokeMethod<bool>('shareFile', <String, Object?>{
          'path': path,
        }) ??
        false;
  }
}
