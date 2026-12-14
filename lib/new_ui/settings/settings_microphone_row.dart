import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:whisper/audio/virtual_microphone.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/new_ui/settings/settings_controls.dart';
import 'package:whisper/socket/svrmanager.dart';

/// "Whisper 麦克风": lets a phone be this computer's microphone
/// (`docs/internals/virtual-microphone.md`). macOS installs a driver, with an
/// administrator password; Linux makes two sound devices while Whisper runs.
/// Nothing where there is none (Windows, unsigned builds).
class VirtualMicrophoneRow extends StatefulWidget {
  const VirtualMicrophoneRow({super.key, required this.onError});

  final void Function(String message) onError;

  /// Whether this system can have one at all, before asking it.
  static bool get supportedHere => Platform.isMacOS || Platform.isLinux;

  @override
  State<VirtualMicrophoneRow> createState() => _VirtualMicrophoneRowState();
}

class _VirtualMicrophoneRowState extends State<VirtualMicrophoneRow> {
  final _microphone = VirtualMicrophone.shared;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _microphone.addListener(_changed);
    unawaited(_microphone.refresh());
  }

  @override
  void dispose() {
    _microphone.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _set(bool enabled) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      await _microphone.setEnabled(
        enabled,
        prompt: enabled
            ? l10n.virtualMicrophonePrompt
            : l10n.virtualMicrophonePromptRemove,
      );
      // Phones learn at once whether they can use it.
      unawaited(WsSvrManager().broadcastLocalProfileUpdate());
    } on PlatformException catch (error) {
      if (error.code != 'cancelled') {
        widget.onError(l10n.virtualMicrophoneFailed);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = _microphone.state;
    if (state == VirtualMicrophoneState.unsupported) {
      return const SizedBox.shrink();
    }
    final on = state == VirtualMicrophoneState.on;
    if (Platform.isLinux) {
      return SettingsSwitchRow(
        title: l10n.virtualMicrophoneSetting,
        subtitle: l10n.virtualMicrophoneSettingHint,
        value: on,
        onChanged: _busy ? null : (value) => unawaited(_set(value)),
      );
    }
    return SettingsServiceRow(
      title: l10n.virtualMicrophoneSetting,
      hint: _busy
          ? l10n.virtualMicrophoneWorking
          : l10n.virtualMicrophoneSettingHint,
      status: on
          ? l10n.virtualMicrophoneInstalled
          : l10n.virtualMicrophoneNotInstalled,
      action: _busy
          ? null
          : on
          ? l10n.virtualMicrophoneUninstall
          : l10n.virtualMicrophoneInstall,
      onAction: () => unawaited(_set(!on)),
    );
  }
}

/// "用哪台手机": the one phone the virtual microphone takes, or any. Shown
/// once there are two phones to choose from, or one was picked. The others
/// see on their own page that another phone is picked here.
class VirtualMicrophonePhoneRow extends StatefulWidget {
  const VirtualMicrophonePhoneRow({super.key});

  @override
  State<VirtualMicrophonePhoneRow> createState() =>
      _VirtualMicrophonePhoneRowState();
}

class _VirtualMicrophonePhoneRowState extends State<VirtualMicrophonePhoneRow> {
  final _microphone = VirtualMicrophone.shared;

  /// Paired phones, most recently seen first; null until read.
  List<DeviceData>? _phones;

  @override
  void initState() {
    super.initState();
    _microphone.addListener(_changed);
    unawaited(_load());
  }

  @override
  void dispose() {
    _microphone.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final devices = await LocalDatabase().fetchAllDevice();
    final phones = [
      for (final device in devices)
        if (device.auth == true && device.platform == 'android') device,
    ];
    // A picked phone that was forgotten here would keep every other out.
    final picked = _microphone.phone;
    if (picked.isNotEmpty && !phones.any((phone) => phone.uid == picked)) {
      await _pick('');
    }
    if (mounted) setState(() => _phones = phones);
  }

  Future<void> _pick(String peerId) async {
    await _microphone.setPhone(peerId);
    // Phones learn at once whether they are the one.
    unawaited(WsSvrManager().broadcastLocalProfileUpdate());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final phones = _phones;
    final picked = _microphone.phone;
    if (_microphone.state != VirtualMicrophoneState.on ||
        phones == null ||
        (phones.length < 2 && picked.isEmpty)) {
      return const SizedBox.shrink();
    }
    return SettingsRow(
      title: l10n.virtualMicrophonePhone,
      subtitle: l10n.virtualMicrophonePhoneHint,
      stackWhenTight: true,
      trailing: SettingsPopupButton<String>(
        title: l10n.virtualMicrophonePhone,
        selected: picked,
        items: [
          SettingsMenuItem('', l10n.virtualMicrophoneAnyPhone),
          for (final phone in phones) SettingsMenuItem(phone.uid, phone.label),
        ],
        onSelected: (peerId) => unawaited(_pick(peerId)),
      ),
    );
  }
}
