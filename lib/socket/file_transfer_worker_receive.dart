part of 'file_transfer_engine.dart';

/// A file received in the transfer isolate (`transfer_file_receive.dart`).
typedef _WorkerReceive = ({int id, String peerId});

/// Files whose data arrives in the transfer isolate are written and hashed
/// there. Here they are opened when the receive is made ready, closed
/// wherever this isolate would close its own file, and acknowledged and
/// sealed from what the transfer isolate reports, under the same operation
/// lock as everything else that happens to the transfer.
extension _WorkerReceives on FileTransferEngine {
  /// Opens [transfer] in the transfer isolate from [offset], when its data
  /// comes there. False leaves it to this isolate, as before.
  Future<bool> _openWorkerReceive(
    FileTransferData transfer, {
    required FileTransferV3FlowParameters flow,
    required int offset,
    required TransferConnectionBinding? connection,
  }) async {
    final worker = _incomingFileWorker;
    final binding = connection ?? _currentConnectionBinding(transfer.peerUid);
    if (worker == null ||
        binding == null ||
        binding.peerId != transfer.peerUid ||
        transfer.checksumAlgorithm != 'sha256' ||
        offset >= transfer.size ||
        !worker.receivesFilesFrom(transfer.peerUid, binding.generation)) {
      return false;
    }
    final id = ++_lastWorkerReceiveId;
    final root = await _downloadDirectory();
    final opened = await worker.openFileReceive(
      id,
      FileReceiveSpec(
        transferId: transfer.transferId,
        peerId: transfer.peerUid,
        generation: binding.generation,
        root: root.path,
        tempPath: transfer.tempPath,
        size: transfer.size,
        offset: offset,
        maxPayload: flow.chunkSize,
        ackInterval: flow.ackIntervalSize,
      ),
    );
    if (!opened) return false;
    _workerReceives[transfer.transferId] = (id: id, peerId: transfer.peerUid);
    return true;
  }

  /// Routes [transfer]'s folder stream from [offset] straight from the
  /// transfer isolate to [session]'s writer, when its data comes there.
  /// False leaves it to come through this isolate, as before.
  Future<bool> _openWorkerFolderReceive(
    FileTransferData transfer, {
    required FileTransferV3FlowParameters flow,
    required int offset,
    required TransferConnectionBinding? connection,
    required FolderReceiveSession session,
  }) async {
    final worker = _incomingFileWorker;
    final binding = connection ?? _currentConnectionBinding(transfer.peerUid);
    if (worker == null ||
        binding == null ||
        binding.peerId != transfer.peerUid ||
        offset >= transfer.size ||
        !worker.receivesFilesFrom(transfer.peerUid, binding.generation)) {
      return false;
    }
    final id = ++_lastWorkerReceiveId;
    final opened = await worker.openFolderReceive(
      id,
      FolderReceiveSpec(
        transferId: transfer.transferId,
        peerId: transfer.peerUid,
        generation: binding.generation,
        size: transfer.size,
        offset: offset,
        maxPayload: flow.chunkSize,
        writer: session.writer,
      ),
    );
    if (!opened) return false;
    _workerReceives[transfer.transferId] = (id: id, peerId: transfer.peerUid);
    // Closed while it was being opened: its route goes with it.
    if (!identical(_incomingFolders[transfer.transferId]?.session, session)) {
      await _closeWorkerReceive(transfer.transferId, flush: false);
      return false;
    }
    return true;
  }

  Future<void> _closeWorkerReceive(
    String transferId, {
    required bool flush,
  }) async {
    final receive = _workerReceives.remove(transferId);
    if (receive == null) return;
    await _incomingFileWorker?.closeFileReceive(receive.id, flush: flush);
  }

  /// A frame for a file received in the transfer isolate that reached this
  /// one, over `/chat` or a channel the isolate did not expect: the isolate
  /// checks and writes it like the rest. True when the file is received
  /// there.
  Future<bool> _forwardToWorkerReceive(
    WhisperFrameV3 frame,
    String authenticatedPeerId,
  ) async {
    final receive = _workerReceives[frame.transferId];
    final worker = _incomingFileWorker;
    if (receive == null || worker == null) return false;
    if (receive.peerId != authenticatedPeerId) {
      throw const WireInputRejected(WireInputReason.transferPeerMismatch);
    }
    await worker.forwardFileFrame(receive.id, frame.encode());
    return true;
  }

  void _onWorkerReceiveEvent(FileReceiveEvent event) {
    final transferId = event.transferId;
    if (_workerReceives[transferId]?.id != event.receiveId) return;
    final transfer = _receivingTransfers[transferId];
    if (transfer == null) return;
    switch (event) {
      case FileReceiveProgress(:final received):
        _receivingTransferOffsets[transferId] = received;
        // A folder's writer reports what the screen shows.
        if (_incomingFolders.containsKey(transferId)) return;
        _dispatchTransferProgress(
          transfer,
          committedBytes: received,
          state: FileTransferState.transferring,
        );
      case FileReceiveDurable(:final durable):
        _onWorkerReceive(
          event,
          () => _acknowledgeWorkerReceive(event.receiveId, transferId, durable),
        );
      case FileReceiveSealed(:final sha256):
        _receivingTransferOffsets[transferId] = transfer.size;
        _dispatchTransferProgress(
          transfer,
          committedBytes: transfer.size,
          state: FileTransferState.verifying,
        );
        _onWorkerReceive(
          event,
          () => _sealWorkerReceive(event.receiveId, transferId, sha256),
        );
      case FileReceiveFailed(:final written):
        _receivingTransferOffsets[transferId] = written;
        _onWorkerReceive(event, () async {
          if (_workerReceives[transferId]?.id != event.receiveId) return;
          await _handleIncomingFileTransferV3Error(
            transferId,
            const FileSystemException('transfer write failed'),
          );
        });
      case FileReceiveRepeat():
        // As for a duplicate frame handled here.
        _onWorkerReceive(event, () async {
          if (_workerReceives[transferId]?.id != event.receiveId) return;
          final current = _receivingTransfers[transferId];
          if (current == null || isTerminalFileTransferState(current.state)) {
            return;
          }
          await _sendFileTransferV3Ack(current, current.committedBytes);
        });
      case FileReceiveRejected():
        // The host closes the peer's bulk channel, as for a frame rejected
        // here; what happens to the transfer follows from that.
        break;
    }
  }

  void _onWorkerReceive(
    FileReceiveEvent event,
    Future<void> Function() operation,
  ) {
    final connection = _currentConnectionBinding(event.peerId);
    if (connection == null) return;
    unawaited(
      _runTransferOperation(
        event.transferId,
        connection: connection,
        operation: operation,
      ).catchError((Object _) {}),
    );
  }

  Future<void> _acknowledgeWorkerReceive(
    int receiveId,
    String transferId,
    int durable,
  ) async {
    if (_workerReceives[transferId]?.id != receiveId) return;
    final current = _receivingTransfers[transferId];
    if (current == null || isTerminalFileTransferState(current.state)) return;
    final updated = await _updateTransfer(
      transferId,
      state: FileTransferState.transferring,
      committedBytes: durable,
      lastError: '',
    );
    if (updated == null) return;
    _receivingTransfers[transferId] = updated;
    await _sendFileTransferV3Ack(updated, durable);
  }

  /// The last byte is on disk: as the last frame does when it is received
  /// here.
  Future<void> _sealWorkerReceive(
    int receiveId,
    String transferId,
    String sha256,
  ) async {
    if (_workerReceives[transferId]?.id != receiveId) return;
    final transfer = _receivingTransfers[transferId];
    if (transfer == null || isTerminalFileTransferState(transfer.state)) {
      return;
    }
    try {
      final tempFile = await _validatedIncomingTempFile(transfer);
      await _sealIncomingFileTransferV3(
        transfer,
        tempFile,
        streamingSha256: sha256,
      );
      final updated = await _updateTransfer(
        transferId,
        state: FileTransferState.verifying,
        committedBytes: transfer.size,
        lastError: '',
      );
      if (updated == null) return;
      await _sendFileTransferV3Ack(updated, transfer.size);
      if (updated.checksumValue.isNotEmpty) {
        await _finalizeIncomingFileTransferV3(updated);
      }
    } catch (error) {
      await _handleIncomingFileTransferV3Error(transferId, error);
    }
  }
}
