import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:whisper/audio/audio_failure_reason.dart';
import 'package:whisper/audio/audio_platform.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/new_ui/phone/phone_parts.dart';
import 'package:whisper/new_ui/sound/microphone_share.dart';
import 'package:whisper/new_ui/sound/voice_orb.dart';
import 'package:whisper/theme/whisper_icons.dart';
import 'package:whisper/theme/whisper_ui.dart';
import 'package:whisper/widget/island/island_home.dart';

/// The phone as [deviceName]'s microphone. Opening the page connects with
/// the microphone closed, so that talking is instant: held anywhere above
/// the buttons, it talks until let go; tapped, it stays open until the next
/// tap. The orb shows what it hears. The round buttons below are as on a
/// call: auto, the microphone, and leaving. Auto lets apps on [deviceName]
/// open and close it, as they start and stop recording.
///
/// Left while closed, it disconnects, unless on auto. Left while open or on
/// auto, it goes on, with its controls in the island and the notification.
class MicrophonePage extends StatefulWidget {
  const MicrophonePage({
    super.key,
    required this.peerId,
    required this.deviceName,
  });

  final String peerId;
  final String deviceName;

  @override
  State<MicrophonePage> createState() => _MicrophonePageState();
}

class _MicrophonePageState extends State<MicrophonePage> {
  /// Longer than this, a press was held to talk; shorter, it was a tap.
  static const _holdAfter = Duration(milliseconds: 400);

  final _share = MicrophoneShare.shared;
  MicrophonePhase _phase = MicrophonePhase.off;
  bool _connected = false;
  DateTime? _downAt;
  bool _wasClosed = false, _holding = false;

  @override
  void initState() {
    super.initState();
    _phase = _share.phaseFor(widget.peerId);
    _share.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_connected) {
      _connected = true;
      if (!_share.isOn(widget.peerId)) _connect(muted: true);
    }
  }

  @override
  void dispose() {
    _share.removeListener(_changed);
    // Closed, nothing is going on: no reason to stay connected. On auto, it
    // waits for an app there to record.
    if (_share.isOn(widget.peerId) &&
        _share.muted &&
        !_share.follows(widget.peerId)) {
      unawaited(_share.stop());
    }
    super.dispose();
  }

  void _connect({required bool muted}) {
    final l10n = AppLocalizations.of(context)!;
    unawaited(
      _share.start(
        widget.peerId,
        notice: MicrophoneNotice(
          title: l10n.microphoneShareNotification(widget.deviceName),
          device: widget.deviceName,
          muted: l10n.microphoneMuted,
          mute: l10n.microphoneMute,
          unmute: l10n.microphoneUnmute,
          disconnect: l10n.mediaActionDisconnect,
          live: l10n.microphoneListening,
          waiting: l10n.microphoneAutoWaitingShort,
        ),
        muted: muted,
      ),
    );
  }

  void _changed() {
    final phase = _share.phaseFor(widget.peerId);
    if (phase == MicrophonePhase.live && _phase != MicrophonePhase.live) {
      // Felt, not only seen: it can be talked into now.
      unawaited(HapticFeedback.lightImpact());
    }
    _phase = phase;
    if (mounted) setState(() {});
  }

  bool get _open => _phase != MicrophonePhase.off && !_share.muted;

  void _down(PointerDownEvent event) {
    _downAt = DateTime.now();
    _wasClosed = !_open;
    if (!_wasClosed) return;
    unawaited(HapticFeedback.selectionClick());
    if (_phase == MicrophonePhase.off) {
      _connect(muted: false);
    } else {
      unawaited(_share.setMuted(false));
    }
    setState(() => _holding = true);
  }

  void _up(PointerUpEvent event) {
    final downAt = _downAt;
    _downAt = null;
    setState(() => _holding = false);
    if (downAt == null) return;
    final held = DateTime.now().difference(downAt) >= _holdAfter;
    // Held from closed: as it was (on auto, open if an app records now).
    // Tapped from closed: stays open. Tapped while open: closes.
    if (_wasClosed && held) unawaited(_share.rest());
    if (!_wasClosed && !held) unawaited(_share.setMuted(true));
  }

  void _cancel(PointerCancelEvent event) {
    _downAt = null;
    setState(() => _holding = false);
    if (_wasClosed) unawaited(_share.rest());
  }

  String _status(AppLocalizations l10n) {
    if (_phase == MicrophonePhase.off) {
      if (_share.failedPeerId != widget.peerId) return '';
      return switch (_share.failure) {
        AudioFailureReason.permission => l10n.microphoneSharePermission,
        AudioFailureReason.busy => l10n.microphoneShareBusy,
        AudioFailureReason.unsupported => l10n.microphoneShareUnavailable(
          widget.deviceName,
        ),
        null => '',
        _ => l10n.microphoneShareStopped(widget.deviceName),
      };
    }
    if (_phase == MicrophonePhase.connecting) return l10n.microphoneConnecting;
    return switch (_share.inUse) {
      true => l10n.microphoneUsedBy(widget.deviceName),
      false when _share.follows(widget.peerId) => l10n.microphoneAutoWaiting(
        widget.deviceName,
      ),
      false => l10n.microphoneNotUsed,
      null => l10n.shellCardConnected,
    };
  }

  String _hint(AppLocalizations l10n) {
    if (_holding && _wasClosed) return l10n.microphoneReleaseToMute;
    return _open ? l10n.microphoneTapToMute : l10n.microphoneHoldHint;
  }

  void _toggle() {
    unawaited(HapticFeedback.selectionClick());
    if (_phase == MicrophonePhase.off) {
      _connect(muted: false);
    } else {
      unawaited(_share.setMuted(_open));
    }
  }

  void _toggleAuto() {
    unawaited(HapticFeedback.selectionClick());
    final peerId = widget.peerId;
    unawaited(_share.setFollows(peerId, !_share.follows(peerId)));
  }

  void _leave() {
    if (_phase != MicrophonePhase.off) unawaited(_share.stop());
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final c = context.wc;
    const type = WhisperType(touch: true);
    final used = _phase == MicrophonePhase.live && _share.inUse == true;
    return PhonePage(
      title: l10n.microphoneTitle,
      child: IslandHome(
        home: IslandHomes.microphone,
        child: Column(
          children: [
            // All of it above the buttons talks when held, so a thumb does
            // not have to reach for the orb.
            Expanded(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _down,
                onPointerUp: _up,
                onPointerCancel: _cancel,
                child: Column(
                  children: [
                    const SizedBox(height: 16),
                    Text(
                      widget.deviceName,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: type.head,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: SizedBox(
                        // Two lines, always: the orb below never moves.
                        height: type.note * 1.3 * 2,
                        child: Text(
                          _status(l10n),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: type.note,
                            height: 1.3,
                            color: used ? c.accentText : c.ink2,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(flex: 4),
                    Semantics(
                      button: true,
                      toggled: _open,
                      label: l10n.shellPhoneUseAsMicrophone(widget.deviceName),
                      hint: _hint(l10n),
                      onTap: _toggle,
                      excludeSemantics: true,
                      child: VoiceOrb(
                        level: _share.level,
                        live: _open && _phase == MicrophonePhase.live,
                        pressed: _downAt != null,
                        connecting: _phase == MicrophonePhase.connecting,
                      ),
                    ),
                    const Spacer(flex: 3),
                    Text(
                      _hint(l10n),
                      style: TextStyle(fontSize: type.note, color: c.ink2),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _RoundControl(
                  glyph: WhisperGlyph.bolt,
                  label: l10n.microphoneAuto,
                  hint: l10n.microphoneAutoWaiting(widget.deviceName),
                  on: _share.follows(widget.peerId),
                  switches: true,
                  onTap: _toggleAuto,
                ),
                const SizedBox(width: 40),
                _RoundControl(
                  glyph: WhisperGlyph.mic,
                  offGlyph: WhisperGlyph.micOff,
                  label: l10n.microphoneTitle,
                  on: _open,
                  onTap: _toggle,
                ),
                const SizedBox(width: 40),
                _RoundControl(
                  glyph: WhisperGlyph.x,
                  label: l10n.mediaActionDisconnect,
                  onTap: _leave,
                ),
              ],
            ),
            SizedBox(height: 32 + MediaQuery.paddingOf(context).bottom),
          ],
        ),
      ),
    );
  }
}

/// A round button under the orb, as on a call: paper with a blue glyph, or
/// solid blue while [on]. With an [offGlyph] it is a switch, and the two
/// glyphs cross-fade; with [switches], a switch with one glyph.
class _RoundControl extends StatelessWidget {
  const _RoundControl({
    required this.glyph,
    required this.label,
    required this.onTap,
    this.offGlyph,
    this.hint,
    this.on = false,
    this.switches = false,
  });

  static const double _size = 64;

  final WhisperGlyph glyph;
  final WhisperGlyph? offGlyph;
  final String label;
  final String? hint;
  final bool on, switches;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.wc;
    const type = WhisperType(touch: true);
    final shadow = WhisperShadow.e1(Theme.of(context).brightness);
    return Semantics(
      hint: hint,
      child: Pressable(
        onTap: onTap,
        radius: WhisperRadius.s,
        scale: .92,
        label: label,
        selected: offGlyph == null && !switches ? null : on,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SpringBuilder(
              value: on ? 1 : 0,
              spring: WhisperSprings.snappy,
              animateWhenReduced: true,
              builder: (context, s, _) {
                final ink = Color.lerp(c.accentText, c.onAccent, s)!;
                final off = offGlyph;
                return Container(
                  width: _size,
                  height: _size,
                  decoration: BoxDecoration(
                    color: Color.lerp(c.group, c.accent, s),
                    shape: BoxShape.circle,
                    boxShadow: s < .5 ? shadow : null,
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Opacity(
                        opacity: off == null ? 1 : s.clamp(0, 1),
                        child: WhisperIcon(glyph, size: 26, color: ink),
                      ),
                      if (off != null)
                        Opacity(
                          opacity: (1 - s).clamp(0, 1),
                          child: WhisperIcon(off, size: 26, color: ink),
                        ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: type.note, color: c.ink2),
            ),
          ],
        ),
      ),
    );
  }
}
