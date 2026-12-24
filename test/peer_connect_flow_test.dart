import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/state/connection_attempt.dart';
import 'package:whisper/state/connection_coordinator.dart';
import 'package:whisper/state/connection_models.dart';
import 'package:whisper/state/peer_connect_flow.dart';
import 'package:whisper/state/peer_endpoint.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final coordinator = ConnectionCoordinator();
  late List<ConnectionAttemptRequest> dialed;
  late Set<String> connected;
  late Future<ConnectionAttemptResult> Function(ConnectionAttemptRequest) dial;
  late PeerConnectFlow flow;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    coordinator.markDisconnected();
    dialed = <ConnectionAttemptRequest>[];
    connected = <String>{};
    flow = PeerConnectFlow(
      dial: (request) {
        dialed.add(request);
        return dial(request);
      },
      isConnectedTo: (peerId) => connected.contains(peerId),
      fetchDevice: (peerId) async => _device(peerId),
    );
  });

  test('tries every address the device was seen at', () async {
    coordinator.updatePeerCandidates('peer-a', <PeerEndpoint>[
      PeerEndpoint(host: '192.168.1.10', port: 10002),
      PeerEndpoint(host: '10.0.0.10', port: 10002),
    ]);
    dial = (request) async {
      connected.add('peer-a');
      return ConnectionAttemptResult.authenticated(
        requestId: request.requestId,
        peerId: 'peer-a',
        generation: 1,
      );
    };

    final outcome = await flow.connect(
      host: '192.168.1.10',
      port: 10002,
      peerId: 'peer-a',
    );

    expect(outcome, isA<PeerConnected>());
    expect(dialed.single.candidateEndpoints.map((e) => e.host), <String>[
      '192.168.1.10',
      '10.0.0.10',
    ]);
    expect(
      coordinator.peer('peer-a')?.state,
      ConnectionLifecycleState.connected,
    );
  });

  // An address with no known device used to mark every connected one as gone.
  test('a failed address leaves the other devices connected', () async {
    coordinator.markConnected(_device('peer-b'));
    dial = (request) async =>
        ConnectionAttemptResult.networkFailure(requestId: request.requestId);

    final outcome = await flow.connect(host: '192.168.1.99', port: 10002);

    expect(outcome, isA<PeerConnectFailed>());
    expect(coordinator.isConnectedTo('peer-b'), isTrue);
  });

  test('asking twice keeps the first attempt and its result', () async {
    final answer = Completer<ConnectionAttemptResult>();
    dial = (_) => answer.future;
    final first = flow.connect(
      host: '192.168.1.10',
      port: 10002,
      peerId: 'peer-a',
    );
    await pumpEventQueue();

    expect(
      await flow.connect(host: '192.168.1.10', port: 10002, peerId: 'peer-a'),
      isA<PeerConnectBusy>(),
    );
    expect(dialed, hasLength(1));
    expect(
      coordinator.peer('peer-a')?.state,
      ConnectionLifecycleState.connecting,
    );

    answer.complete(
      ConnectionAttemptResult.networkFailure(
        requestId: dialed.single.requestId,
      ),
    );
    expect(await first, isA<PeerConnectFailed>());
    expect(
      coordinator.peer('peer-a')?.state,
      ConnectionLifecycleState.disconnected,
    );
  });

  test('a cancelled attempt connects nothing when it answers late', () async {
    final answer = Completer<ConnectionAttemptResult>();
    dial = (_) => answer.future;
    final attempt = flow.connect(
      host: '192.168.1.10',
      port: 10002,
      peerId: 'peer-a',
    );
    await pumpEventQueue();
    flow.cancel('peer-a');
    connected.add('peer-a');
    answer.complete(
      ConnectionAttemptResult.authenticated(
        requestId: dialed.single.requestId,
        peerId: 'peer-a',
        generation: 1,
      ),
    );

    expect(await attempt, isA<PeerConnectCancelled>());
    expect(
      coordinator.peer('peer-a')?.state,
      isNot(ConnectionLifecycleState.connected),
    );
  });
}

DeviceData _device(String uid) => DeviceData(
  id: 0,
  uid: uid,
  name: uid,
  host: '192.168.1.10',
  port: 10002,
  password: '',
  platform: 'test',
  isServer: false,
  online: true,
  clipboard: true,
  auth: true,
  lastTime: 1,
  around: true,
);
