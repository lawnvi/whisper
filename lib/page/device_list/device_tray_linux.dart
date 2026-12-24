import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:whisper/helper/desktop_screenshot.dart';
import 'package:whisper/helper/desktop_window_attention.dart';
import 'package:whisper/helper/helper.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/model/file_transfer.dart';
import 'package:whisper/new_ui/input/input_controller.dart';
import 'package:whisper/new_ui/shell/shell_requests.dart';
import 'package:whisper/new_ui/sound/sound_controller.dart';
import 'package:whisper/page/device_list/device_tray_view.dart';
import 'package:whisper/socket/svrmanager.dart';
import 'package:whisper/window_stream/window_stream_coordinator.dart';

/// surfaces.md「Linux 只有菜单」: AppIndicator gets no left click and Wayland
/// cannot place a window beside the icon, so what the panel holds goes into the
/// menu, in the same order. Set again whenever it changes.
class LinuxTrayMenu {
  LinuxTrayMenu({
    required this.view,
    required this.openSettings,
    required this.sendClipboardTo,
    required this.quit,
  });

  final DeviceTrayView? Function() view;
  final void Function() openSettings;
  final Future<void> Function(String peerId) sendClipboardTo;
  final Future<void> Function() quit;

  String _last = '';

  Future<void> refresh() async {
    if (!Platform.isLinux) return;
    final now = view();
    if (now == null) return;
    final connected = [
      for (final session in now.sessions)
        if (session.isConnected) session.device,
    ];
    final asks = [
      for (final activity in RequestIslandSource.shared.activities)
        if (activity.presenter case final RequestPresenter ask) ask,
    ];
    final moving = now.moving.toList();
    final flows = [
      for (final session in WindowStreamCoordinator.shared.sessions)
        if (!session.state.isTerminal) session,
    ];
    final sound = ShellSoundController.shared;
    final input = ShellInputController.shared;
    final signature = jsonEncode([
      connected.map((d) => '${d.uid}${d.label}').toList(),
      asks.map((a) => a.title).toList(),
      moving
          .map(
            (t) =>
                '${t.transferId}:${t.size > 0 ? t.committedBytes * 20 ~/ t.size : 0}',
          )
          .toList(),
      sound.selection.keys.toList(),
      sound.sinkView != null,
      input.on,
      input.controlledBy,
      flows.map((f) => f.id).toList(),
      now.locale.toLanguageTag(),
    ]);
    if (signature == _last) return;
    _last = signature;
    final l10n = now.l10n;
    await trayManager.setContextMenu(
      Menu(
        items: [
          _open(l10n.shellTrayOpen),
          MenuItem.separator(),
          for (final ask in asks) _open(ask.title),
          for (final transfer in moving)
            MenuItem(
              label:
                  '${transferFileName(transfer)} · '
                  '${now.nameOf(transfer.peerUid)} · ${_percent(transfer)}',
              disabled: true,
            ),
          if (asks.isNotEmpty || moving.isNotEmpty) MenuItem.separator(),
          if (connected.isNotEmpty) ..._sending(now, connected),
          MenuItem(
            label: l10n.shellTrayScreenshot,
            onClick: (_) =>
                unawaited(DesktopScreenshotController.shared.capture()),
          ),
          MenuItem.separator(),
          ?_sound(now, connected),
          ?_input(now),
          if (flows.isNotEmpty)
            MenuItem.submenu(
              label: l10n.shellAppsMoving,
              submenu: Menu(
                items: [
                  for (final session in flows)
                    MenuItem(
                      label: '${session.handle.title} · ${l10n.shellAppsEnd}',
                      onClick: (_) => unawaited(
                        WindowStreamCoordinator.shared.close(session),
                      ),
                    ),
                ],
              ),
            ),
          MenuItem.separator(),
          MenuItem(
            label: l10n.shellSettings,
            onClick: (_) {
              unawaited(revealDesktopWindowForAttention());
              openSettings();
            },
          ),
          MenuItem(label: l10n.exit, onClick: (_) => unawaited(quit())),
        ],
      ),
    );
  }

  static MenuItem _open(String label) => MenuItem(
    label: label,
    onClick: (_) => unawaited(revealDesktopWindowForAttention()),
  );

  static String _percent(TransferSnapshot transfer) => transfer.size > 0
      ? '${(transfer.committedBytes * 100 ~/ transfer.size).clamp(0, 100)}%'
      : '';

  List<MenuItem> _sending(DeviceTrayView view, List<DeviceData> connected) => [
    MenuItem.submenu(
      label: view.l10n.shellTraySendClipboardTo,
      submenu: Menu(
        items: [
          for (final peer in connected)
            MenuItem(
              label: peer.label,
              onClick: (_) => unawaited(sendClipboardTo(peer.uid)),
            ),
        ],
      ),
    ),
    MenuItem.submenu(
      label: view.l10n.shellTraySendFileTo,
      submenu: Menu(
        items: [
          for (final peer in connected)
            MenuItem(
              label: peer.label,
              onClick: (_) => unawaited(_pickAndSend(peer.uid)),
            ),
        ],
      ),
    ),
  ];

  static Future<void> _pickAndSend(String peerId) async {
    final picked = await FilePicker.pickFiles(allowMultiple: true);
    if (picked == null) return;
    for (final file in picked.files) {
      final path = file.path;
      if (path != null) await WsSvrManager().sendFileTo(peerId, path);
    }
  }

  static MenuItem? _sound(DeviceTrayView view, List<DeviceData> connected) {
    final sound = ShellSoundController.shared;
    if (sound.sinkView case final sink?) {
      return _open(view.l10n.shellTrayPlaying(view.nameOf(sink.sourcePeerId)));
    }
    if (connected.isEmpty || !supportsNativeSystemAudio()) return null;
    return MenuItem.submenu(
      label: view.l10n.shellTrayPlayOn,
      submenu: Menu(
        items: [
          for (final peer in connected)
            MenuItem.checkbox(
              label: peer.label,
              checked: sound.isSelected(peer.uid),
              onClick: (_) => unawaited(sound.toggle(peer.uid)),
            ),
        ],
      ),
    );
  }

  static MenuItem? _input(DeviceTrayView view) {
    final input = ShellInputController.shared;
    if (input.controlledBy case final controller?) {
      return MenuItem(
        label: view.l10n.shellTrayControlled(view.nameOf(controller)),
        onClick: (_) => unawaited(input.stopBeingControlled()),
      );
    }
    if (!supportsNativeRemoteInput()) return null;
    return MenuItem.checkbox(
      label: view.l10n.shellInput,
      checked: input.on,
      onClick: (_) => unawaited(input.setOn(!input.on)),
    );
  }
}
