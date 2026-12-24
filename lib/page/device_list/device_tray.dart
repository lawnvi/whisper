import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:whisper/audio/audio_group_coordinator.dart';
import 'package:whisper/helper/desktop_clipboard_image.dart';
import 'package:whisper/helper/desktop_screenshot.dart';
import 'package:whisper/helper/desktop_window_attention.dart';
import 'package:whisper/helper/helper.dart';
import 'package:whisper/helper/windows_system_theme.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/new_ui/shell/shell_data.dart';
import 'package:whisper/new_ui/shell/shell_requests.dart';
import 'package:whisper/new_ui/tray/clipboard_history.dart';
import 'package:whisper/new_ui/tray/tray_host.dart';
import 'package:whisper/new_ui/tray/tray_model.dart';
import 'package:whisper/new_ui/tray/tray_panel.dart';
import 'package:whisper/page/device_list/device_tray_linux.dart';
import 'package:whisper/page/device_list/device_tray_view.dart';
import 'package:whisper/remote_input/remote_input_coordinator.dart';
import 'package:whisper/remote_input/remote_input_workspace_coordinator.dart';
import 'package:whisper/new_ui/shell/shell_parts.dart';
import 'package:whisper/socket/svrmanager.dart';
import 'package:whisper/state/chat_session_list.dart';
import 'package:whisper/window_stream/window_stream_coordinator.dart';
import 'package:window_manager/window_manager.dart';

/// The tray icon and what opens from it: a panel on macOS and Windows, which
/// is an engine of its own so all it knows crosses from here, and a menu on
/// Linux. The window owns it and says what there is to show.
class DeviceTray with TrayListener {
  DeviceTray({
    required this.view,
    required this.actions,
    required this.sendClipboard,
    required this.sendClipboardTo,
    required this.sendFiles,
    required this.quit,
  });

  /// Null once the window's page is gone.
  final DeviceTrayView? Function() view;
  final ShellActions Function() actions;

  /// Asks which device, then sends.
  final Future<void> Function() sendClipboard;
  final Future<void> Function(List<String> paths) sendFiles;

  /// The device has been picked: sends without asking.
  final Future<void> Function(String peerId) sendClipboardTo;
  final Future<void> Function() quit;

  final WindowsTrayIconWatch _windowsIcon = WindowsTrayIconWatch(
    apply: (asset) => trayManager.setIcon(asset, iconSize: 18),
  );
  late final LinuxTrayMenu _linuxMenu = LinuxTrayMenu(
    view: view,
    openSettings: () => actions().openSettings(),
    sendClipboardTo: sendClipboardTo,
    quit: quit,
  );
  final ClipboardHistory _clips = ClipboardHistory();
  TrayPanelHost? _panel;
  String _lastState = '';
  bool? _hasStatusNotifier;

  Future<void> start() async {
    await _showIcon();
    final l10n = view()?.l10n;
    if (l10n == null) return;
    await trayManager.setContextMenu(_menu(l10n));
    trayManager.addListener(this);
    if (trayPanelSupported) {
      _panel = TrayPanelHost(onAction: _onPanelAction);
      // The list lives in memory: start it from what is on the clipboard now.
      unawaited(recordClipboard());
    }
  }

  /// Stops listening; the icon stays.
  void detach() {
    _windowsIcon.stop();
    trayManager.removeListener(this);
  }

  Future<void> destroy() async {
    detach();
    await trayManager.destroy();
  }

  /// Whether the icon can be seen. A desktop with no status notifier (plain
  /// GNOME without the extension) never shows it: hiding to the tray there
  /// would lose the window for good.
  Future<bool> isVisible() async {
    final known = _hasStatusNotifier;
    if (known != null) return known;
    if (!Platform.isLinux) return _hasStatusNotifier = true;
    final client = DBusClient.session();
    try {
      final reply = await client.callMethod(
        destination: 'org.freedesktop.DBus',
        path: DBusObjectPath('/org/freedesktop/DBus'),
        interface: 'org.freedesktop.DBus',
        name: 'NameHasOwner',
        values: [const DBusString('org.kde.StatusNotifierWatcher')],
        replySignature: DBusSignature('b'),
      );
      return _hasStatusNotifier = (reply.values.first as DBusBoolean).value;
    } on Object {
      // Cannot tell: keep what the setting says, as before.
      return true;
    } finally {
      await client.close();
    }
  }

  /// Something the tray shows may have changed.
  void refresh() {
    _pushState();
    unawaited(_linuxMenu.refresh());
  }

  /// For what changes several times a second: only an open panel hears of it.
  void refreshOpenPanel() {
    if (_panel?.visible == true) _pushState();
  }

  Future<void> recordClipboard() async {
    if (!trayPanelSupported) return;
    bool sensitive;
    try {
      // The platforms where the system's mark for passwords can be read.
      // Elsewhere there is no history at all: a password must not end up in it.
      sensitive =
          await const MethodChannel(
            'com.vireen.whisper/window_theme',
          ).invokeMethod<bool>('clipboardIsSensitive') ??
          true;
    } on Object {
      return;
    }
    // Text only. A file copied in Finder also puts its name on the clipboard
    // as text, and that showed up in the history as if it were some.
    try {
      final files = await const DesktopClipboardFileReader().readFileDrafts();
      if (files.isNotEmpty) return;
    } on Object {
      // Can't tell: record it as before.
    }
    final text = await getClipboardText();
    if (text == null || view() == null) return;
    _clips.add(
      ClipEntry(text: text, from: '', at: DateTime.now()),
      sensitive: sensitive,
    );
    _pushState();
  }

  @override
  void onTrayIconMouseDown() async {
    final panel = _panel;
    if (panel != null) {
      _pushState();
      await panel.start();
      await panel.toggle();
      return;
    }
    await windowManager.show();
  }

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  /// The icon is white, which a light Windows taskbar swallows; there the icon
  /// follows the taskbar instead.
  Future<void> _showIcon() async {
    if (Platform.isWindows) {
      await _windowsIcon.start();
      return;
    }
    // Linux gives no way to tell what the panel is: GNOME's can be dark in light
    // mode. So it gets the one in colour, which shows on either.
    await trayManager.setIcon(
      Platform.isLinux ? 'assets/tray_icon_linux.png' : 'assets/tray_icon.png',
      isTemplate: Platform.isMacOS,
      iconSize: 18,
    );
  }

  /// The right click's menu, and all there is where the panel does not work.
  Menu _menu(AppLocalizations l10n) => Menu(
    items: [
      MenuItem(
        key: 'show_window',
        label: l10n.menuShow,
        onClick: (_) => windowManager.show(),
      ),
      MenuItem(
        key: 'hide_window',
        label: l10n.menuHide,
        onClick: (_) => windowManager.hide(),
      ),
      MenuItem(
        key: 'clipboard',
        label: l10n.menuClipboard,
        onClick: (_) => unawaited(sendClipboard()),
      ),
      MenuItem(
        key: 'pick_file',
        label: l10n.menuSendFile,
        onClick: (_) async {
          final picked = await FilePicker.pickFiles(allowMultiple: true);
          if (picked == null) return;
          await sendFiles([
            for (final file in picked.files)
              if (file.path case final path? when path.isNotEmpty) path,
          ]);
        },
      ),
      MenuItem.separator(),
      MenuItem(
        key: 'exit_app',
        label: l10n.exit,
        onClick: (_) => unawaited(quit()),
      ),
    ],
  );

  void _pushState() {
    final panel = _panel;
    if (panel == null) return;
    final now = view();
    if (now == null) return;
    final state = _stateOf(now);
    final encoded = jsonEncode(state.toMap());
    if (encoded == _lastState) return;
    _lastState = encoded;
    panel.update(state);
  }

  TrayState _stateOf(DeviceTrayView view) {
    final l10n = view.l10n;
    final sound = _soundOf(view);
    final input = _inputOf(view);
    return TrayState(
      dark: view.dark,
      locale: view.locale.languageCode,
      current: _clips.current,
      targets: [
        for (final session in view.sessions)
          if (session.isConnected) _deviceOf(session.device),
      ],
      nearby: [
        for (final session in view.sessions)
          if (!session.isConnected && session.isNearby)
            _deviceOf(session.device),
      ],
      moments: _momentsOf(view),
      soundOn: sound != null,
      soundStatus: sound ?? l10n.shellTraySoundOff,
      inputOn: input != null,
      inputStatus: input ?? l10n.shellTraySoundOff,
      flows: [
        for (final session in WindowStreamCoordinator.shared.sessions)
          if (!session.state.isTerminal)
            TrayFlow(
              id: session.id,
              title: session.handle.title,
              detail: session.handle.source.info.name,
              action: l10n.shellAppsEnd,
            ),
      ],
      clips: [
        for (final clip in _clips.entries)
          TrayClip(
            text: clip.text,
            line: l10n.shellTrayFrom(
              clip.from.isEmpty ? l10n.shellTrayThisDevice : clip.from,
              formatSessionTime(clip.at.millisecondsSinceEpoch ~/ 1000),
            ),
            image: clip.image,
          ),
      ],
    );
  }

  static TrayDevice _deviceOf(DeviceData peer) => TrayDevice(
    id: peer.uid,
    name: peer.label,
    platform: peer.platform,
    order: peer.id,
    kind: deviceKindOf(peer).name,
  );

  /// Requests waiting for an answer, then the files on their way.
  static List<TrayMoment> _momentsOf(DeviceTrayView view) => [
    for (final activity in RequestIslandSource.shared.activities)
      if (activity.presenter case final RequestPresenter ask)
        TrayMoment(
          id: activity.id,
          title: ask.title,
          detail: ask.detail,
          answers: [for (final answer in ask.answers) answer.label],
        ),
    for (final transfer in view.moving)
      TrayMoment(
        id: transfer.transferId,
        title: transferFileName(transfer),
        detail:
            '${view.nameOf(transfer.peerUid)} · '
            '${transfer.size > 0 ? (transfer.committedBytes * 100 ~/ transfer.size).clamp(0, 100) : 0}%',
        progress: transfer.size > 0
            ? (transfer.committedBytes / transfer.size).clamp(0, 1)
            : 0,
        cancelable: true,
      ),
  ];

  /// Where sound goes to or comes from; null while there is none.
  static String? _soundOf(DeviceTrayView view) {
    final audio = AudioGroupCoordinator.shared;
    if (audio.isPlaybackActive) {
      return view.l10n.shellTrayPlaying(
        view.nameOf(audio.playbackSourcePeerId),
      );
    }
    final group = audio.session;
    if (group == null || !group.isLive || group.sourcePeerId != view.selfId) {
      return null;
    }
    final members = [
      for (final sink in group.sinks.values)
        if (!sink.isTerminal) view.nameOf(sink.sinkPeerId),
    ];
    return members.isEmpty ? null : members.join('、');
  }

  /// Who controls whom; null while keyboard and mouse are not shared.
  static String? _inputOf(DeviceTrayView view) {
    final workspace = RemoteInputWorkspaceCoordinator.shared.snapshot;
    if (workspace.role == RemoteInputWorkspaceRole.controlled) {
      return view.l10n.shellTrayControlled(
        view.nameOf(RemoteInputCoordinator.shared.state.peerId),
      );
    }
    return switch (workspace.status) {
      RemoteInputWorkspaceStatus.active || RemoteInputWorkspaceStatus.armed =>
        workspace.captureLocked
            ? view.l10n.shellTrayInputLocked
            : view.l10n.shellTrayInputOn,
      _ => null,
    };
  }

  void _onPanelAction(String action, Object? value) {
    final shell = actions();
    switch (action) {
      case 'send':
        unawaited(sendClipboardTo(value! as String));
      case 'screenshot':
        unawaited(DesktopScreenshotController.shared.capture());
      case 'clipCopy':
        _clips.markCurrent(value! as String);
        unawaited(Clipboard.setData(ClipboardData(text: value as String)));
        _pushState();
      case 'cancel':
        unawaited(WsSvrManager().cancelTransfer(value! as String));
      case 'answer':
        _answer(Map<String, dynamic>.from(value! as Map));
        _pushState();
      case 'endFlow':
        for (final session in WindowStreamCoordinator.shared.sessions) {
          if (session.id == value) {
            unawaited(WindowStreamCoordinator.shared.close(session));
          }
        }
      case 'connect':
        for (final session in view()?.sessions ?? <ChatSessionItem>[]) {
          if (session.device.uid == value) shell.connect(session.device);
        }
      case 'openSound':
        unawaited(revealDesktopWindowForAttention());
        shell.openSound();
      case 'openInput':
        unawaited(revealDesktopWindowForAttention());
        shell.openInput();
      case 'openSettings':
        unawaited(revealDesktopWindowForAttention());
        shell.openSettings();
      case 'connectNew':
        unawaited(revealDesktopWindowForAttention());
        unawaited(shell.openPairing());
      case 'openMain':
        unawaited(revealDesktopWindowForAttention());
    }
  }

  static void _answer(Map<String, dynamic> args) {
    for (final activity in RequestIslandSource.shared.activities) {
      if (activity.presenter case final RequestPresenter ask
          when activity.id == args['id']) {
        ask.answers[args['index'] as int].onTap();
      }
    }
  }
}
