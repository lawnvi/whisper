import 'package:flutter/foundation.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/socket/svrmanager.dart';
import 'package:whisper/state/device_list_rules.dart';
import 'package:whisper/widget/quick_send_chooser.dart';

/// Whom something can be sent to right away: the connected devices this one
/// trusts. Open pickers follow it live.
class QuickSendTargets extends ValueNotifier<List<QuickSendTarget>> {
  QuickSendTargets({required this.devices, required this.isTrusted})
    : super(const <QuickSendTarget>[]);

  final List<DeviceData> Function() devices;
  final bool Function(DeviceData device) isTrusted;

  /// Whether the devices have been read yet: before, an empty list says
  /// nothing.
  bool get loaded => _loaded;
  bool _loaded = false;

  void refresh() {
    _loaded = true;
    value = connectedQuickSendTargets(
      devices: devices(),
      isConnected: WsSvrManager().isConnectedTo,
      trustedIdentityHashFor: identityHashFor,
    );
  }

  /// The identity pinned to a trusted device: what is sent goes to it only.
  String? identityHashFor(String peerId) => trustedDeviceIdentityHash(
    devices: devices(),
    peerId: peerId,
    isLocallyTrusted: isTrusted,
  );
}
