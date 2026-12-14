import 'dart:async';

import 'package:flutter/cupertino.dart';

import '../../../l10n/app_localizations.dart';
import '../../../new_ui/sound/microphone_share.dart';
import '../../../socket/svrmanager.dart';
import '../island_activity.dart';
import '../island_home.dart';
import '../island_views.dart';

/// This phone as another device's microphone, once its page is left open:
/// mute, unmute and disconnect without going back to it.
class MicrophoneIslandSource extends ChangeNotifier implements IslandSource {
  MicrophoneIslandSource({MicrophoneShare? share})
    : _share = share ?? MicrophoneShare.shared {
    _share.addListener(_update);
    _update();
  }

  final MicrophoneShare _share;
  int _round = 0;
  String _peerId = '';
  MicrophonePhase _phase = MicrophonePhase.off;
  bool _muted = false;
  DateTime _since = DateTime.fromMillisecondsSinceEpoch(0);

  String get _id => 'microphone:$_round';

  @override
  List<IslandActivity> get activities {
    if (_phase == MicrophonePhase.off) return const [];
    final name = WsSvrManager().remoteProfileFor(_peerId)?.device.label.trim();
    return [
      IslandActivity(
        id: _id,
        kind: IslandKind.audio,
        status: _muted ? IslandStatus.paused : IslandStatus.live,
        since: _since,
        home: IslandHomes.microphone,
        presenter: MicrophonePresenter(
          id: _id,
          device: name == null || name.isEmpty ? 'Whisper' : name,
          connecting: _phase == MicrophonePhase.connecting,
          muted: _muted,
          setMuted: _share.setMuted,
          disconnect: _share.stop,
        ),
      ),
    ];
  }

  void _update() {
    final peer = _share.peerId;
    final phase = peer.isEmpty ? MicrophonePhase.off : _share.phaseFor(peer);
    final muted = _share.muted;
    if (phase == _phase && peer == _peerId && muted == _muted) return;
    if (_phase == MicrophonePhase.off && phase != MicrophonePhase.off) {
      _round++;
      _since = DateTime.now();
    }
    _phase = phase;
    _peerId = peer;
    _muted = muted;
    notifyListeners();
  }

  @override
  Stream<String> get spotlights => const Stream<String>.empty();

  @override
  void retired(String id) {}

  @override
  void dismissed(IslandActivity activity) {}

  @override
  void expired(IslandActivity activity) {}

  @override
  void dispose() {
    _share.removeListener(_update);
    super.dispose();
  }
}

class MicrophonePresenter extends IslandPresenter {
  const MicrophonePresenter({
    required this.id,
    required this.device,
    required this.connecting,
    required this.muted,
    required this.setMuted,
    required this.disconnect,
  });

  final String id;
  final String device;
  final bool connecting, muted;
  final Future<void> Function(bool muted) setMuted;
  final Future<void> Function() disconnect;

  Color get _tint => muted ? IslandColors.paused : IslandColors.live;

  IconData get _icon =>
      muted ? CupertinoIcons.mic_slash_fill : CupertinoIcons.mic_fill;

  String _status(AppLocalizations l10n) => connecting
      ? l10n.microphoneConnecting
      : muted
      ? l10n.microphoneMuted
      : l10n.islandMicrophoneLive;

  Widget _picture(double size) => connecting
      ? IslandRing(value: null, tint: _tint, icon: _icon, size: size)
      : Icon(_icon, size: size * 0.7, color: _tint);

  List<Widget> _buttons(AppLocalizations l10n, {double size = 32}) => [
    if (!connecting)
      IslandRoundButton(
        icon: muted ? CupertinoIcons.mic_fill : CupertinoIcons.mic_slash_fill,
        size: size,
        label: muted ? l10n.microphoneUnmute : l10n.microphoneMute,
        tint: muted ? IslandColors.live : null,
        onPressed: () => unawaited(setMuted(!muted)),
      ),
    IslandRoundButton(
      icon: CupertinoIcons.xmark,
      size: size,
      label: l10n.mediaActionDisconnect,
      onPressed: () => unawaited(disconnect()),
    ),
  ];

  @override
  Widget compact(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return IslandCompactLine(
      leading: SizedBox.square(
        dimension: 20,
        child: Icon(_icon, size: 17, color: _tint),
      ),
      title: device,
      trailing: Text(_status(l10n), style: IslandText.compactFigure(_tint)),
    );
  }

  @override
  Widget glyph(BuildContext context, double size) => _picture(size);

  @override
  Widget featured(BuildContext context, IslandControls controls) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: IslandHead(
        leading: IslandTile(tint: _tint, child: _picture(24)),
        title: device,
        subtitle: _status(l10n),
        subtitleColor: muted ? _tint : null,
        trailing: _buttons(l10n),
      ),
    );
  }

  @override
  Widget row(BuildContext context, IslandControls controls) {
    final l10n = AppLocalizations.of(context)!;
    final buttons = _buttons(l10n, size: 28);
    return IslandRowLine(
      leading: _picture(18),
      title: device,
      status: _status(l10n),
      statusColor: muted ? _tint : null,
      onTap: () => controls.feature(id),
      trailing: buttons.first,
    );
  }

  @override
  String describe(BuildContext context) =>
      '$device, ${_status(AppLocalizations.of(context)!)}';
}
