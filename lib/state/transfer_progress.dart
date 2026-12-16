import 'package:flutter/foundation.dart';
import 'package:whisper/model/file_transfer.dart';

/// Where each transfer stands, for the widgets that show how far it got.
///
/// Reports come a few times a second. A page hears about a transfer through
/// `ISocketEvent.onTransferUpdated` and rebuilds only when [changesShape]
/// says more than its bytes moved; a bar, a ring or a percentage listens
/// here instead, so a report redraws that widget and not the page around it
/// (docs/internals/thread-layout.md).
final class TransferProgress {
  TransferProgress._();

  static final shared = TransferProgress._();

  /// Transfers kept after they ended, for a card scrolled back into view.
  static const _keptEnded = 64;

  final Map<String, _Snapshots> _byTransfer = {};
  final Map<String, _Snapshots> _byPeer = {};
  final Map<String, _Percent> _percent = {};
  final List<String> _ended = [];

  /// The latest report of [transferId], or null before the first.
  ValueListenable<TransferSnapshot?> of(String transferId) =>
      _byTransfer.putIfAbsent(transferId, _Snapshots.new);

  /// The latest report of any transfer with [peerUid].
  ValueListenable<TransferSnapshot?> ofPeer(String peerUid) =>
      _byPeer.putIfAbsent(peerUid, _Snapshots.new);

  /// How many whole percent of [transferId] are done, changing only when
  /// that number does: for text that need not move with every report.
  ValueListenable<int> percentOf(String transferId) =>
      _percent.putIfAbsent(transferId, () {
        final snapshot = _byTransfer[transferId]?.value;
        return _Percent(snapshot == null ? 0 : wholePercent(snapshot));
      });

  /// Takes a report before the pages hear about it.
  void update(TransferSnapshot snapshot) {
    final id = snapshot.transferId;
    (_byTransfer[id] ??= _Snapshots()).value = snapshot;
    (_byPeer[snapshot.peerUid] ??= _Snapshots()).value = snapshot;
    _percent[id]?.value = wholePercent(snapshot);
    if (_isEnded(snapshot.state)) _forgetOld(id);
  }

  void _forgetOld(String id) {
    _ended
      ..remove(id)
      ..add(id);
    while (_ended.length > _keptEnded) {
      final old = _ended.removeAt(0);
      _byTransfer.remove(old)?.dispose();
      _percent.remove(old)?.dispose();
    }
  }

  @visibleForTesting
  void reset() {
    for (final s in [..._byTransfer.values, ..._byPeer.values]) {
      s.dispose();
    }
    for (final p in _percent.values) {
      p.dispose();
    }
    _byTransfer.clear();
    _byPeer.clear();
    _percent.clear();
    _ended.clear();
  }
}

/// Whole percent done, never 100 before the transfer has ended: a bar at
/// the end that still waits for the check looks stuck.
int wholePercent(TransferSnapshot snapshot) {
  if (snapshot.state == FileTransferState.completed) return 100;
  if (snapshot.size <= 0) return 0;
  return (snapshot.committedBytes * 100 ~/ snapshot.size).clamp(0, 99);
}

/// Whether [next] says more than [before] did besides how far it got: a new
/// transfer, another state, a final path, an error. Pages rebuild only then.
bool changesShape(TransferSnapshot? before, TransferSnapshot next) =>
    before == null ||
    before.transferId != next.transferId ||
    before.state != next.state ||
    before.finalPath != next.finalPath ||
    before.size != next.size ||
    before.lastError != next.lastError ||
    before.skippedEntries != next.skippedEntries;

bool _isEnded(FileTransferState state) =>
    state == FileTransferState.completed ||
    state == FileTransferState.failed ||
    state == FileTransferState.canceled;

final class _Snapshots extends ValueNotifier<TransferSnapshot?> {
  _Snapshots() : super(null);
}

final class _Percent extends ValueNotifier<int> {
  _Percent(super.value);
}
