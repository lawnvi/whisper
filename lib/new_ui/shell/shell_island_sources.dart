import 'dart:async';

import 'package:flutter/material.dart';
import 'package:whisper/helper/transfer_failure_message.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/model/file_transfer.dart';
import 'package:whisper/new_ui/shell/shell_island.dart';
import 'package:whisper/new_ui/shell/shell_requests.dart';
import 'package:whisper/new_ui/paste_island/paste_island_app.dart';
import 'package:whisper/remote_files/fs_copies.dart';
import 'package:whisper/socket/svrmanager.dart';
import 'package:whisper/state/transfer_progress.dart';
import 'package:whisper/theme/whisper_icons.dart';
import 'package:whisper/theme/whisper_ui.dart';
import 'package:whisper/widget/island/island_activity.dart';
import 'package:whisper/widget/island/island_center.dart';
import 'package:whisper/widget/island/island_home.dart';
import 'package:whisper/widget/transfer_motion.dart';

bool _momentsAdded = false;

/// What the redesigned island shows besides what the old one did: transfers,
/// requests and problems. Desktop and touch share them, as surfaces.md「手机」
/// says. Once, whichever host comes first.
void installShellIslandSources(IslandCenter center) {
  if (_momentsAdded) return;
  _momentsAdded = true;
  center
    ..addSource(TransferIslandSource.shared)
    ..addSource(RequestIslandSource.shared)
    ..addSource(ProblemIslandSource.shared);
}

/// surfaces.md「灵动岛」: what is moving between devices right now. A file sent
/// from a conversation also shows there, so it comes in without opening.
class TransferIslandSource extends IslandListSource {
  TransferIslandSource._();

  static final shared = TransferIslandSource._();

  final Map<String, DateTime> _since = {};

  /// What the island last wrote for each: the ring moves on its own, so a
  /// report that changes none of this changes nothing on the island.
  final Map<String, (IslandStatus, String, int)> _written = {};

  void update(TransferSnapshot snapshot) {
    final id = 'transfer:${snapshot.transferId}';
    if (FileCopies.shared.holds(snapshot.transferId) ||
        (pasteIslandSupported &&
            WsSvrManager().carriesRemoteClipboardTransfer(
              snapshot.transferId,
            ))) {
      _written.remove(id);
      remove(id);
      return;
    }
    // Waiting for its device to come back: the file card says so. The island is
    // for what is moving now, not a number that stays at 1% all day.
    if (snapshot.state == FileTransferState.waitingReconnect ||
        snapshot.state == FileTransferState.paused) {
      _written.remove(id);
      remove(id);
      return;
    }
    final name = snapshot.finalPath.split(RegExp(r'[/\\]')).last;
    final status = switch (snapshot.state) {
      FileTransferState.queued ||
      FileTransferState.negotiating ||
      FileTransferState.transferring ||
      FileTransferState.verifying => IslandStatus.live,
      FileTransferState.waitingReconnect ||
      FileTransferState.paused => IslandStatus.paused,
      FileTransferState.completed => IslandStatus.done,
      FileTransferState.failed => IslandStatus.failed,
      FileTransferState.canceled => IslandStatus.ended,
    };
    final written = (status, name, wholePercent(snapshot));
    if (_written[id] == written) return;
    _written[id] = written;
    put(
      IslandActivity(
        id: id,
        kind: IslandKind.copy,
        status: status,
        since: _since.putIfAbsent(id, DateTime.now),
        arrival: IslandArrival.quiet,
        // A quick one is over at once and never flashes up.
        showAfter: const Duration(milliseconds: 800),
        home: snapshot.messageUuid.isEmpty
            ? null
            : IslandHomes.message(snapshot.messageUuid),
        presenter: _TransferPresenter(
          name: name,
          status: status,
          outgoing: snapshot.direction == FileTransferDirection.outgoing,
          reason: snapshot.lastError,
          progress: snapshot.size > 0
              ? (snapshot.committedBytes / snapshot.size).clamp(0, 1)
              : null,
          transferId: snapshot.transferId,
        ),
      ),
    );
  }

  @override
  void retired(String id) {
    _since.remove(id);
    _written.remove(id);
    remove(id);
    super.retired(id);
  }
}

class _TransferPresenter extends IslandPresenter with MomentViews {
  const _TransferPresenter({
    required this.name,
    required this.status,
    required this.outgoing,
    required this.reason,
    required this.progress,
    required this.transferId,
  });

  final String name;
  final IslandStatus status;
  final bool outgoing;

  /// Why it failed, as the transfer records it.
  final String reason;
  final double? progress;
  final String transferId;

  String get _percent =>
      progress == null ? '' : '${(progress! * 100).floor()}%';

  String _detail(AppLocalizations l10n) => switch (status) {
    IslandStatus.done => l10n.shellIslandFinished,
    IslandStatus.ended => l10n.fileTransferCanceled,
    IslandStatus.failed => [
      outgoing ? l10n.fileSendFailed : l10n.fileReceiveFailed,
      transferFailureMessage(l10n, reason),
    ].join(' · '),
    _ => _percent,
  };

  Widget get _leading => status == IslandStatus.done
      ? const WhisperIcon(
          WhisperGlyph.check,
          key: ValueKey('tick'),
          size: 16,
          weight: 2.4,
          color: Colors.white,
        )
      : status == IslandStatus.failed
      ? const WhisperIcon(
          WhisperGlyph.warn,
          key: ValueKey('warn'),
          size: 16,
          color: Radix.amber9,
        )
      : TransferMotion(
          key: const ValueKey('ring'),
          transferId: transferId,
          child: IslandProgressRing(progress ?? 0),
        );

  @override
  IslandMoment moment(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final running = !status.finished;
    return IslandMoment(
      leading: _leading,
      title: name,
      value: running && _percent.isNotEmpty ? _percent : null,
      detail: _detail(l10n),
      stopLabel: l10n.cancel,
      onStop: running
          ? () => unawaited(WsSvrManager().cancelTransfer(transferId))
          : null,
    );
  }

  @override
  Widget glyph(BuildContext context, double size) => _leading;

  @override
  String describe(BuildContext context) =>
      '$name ${_detail(AppLocalizations.of(context)!)}';
}

/// The ring of something on its way, 20 across. Under a [TransferMotion] it
/// moves with the bytes on every frame; otherwise it follows [value] with a
/// spring instead of stepping each time they are counted.
class IslandProgressRing extends StatelessWidget {
  const IslandProgressRing(this.value, {super.key});

  final double value;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 20,
    child: switch (TransferMotionScope.maybeOf(context)) {
      final motion? => ValueListenableBuilder<double>(
        valueListenable: motion.fraction,
        builder: (context, shown, _) =>
            CustomPaint(painter: IslandRingPainter(shown)),
      ),
      null => SpringBuilder(
        value: value.clamp(0.0, 1.0),
        spring: WhisperSprings.smooth,
        builder: (context, shown, _) =>
            CustomPaint(painter: IslandRingPainter(shown)),
      ),
    },
  );
}

/// `ring()`: 20 across, 2.5 thick, white on a faint track.
class IslandRingPainter extends CustomPainter {
  const IslandRingPainter(this.value);

  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final scale = size.width / 20;
    final stroke = 2.5 * scale;
    final area = rect.deflate(stroke / 2 + .0);
    canvas.drawArc(
      area,
      0,
      6.2832,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = Radix.whiteA4,
    );
    if (value <= 0) return;
    canvas.drawArc(
      area,
      -1.5708,
      6.2832 * value.clamp(0, 1),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(IslandRingPainter old) => old.value != value;
}

/// What keeps Whisper itself from working: no network, a service that did not
/// start. Opens for a while, then stays small until it is fixed or put away.
/// What is simply on, sound or the pointer elsewhere, is not here: the sidebar
/// shows that.
class ProblemIslandSource extends IslandListSource {
  ProblemIslandSource._();

  static final shared = ProblemIslandSource._();

  final Map<String, DateTime> _since = {};

  /// Puts up exactly [problems], keeping when each one started. One that is
  /// put away comes back under another id only.
  void show(Map<String, IslandProblem> problems) {
    final current = {for (final a in activities) a.id};
    if (current.length == problems.length &&
        current.containsAll(problems.keys) &&
        activities.every(
          (a) => (a.presenter as ProblemPresenter).problem == problems[a.id],
        )) {
      return;
    }
    _since.removeWhere((id, _) => !problems.containsKey(id));
    activities = [
      for (final entry in problems.entries)
        IslandActivity(
          id: entry.key,
          kind: IslandKind.problem,
          status: IslandStatus.waiting,
          since: _since.putIfAbsent(entry.key, DateTime.now),
          presenter: ProblemPresenter(entry.value),
        ),
    ];
  }
}

@immutable
class IslandProblem {
  const IslandProblem({required this.title, this.detail = '', this.action});

  final String title, detail;

  /// Where to read more about it. Not compared: it is made anew each time.
  final IslandAnswer? action;

  @override
  bool operator ==(Object other) =>
      other is IslandProblem && other.title == title && other.detail == detail;

  @override
  int get hashCode => Object.hash(title, detail);
}

class ProblemPresenter extends IslandPresenter with MomentViews {
  const ProblemPresenter(this.problem);

  final IslandProblem problem;

  static const _leading = WhisperIcon(
    WhisperGlyph.warn,
    size: 16,
    color: Radix.amber9,
  );

  @override
  IslandMoment moment(BuildContext context) => IslandMoment(
    leading: _leading,
    title: problem.title,
    detail: problem.detail,
    action: problem.action,
  );

  @override
  Widget glyph(BuildContext context, double size) => _leading;

  @override
  String describe(BuildContext context) =>
      [problem.title, if (problem.detail.isNotEmpty) problem.detail].join(' ');
}
