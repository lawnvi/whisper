import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:whisper/audio/audio_protocol.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/state/peer_profile.dart';

void main() {
  group('PeerProfile audio capabilities', () {
    test('round-trips audio source, speaker sink, and remote input flags', () {
      final profile = PeerProfile(
        device: DeviceData(
          id: 1,
          uid: 'peer-a',
          name: 'Peer A',
          host: '127.0.0.1',
          port: 9000,
          password: '',
          platform: 'windows',
          isServer: true,
          online: true,
          clipboard: true,
          auth: true,
          lastTime: 1,
          around: true,
        ),
        trustedPeerIds: const <String>['peer-b'],
        autoApproveNewDevices: false,
        autoConnectEnabled: true,
        protocolVersion: 3,
        capabilities: const PeerCapabilities(
          remoteInputSourceV1: true,
          remoteInputSinkV1: true,
        ),
      );

      final decoded = PeerProfile.fromJson(profile.toJson());

      expect(decoded.capabilities.remoteInputSourceV1, isTrue);
      expect(decoded.capabilities.remoteInputSinkV1, isTrue);
    });

    test('legacy capability payload defaults new realtime flags to false', () {
      final profile = PeerProfile.fromJson(<String, dynamic>{
        'device': <String, dynamic>{
          'id': 1,
          'uid': 'peer-a',
          'name': 'Peer A',
          'host': '127.0.0.1',
          'port': 9000,
          'platform': 'macos',
          'isServer': true,
          'online': true,
          'clipboard': true,
          'auth': true,
          'lastTime': 1,
          'around': true,
        },
        'trustedPeerIds': <String>[],
        'autoApproveNewDevices': false,
        'autoConnectEnabled': true,
        'protocolVersion': 2,
        'capabilities': <String, dynamic>{},
      });

      expect(profile.capabilities.remoteInputSourceV1, isFalse);
      expect(profile.capabilities.remoteInputSinkV1, isFalse);
    });
  });

  group('AudioGroupControlMessage', () {
    test('sinkJoinRequest action roundtrips and unknown falls back to error',
        () {
      const msg = AudioGroupControlMessage(
        action: AudioGroupControlAction.sinkJoinRequest,
        groupId: 'g',
        streamId: 's',
        sessionId: 'sess',
        sourcePeerId: 'src',
        sinkPeerId: 'sink',
      );
      final decoded = AudioGroupControlMessage.fromJson(msg.toJson());
      expect(decoded.action, AudioGroupControlAction.sinkJoinRequest);

      final unknown = AudioGroupControlMessage.fromJson(<String, dynamic>{
        ...msg.toJson(),
        'action': 'someFutureAction',
      });
      expect(unknown.action, AudioGroupControlAction.error);
    });

    // A sink that took another device's microphone for sound would play it
    // out loud; older peers never see the key, newer ones never guess it.
    test('microphone purpose and inUse round-trip; absent and unknown are safe',
        () {
      const offer = AudioGroupControlMessage(
        action: AudioGroupControlAction.groupOffer,
        groupId: 'g',
        streamId: 's',
        sessionId: 'sess',
        sourcePeerId: 'phone',
        sinkPeerId: 'mac',
        format: AudioStreamFormat.microphone,
        purpose: AudioGroupPurpose.microphone,
      );
      final json = offer.toJson();
      expect(json['purpose'], 'microphone');
      expect(
        AudioGroupControlMessage.fromJson(json).purpose,
        AudioGroupPurpose.microphone,
      );

      final sound = Map<String, dynamic>.of(json)..remove('purpose');
      expect(
        AudioGroupControlMessage.fromJson(sound).purpose,
        AudioGroupPurpose.sound,
      );
      expect(
        const AudioGroupControlMessage(
          action: AudioGroupControlAction.groupOffer,
          groupId: 'g',
          streamId: 's',
          sessionId: 'sess',
          sourcePeerId: 'mac',
          sinkPeerId: 'phone',
        ).toJson().containsKey('purpose'),
        isFalse,
      );

      expect(
        () => AudioGroupControlMessage.fromJson({...json, 'purpose': 'camera'}),
        throwsFormatException,
      );

      // The sink says whether an app records from its microphone; a sink
      // that predates it says nothing, which is not "no".
      const report = AudioGroupControlMessage(
        action: AudioGroupControlAction.latencyReport,
        groupId: 'g',
        streamId: 's',
        sessionId: 'sess',
        sourcePeerId: 'phone',
        sinkPeerId: 'mac',
        inUse: false,
      );
      expect(AudioGroupControlMessage.fromJson(report.toJson()).inUse, false);
      final older = report.toJson()..remove('inUse');
      expect(AudioGroupControlMessage.fromJson(older).inUse, isNull);
    });
  });

  group('AudioPacketFrame', () {
    test('encodes and decodes Opus packet metadata and payload', () {
      final frame = AudioPacketFrame(
        sessionId: 'audio-1',
        sequence: 42,
        captureTimeMicros: 123456,
        payload: Uint8List.fromList(<int>[1, 2, 3, 4, 5]),
      );

      final encoded = frame.encode();
      final decoded = AudioPacketFrame.decode(encoded);

      expect(decoded.sessionId, 'audio-1');
      expect(decoded.sequence, 42);
      expect(decoded.captureTimeMicros, 123456);
      expect(decoded.payload, <int>[1, 2, 3, 4, 5]);
    });

    test('rejects packets without the audio packet magic header', () {
      final badPacket = Uint8List.fromList(<int>[0, 1, 2, 3, 4]);

      expect(
        () => AudioPacketFrame.decode(badPacket),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
