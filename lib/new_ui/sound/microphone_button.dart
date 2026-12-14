import 'dart:async';

import 'package:flutter/material.dart';
import 'package:whisper/helper/toast.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/new_ui/sound/microphone_page.dart';
import 'package:whisper/new_ui/sound/microphone_share.dart';
import 'package:whisper/theme/whisper_icons.dart';
import 'package:whisper/theme/whisper_ui.dart';

/// "麦克风" among the round ways in on a computer's device page: opens
/// [MicrophonePage]. Solid while the phone is that computer's microphone, so
/// it shows from the page too. With the computer's own switch off, or set
/// to take another phone, it is dimmed and says where to change that.
class MicrophoneEntry extends StatelessWidget {
  const MicrophoneEntry({
    super.key,
    required this.peerId,
    required this.deviceName,
  });

  final String peerId;
  final String deviceName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final c = context.wc;
    final type = WhisperType(touch: true);
    final share = MicrophoneShare.shared;
    final availability = share.availability(peerId);
    final available = availability == MicrophoneAvailability.on;
    final phase = share.phaseFor(peerId);
    final on = phase != MicrophonePhase.off;
    final status = switch (phase) {
      MicrophonePhase.off => '',
      MicrophonePhase.connecting => l10n.microphoneConnecting,
      MicrophonePhase.live =>
        share.muted ? l10n.microphoneMuted : l10n.microphoneListening,
    };
    void open() {
      if (!available && !on) {
        showAppToast(
          availability == MicrophoneAvailability.otherPhone
              ? l10n.microphoneOtherPhone(deviceName)
              : l10n.microphoneTurnOnFirst(deviceName),
        );
        return;
      }
      unawaited(
        Navigator.of(context).push<void>(
          WhisperPageRoute<void>(
            builder: (_) =>
                MicrophonePage(peerId: peerId, deviceName: deviceName),
          ),
        ),
      );
    }

    return Opacity(
      opacity: available || on ? 1 : .45,
      child: Pressable(
        onTap: open,
        radius: WhisperRadius.s,
        scale: .92,
        label: l10n.shellPhoneUseAsMicrophone(deviceName),
        selected: on,
        child: Column(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: on ? c.accent : c.group,
                shape: BoxShape.circle,
                boxShadow: on
                    ? null
                    : WhisperShadow.e1(Theme.of(context).brightness),
              ),
              child: Center(
                child: WhisperIcon(
                  WhisperGlyph.mic,
                  size: 20,
                  color: on ? c.onAccent : c.accentText,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.microphoneTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: type.tiny, height: 1.25, color: c.ink),
            ),
            Text(
              status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: type.tiny,
                height: 1.25,
                color: c.ink2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
