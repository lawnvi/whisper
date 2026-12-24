import 'package:whisper/model/LocalDatabase.dart';

/// The device a conversation is with, as stored: this device itself for
/// 本机, else the stored row, which knows more than the one that was tapped.
DeviceData resolveConversationDeviceSnapshot({
  required DeviceData localDevice,
  required DeviceData selectedDevice,
  required DeviceData? storedDevice,
}) {
  if (localDevice.uid == selectedDevice.uid) {
    return localDevice;
  }
  return storedDevice ?? selectedDevice;
}
