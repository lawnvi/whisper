part of 'file_transfer_engine.dart';

/// Files and folders sent over `/transfer` are read, framed and hashed in
/// the transfer isolate (`transfer_file_send.dart`); a folder's stream comes
/// to it from the isolate that reads the folder. This isolate still decides
/// every frame, as for any other file; it only stops touching the bytes.
extension _WorkerSends on FileTransferEngine {
  /// The transfer isolate's id for [transfer]'s file, opened there the first
  /// time it is asked for. Null leaves the file to this isolate, as before;
  /// that is decided once for the transfer.
  Future<int?> _workerSendFor(
    FileTransferData transfer,
    FileTransferSource source,
    TransferConnectionBinding connection,
  ) async {
    final known = _workerSends[transfer.transferId];
    if (known != null) return known == 0 ? null : known;
    final worker = _outgoingFileWorker;
    final readable = switch (source) {
      PathFileTransferSource() =>
        !_isFolderTransfer(transfer) &&
            transfer.checksumAlgorithm == fileTransferV3ChecksumAlgorithm,
      // A folder's checksum is its manifest's, known before it is sent.
      FolderTransferSource() => transfer.checksumValue.isNotEmpty,
      AndroidContentUriTransferSource() =>
        transfer.checksumAlgorithm == fileTransferV3ChecksumAlgorithm,
      _ => false,
    };
    if (worker == null ||
        !readable ||
        !worker.sendsFilesTo(connection.peerId, connection.generation)) {
      _workerSends[transfer.transferId] = 0;
      return null;
    }
    final spec = await _workerSendSpec(transfer, source);
    if (spec == null) {
      _workerSends[transfer.transferId] = 0;
      return null;
    }
    final id = ++_lastWorkerSendId;
    final opened = await worker.openFileSend(id, spec);
    _workerSends[transfer.transferId] = opened ? id : 0;
    return opened ? id : null;
  }

  /// How the transfer isolate gets at [source]; null when it cannot.
  Future<FileSendSpec?> _workerSendSpec(
    FileTransferData transfer,
    FileTransferSource source,
  ) async {
    final hash = transfer.checksumValue.isEmpty;
    switch (source) {
      case FolderTransferSource():
        return FileSendSpec.folder(
          reader: await source.readerPort(),
          size: transfer.size,
        );
      case AndroidContentUriTransferSource():
        // Opened once here, where the platform can be asked; read there.
        final fd = await source.openDescriptor();
        if (fd == null) return null;
        return FileSendSpec.descriptor(
          descriptor: fd,
          size: transfer.size,
          hash: hash,
        );
      case PathFileTransferSource():
        return FileSendSpec(
          path: source.file.path,
          size: transfer.size,
          hash: hash,
        );
      default:
        return null;
    }
  }

  Future<void> _closeWorkerSend(String transferId) async {
    final id = _workerSends.remove(transferId);
    if (id == null || id == 0) return;
    await _outgoingFileWorker?.closeFileSend(id);
  }

  /// The file's SHA-256 from the transfer isolate, when it sends the file.
  /// Null when it does not.
  Future<String?> _workerSendDigest(String transferId) async {
    final id = _workerSends[transferId];
    if (id == null || id == 0) return null;
    return await _outgoingFileWorker?.fileSendDigest(id) ?? '';
  }

  WorkerFileFrame _workerFrame(
    int sendId,
    FileTransferData transfer,
    FileTransferSource source, {
    required int offset,
    required int length,
    required int sequence,
    required bool Function() isValid,
  }) => WorkerFileFrame(
    sendId: sendId,
    transferId: transfer.transferId,
    offset: offset,
    length: length,
    sequence: sequence,
    isValid: isValid,
    readHere: () => _readFrameHere(
      source,
      transferId: transfer.transferId,
      offset: offset,
      length: length,
      sequence: sequence,
      isValid: isValid,
    ),
  );

  /// One frame read and framed here, for when it cannot go through the
  /// transfer isolate; the isolate hashes what it skipped by itself.
  Future<Object> _readFrameHere(
    FileTransferSource source, {
    required String transferId,
    required int offset,
    required int length,
    required int sequence,
    required bool Function() isValid,
  }) async {
    final buffer = AuthenticatedPayloadBuffer.allocate(
      WhisperFrameV3.headerLength + length,
      isValid: isValid,
    );
    final payload = Uint8List.sublistView(
      buffer.payload,
      WhisperFrameV3.headerLength,
    );
    final read = await readTransferSourceRangeInto(
      source,
      payload,
      destinationOffset: 0,
      sourceOffset: offset,
      length: length,
    );
    if (read != length) {
      throw const FileSystemException(
        'Unexpected EOF while reading transfer frame',
      );
    }
    WhisperFrameV3(
      type: WhisperFrameType.fileData,
      transferId: transferId,
      offset: offset,
      sequence: sequence,
      payload: payload,
    ).writeHeaderInto(buffer.payload);
    return buffer;
  }
}
