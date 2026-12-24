import 'dart:async';

import 'package:flutter/material.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/new_ui/shell/shell_parts.dart';
import 'package:whisper/new_ui/shell/shell_device_card.dart';
import 'package:whisper/page/remote_files/remote_files_page.dart';
import 'package:whisper/page/window_stream/flow_space_page.dart';
import 'package:whisper/theme/whisper_icons.dart';
import 'package:whisper/theme/whisper_ui.dart';

/// The conversation's header where it is a page of its own.
///
/// surfaces.md「手机」: back, the name (which opens the device's page, so a long
/// one has the room), control where it applies, and ⋯ to the device's page.
class ConversationPhoneBar extends StatelessWidget
    implements PreferredSizeWidget {
  const ConversationPhoneBar({
    super.key,
    required this.name,
    required this.onBack,
    required this.onOpenDevice,
    this.onControl,
  });

  final String name;
  final VoidCallback onBack;
  final VoidCallback onOpenDevice;

  /// Null where there is nothing to control.
  final VoidCallback? onControl;

  @override
  Size get preferredSize => const Size.fromHeight(50);

  @override
  Widget build(BuildContext context) {
    final c = context.wc;
    final l10n = AppLocalizations.of(context)!;
    const type = WhisperType(touch: true);
    Widget button(
      WhisperGlyph glyph,
      String label,
      VoidCallback onTap, {
      double size = 21,
      double weight = 1.6,
    }) => ShellIconButton(
      glyph: glyph,
      iconSize: size,
      weight: weight,
      touch: true,
      color: c.accent,
      label: label,
      onTap: onTap,
    );
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: 50,
        child: Row(
          children: [
            button(WhisperGlyph.back, l10n.back, onBack, size: 20, weight: 2),
            Expanded(
              child: Pressable(
                onTap: onOpenDevice,
                radius: WhisperRadius.xs,
                scale: 1,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: type.head,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (onControl case final onControl?)
              button(WhisperGlyph.keyboard, l10n.mobileControlTitle, onControl),
            button(
              WhisperGlyph.more,
              l10n.deviceDetailsTitle,
              onOpenDevice,
              size: 22,
              weight: 2.6,
            ),
          ],
        ),
      ),
    );
  }
}

/// Control (when it is a computer), files and apps: the phone's way into what
/// a desktop shows as tabs. They stay in place while disconnected, dimmed.
List<ShellDeviceEntry> conversationPhoneEntries(
  BuildContext context, {
  required DeviceData device,
  required bool connected,
  required bool controllable,
  required VoidCallback onControl,
}) {
  final l10n = AppLocalizations.of(context)!;
  VoidCallback? opens(Widget Function() page) => connected
      ? () => unawaited(
          Navigator.push<void>(
            context,
            WhisperPageRoute<void>(builder: (_) => page()),
          ),
        )
      : null;
  return [
    if (controllable)
      ShellDeviceEntry(
        glyph: WhisperGlyph.keyboard,
        title: l10n.shellPhoneControl,
        onTap: connected ? onControl : null,
      ),
    ShellDeviceEntry(
      glyph: WhisperGlyph.folder,
      title: l10n.shellTabFiles,
      onTap: opens(
        () => RemoteFilesPage(peerId: device.uid, deviceName: device.label),
      ),
    ),
    ShellDeviceEntry(
      glyph: WhisperGlyph.apps,
      title: l10n.shellTabApps,
      onTap: opens(() => FlowSpacePage(focusPeerId: device.uid)),
    ),
  ];
}
