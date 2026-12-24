import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:whisper/helper/constant_time.dart';
import 'package:whisper/socket/auth_protocol.dart';
import 'package:whisper/socket/auth_session_keys.dart';
export 'package:whisper/socket/auth_session_keys.dart'
    show identityPublicKeyHash;
import 'package:whisper/socket/auth_transcript.dart';
import 'package:whisper/socket/authenticated_frame.dart';
import 'package:whisper/socket/bounded_outbound_queue.dart';
import 'package:whisper/socket/bounded_receive_queue.dart';
import 'package:whisper/socket/device_identity.dart';
import 'package:whisper/socket/socket_admission.dart';
import 'package:whisper/state/peer_profile.dart';

enum PeerSocketRole { server, client }

enum PeerSocketPhase {
  awaitingHello,
  awaitingChallenge,
  awaitingProof,
  awaitingLocalApproval,
  awaitingResult,
  authenticated,
  closing,
}

final class AuthHandshakeException implements Exception {
  const AuthHandshakeException(this.code);

  final String code;

  @override
  String toString() => 'AuthHandshakeException($code)';
}

final class PeerSocketSession {
  PeerSocketSession._({
    required this.role,
    required this.connectionGeneration,
    required this.localIdentity,
    required this.localProfile,
    required int negotiatedProtocolVersion,
    required KeyPair localEphemeralKeyPair,
    required Uint8List localNonce,
    required this.intendedPeerId,
    required this.intendedPublicKeyHash,
    required Duration handshakeTimeout,
    required void Function()? onTimeout,
  }) : _negotiatedProtocolVersion = negotiatedProtocolVersion,
       _localEphemeralKeyPair = localEphemeralKeyPair,
       _localNonce = Uint8List.fromList(localNonce),
       phase = role == PeerSocketRole.server
           ? PeerSocketPhase.awaitingHello
           : PeerSocketPhase.awaitingChallenge {
    _handshakeTimer = Timer(handshakeTimeout, () {
      if (phase == PeerSocketPhase.authenticated ||
          phase == PeerSocketPhase.closing) {
        return;
      }
      close();
      onTimeout?.call();
    });
  }

  static const int protocolVersion = 16;
  static const int minimumProtocolVersion = 16;

  static bool _supportsProtocolVersion(int version) =>
      version >= minimumProtocolVersion && version <= protocolVersion;

  final PeerSocketRole role;
  final int connectionGeneration;
  final DeviceIdentity localIdentity;
  WirePeerProfile localProfile;
  int _negotiatedProtocolVersion;
  int _clientMinProtocolVersion = minimumProtocolVersion;
  int _clientMaxProtocolVersion = protocolVersion;
  final KeyPair _localEphemeralKeyPair;
  final Uint8List _localNonce;
  final String intendedPeerId;
  final String intendedPublicKeyHash;

  late Timer _handshakeTimer;
  PeerSocketPhase phase;
  WirePeerProfile? _remoteProfile;
  String? _remoteIdentityPublicKey;
  PublicKey? _remoteEphemeralPublicKey;
  Uint8List? _remoteNonce;
  AuthTranscript? _transcript;
  AuthenticatedFrameCodec? _codec;
  Uint8List? _mediaSendKey;
  Uint8List? _mediaReceiveKey;
  bool _approvalResolved = false;
  bool _approvalAllowed = false;
  bool _remoteApprovalResolved = false;
  bool _remoteApprovalAllowed = false;
  String _remoteApprovalReason = '';
  String _localProofReason = '';
  String _remoteProofReason = '';
  bool _proofCreated = false;
  bool _localApprovalPromptClaimed = false;
  bool _pairingCompletionClaimed = false;
  bool _authenticationApproved = false;
  bool _authenticationCommitted = false;
  bool _closed = false;
  final Completer<void> _closedCompleter = Completer<void>();
  final Completer<void> _pairingResolvedCompleter = Completer<void>();
  Future<void> _sendChain = Future<void>.value();
  BoundedReceiveQueue? _inboundQueue;
  BoundedOutboundQueue? _outboundQueue;
  StreamSubscription<dynamic>? _subscription;
  Future<void>? _receiveStopFuture;
  AdmissionLease? _admissionLease;

  static Future<PeerSocketSession> create({
    required PeerSocketRole role,
    required int connectionGeneration,
    required DeviceIdentity localIdentity,
    required WirePeerProfile localProfile,
    KeyPair? localEphemeralKeyPair,
    Uint8List? localNonce,
    String intendedPeerId = '',
    String intendedPublicKeyHash = '',
    int negotiatedProtocolVersion = protocolVersion,
    Duration handshakeTimeout = const Duration(seconds: 30),
    void Function()? onTimeout,
  }) async {
    if (!_supportsProtocolVersion(negotiatedProtocolVersion)) {
      throw ArgumentError.value(
        negotiatedProtocolVersion,
        'negotiatedProtocolVersion',
      );
    }
    final nonce = localNonce ?? secureAuthNonce();
    if (nonce.length != 32) {
      throw ArgumentError.value(nonce.length, 'localNonce.length');
    }
    return PeerSocketSession._(
      role: role,
      connectionGeneration: connectionGeneration,
      localIdentity: localIdentity,
      localProfile: localProfile,
      negotiatedProtocolVersion: negotiatedProtocolVersion,
      localEphemeralKeyPair:
          localEphemeralKeyPair ??
          await AuthSessionKeys.generateEphemeralKeyPair(),
      localNonce: nonce,
      intendedPeerId: intendedPeerId,
      intendedPublicKeyHash: intendedPublicKeyHash,
      handshakeTimeout: handshakeTimeout,
      onTimeout: onTimeout,
    );
  }

  WirePeerProfile? get remoteProfile => _remoteProfile;
  String get remotePeerId => _remoteProfile?.uid ?? '';
  String get remoteIdentityPublicKey => _remoteIdentityPublicKey ?? '';

  /// Empty until both nonces are known; from protocol 15 the server learns
  /// the client's from its proof.
  String get pairingCode =>
      _transcript?.hasClientNonce == true ? _transcript!.pairingCode() : '';
  AuthenticatedFrameCodec? get codec => _codec;
  bool get isAuthenticated =>
      !_closed && phase == PeerSocketPhase.authenticated;
  bool get isAuthenticationReady {
    final expectedPhase = role == PeerSocketRole.server
        ? PeerSocketPhase.awaitingLocalApproval
        : PeerSocketPhase.awaitingResult;
    return !_closed &&
        phase == expectedPhase &&
        _authenticationApproved &&
        _authenticationCommitted &&
        _codec != null;
  }

  bool get isClosed => _closed;
  Future<void> get closed => _closedCompleter.future;
  Future<void> get pairingResolved => _pairingResolvedCompleter.future;
  bool get isMutuallyApproved =>
      role == PeerSocketRole.server &&
      _approvalResolved &&
      _approvalAllowed &&
      _remoteApprovalResolved &&
      _remoteApprovalAllowed;
  bool get hasPairingRejection =>
      (_approvalResolved && !_approvalAllowed) ||
      (_remoteApprovalResolved && !_remoteApprovalAllowed);
  bool get isLocalApprovalResolved => _approvalResolved;
  String get remoteApprovalReason => _remoteApprovalReason;
  String get remotePairingReason => _remoteProofReason;
  bool get serverPairingRequired => _transcript?.serverPairingRequired ?? false;

  T withMediaSendKey<T>(T Function(Uint8List key) action) =>
      _withMediaKey(_mediaSendKey, action);
  Future<T> withMediaSendKeyAsync<T>(Future<T> Function(Uint8List key) action) =>
      _withMediaKeyAsync(_mediaSendKey, action);
  T withMediaReceiveKey<T>(T Function(Uint8List key) action) =>
      _withMediaKey(_mediaReceiveKey, action);
  Future<T> withMediaReceiveKeyAsync<T>(Future<T> Function(Uint8List key) action) =>
      _withMediaKeyAsync(_mediaReceiveKey, action);

  bool get _canResolveLocalApproval => switch (role) {
    PeerSocketRole.client => phase == PeerSocketPhase.awaitingLocalApproval,
    PeerSocketRole.server =>
      phase == PeerSocketPhase.awaitingProof ||
          phase == PeerSocketPhase.awaitingLocalApproval,
  };
  bool get _canDeliverPairingDecision => switch (role) {
    PeerSocketRole.client =>
      phase == PeerSocketPhase.awaitingLocalApproval ||
          phase == PeerSocketPhase.awaitingResult,
    PeerSocketRole.server => _canResolveLocalApproval,
  };

  bool tryClaimPairingCompletion() {
    final hasFinalDecision = isMutuallyApproved || hasPairingRejection;
    if (role != PeerSocketRole.server ||
        isClosed ||
        phase != PeerSocketPhase.awaitingLocalApproval ||
        _pairingCompletionClaimed ||
        !hasFinalDecision) {
      return false;
    }
    _pairingCompletionClaimed = true;
    return true;
  }

  bool tryClaimLocalApprovalPrompt() {
    if (isClosed || !_canResolveLocalApproval || _approvalResolved) {
      return false;
    }
    if (_localApprovalPromptClaimed) {
      return false;
    }
    _localApprovalPromptClaimed = true;
    return true;
  }

  int get pendingReceiveItems => _inboundQueue?.pendingItems ?? 0;
  int get pendingOutboundItems => _outboundQueue?.pendingItems ?? 0;

  void attachTransport({
    required StreamSubscription<dynamic> subscription,
    required Future<void> Function(Stream<Object>) addStream,
    void Function(Object)? add,
    AdmissionLease? admissionLease,
    required void Function() onOverflow,
  }) {
    if (_subscription != null ||
        _inboundQueue != null ||
        _outboundQueue != null) {
      throw StateError('transport already attached');
    }
    _subscription = subscription;
    _admissionLease = admissionLease;
    _inboundQueue = BoundedReceiveQueue(
      maxBytes: 128 * 1024 * 1024,
      onPause: subscription.pause,
      onResume: subscription.resume,
      onOverflow: onOverflow,
    );
    _outboundQueue = BoundedOutboundQueue.chat(
      addStream: addStream,
      add: add,
      maxItems: 512,
      maxBytes: 32 * 1024 * 1024,
      writerTimeout: const Duration(seconds: 30),
      minWriteBytesPerSecond: 16 * 1024,
      maxWriterTimeout: const Duration(seconds: 120),
      onOverflow: onOverflow,
    );
  }

  Future<bool> enqueueIncoming(
    int byteLength,
    Future<void> Function() action,
  ) => _inboundQueue?.add(byteLength, action) ?? Future<bool>.value(false);

  Future<bool> enqueueOutgoing(Object value, {required int byteLength}) {
    final queue = _outboundQueue;
    return Future<bool>.value(
      queue != null && queue.enqueueControl(value, byteLength: byteLength),
    );
  }

  Future<bool> enqueueAuthenticatedOutgoing(
    Uint8List payload, {
    required int byteLength,
    OutboundPacketKind kind = OutboundPacketKind.control,
    bool waitForSpace = false,
  }) => _enqueueLazy(
    () => encodeOutgoing(payload),
    byteLength: byteLength,
    kind: kind,
    waitForSpace: waitForSpace,
  );

  Future<bool> enqueueAuthenticatedBuffer(
    AuthenticatedPayloadBuffer buffer, {
    required int byteLength,
    OutboundPacketKind kind = OutboundPacketKind.file,
    bool waitForSpace = true,
  }) => _enqueueLazy(
    () => encodeOutgoingBuffer(buffer),
    byteLength: byteLength,
    kind: kind,
    waitForSpace: waitForSpace,
    isValid: buffer.isValid,
  );

  void dropInvalidOutbound() => _outboundQueue?.dropInvalid();

  Future<bool> _enqueueLazy(
    Future<Object> Function() produce, {
    required int byteLength,
    required OutboundPacketKind kind,
    required bool waitForSpace,
    bool Function()? isValid,
  }) {
    final queue = _outboundQueue;
    if (queue == null) return Future<bool>.value(false);
    if (waitForSpace) {
      return queue.enqueueWhenSpaceAvailable(
        produce, byteLength: byteLength, kind: kind, isValid: isValid);
    }
    return Future<bool>.value(
      queue.enqueueControlLazy(produce, byteLength: byteLength, kind: kind));
  }

  void markTransportAuthenticated() {
    _admissionLease?.markAuthenticated();
  }

  Future<void> stopReceivingAndDrain() {
    return _receiveStopFuture ??= _stopReceivingAndDrain();
  }

  Future<void> _stopReceivingAndDrain() async {
    final subscription = _subscription;
    try {
      await subscription?.cancel();
    } finally {
      if (identical(_subscription, subscription)) {
        _subscription = null;
      }
      await _inboundQueue?.closeAndDrain();
    }
  }

  Future<void> drainOutbound() async {
    await _outboundQueue?.closeAndDrain();
  }

  void releaseAdmission() {
    _admissionLease?.close();
    _admissionLease = null;
  }

  Future<Uint8List> encodeOutgoing(Uint8List payload) {
    return _serializeOutgoingCodec((codec) => codec.encode(payload));
  }

  Future<Uint8List> encodeOutgoingBuffer(AuthenticatedPayloadBuffer buffer) {
    return _serializeOutgoingCodec((codec) => codec.encodeBuffer(buffer));
  }

  Future<Uint8List> _serializeOutgoingCodec(
    Future<Uint8List> Function(AuthenticatedFrameCodec codec) encode,
  ) {
    final completer = Completer<Uint8List>();
    _sendChain = _sendChain
        .then((_) async {
          if (!isAuthenticated || _codec == null) {
            throw const AuthHandshakeException('session_not_authenticated');
          }
          completer.complete(
            await _continueAfter(
              encode(_codec!),
              PeerSocketPhase.authenticated,
            ),
          );
        })
        .catchError((Object error, StackTrace stackTrace) {
          if (!completer.isCompleted) {
            completer.completeError(error, stackTrace);
          }
        });
    return completer.future;
  }

  Future<Uint8List> decodeIncoming(Uint8List frame) async {
    if (!isAuthenticated || _codec == null) {
      throw const AuthHandshakeException('session_not_authenticated');
    }
    return _continueAfter(_codec!.decode(frame), PeerSocketPhase.authenticated);
  }

  int get negotiatedProtocolVersion => _negotiatedProtocolVersion;

  Future<AuthEnvelope> createHello() async {
    _require(PeerSocketRole.client, PeerSocketPhase.awaitingChallenge);
    final publicKey = await _continueAfter(
      AuthSessionKeys.publicKeyBase64Url(_localEphemeralKeyPair),
      PeerSocketPhase.awaitingChallenge,
    );
    _clientMinProtocolVersion = minimumProtocolVersion;
    _clientMaxProtocolVersion = protocolVersion;
    return AuthEnvelope.hello(
      protocolVersion: protocolVersion,
      minProtocolVersion: minimumProtocolVersion,
      maxProtocolVersion: protocolVersion,
      peerId: localProfile.uid,
      identityPublicKey: localIdentity.publicKeyBase64Url,
      ephemeralPublicKey: publicKey,
      nonceCommitment: encodeAuthBase64Url(commitClientNonce(_localNonce)),
      profileDigest: encodeAuthBase64Url(localProfile.canonicalDigest()),
      intendedPeerId: intendedPeerId.isEmpty ? null : intendedPeerId,
      intendedPublicKeyHash: intendedPublicKeyHash.isEmpty
          ? null
          : intendedPublicKeyHash,
      profile: localProfile.toJson(),
    );
  }

  Future<AuthEnvelope> receiveHello(
    AuthEnvelope hello, {
    bool pairingRequired = false,
  }) async {
    _require(PeerSocketRole.server, PeerSocketPhase.awaitingHello);
    try {
      if (hello.action != AuthAction.hello) {
        return _fail('unexpected_action');
      }
      _selectIncomingProtocolRange(
        hello.effectiveMinProtocolVersion,
        hello.effectiveMaxProtocolVersion,
      );
      if (hello.nonceCommitment == null) {
        return _fail('invalid_hello');
      }
      if (hello.intendedPeerId != null &&
          hello.intendedPeerId!.isNotEmpty &&
          hello.intendedPeerId != localProfile.uid) {
        return _fail('wrong_intended_peer');
      }
      final localPkh = identityPublicKeyHash(localIdentity.publicKeyBase64Url);
      if (hello.intendedPublicKeyHash != null &&
          hello.intendedPublicKeyHash!.isNotEmpty &&
          hello.intendedPublicKeyHash != localPkh) {
        return _fail('wrong_intended_pkh');
      }
      final remoteProfile = _decodeProfile(
        hello,
        expectedProtocolVersion: hello.protocolVersion,
      );
      if (remoteProfile.uid != hello.peerId) {
        return _fail('profile_peer_mismatch');
      }
      final remoteIdentityPublicKey = hello.identityPublicKey!;
      final remoteEphemeralPublicKey = AuthSessionKeys.parseEphemeralPublicKey(
        hello.ephemeralPublicKey!,
      );
      final localEphemeralPublicKey = await _continueAfter(
        AuthSessionKeys.publicKeyBase64Url(_localEphemeralKeyPair),
        PeerSocketPhase.awaitingHello,
      );
      final transcript = AuthTranscript.fromWire(
        protocolVersion: _negotiatedProtocolVersion,
        clientMinProtocolVersion: _clientMinProtocolVersion,
        clientMaxProtocolVersion: _clientMaxProtocolVersion,
        clientProfile: remoteProfile,
        serverProfile: localProfile,
        clientIdentityKey: remoteIdentityPublicKey,
        serverIdentityKey: localIdentity.publicKeyBase64Url,
        clientEphemeralKey: hello.ephemeralPublicKey!,
        serverEphemeralKey: localEphemeralPublicKey,
        clientNonceCommitment: decodeAuthBase64Url(
          hello.nonceCommitment!,
          expectedLength: 32,
        ),
        serverNonce: _localNonce,
        intendedPkh: hello.intendedPublicKeyHash ?? '',
        serverPairingRequired: pairingRequired,
      );
      final signature = await _continueAfter(
        localIdentity.sign(transcript.challengeBytes()),
        PeerSocketPhase.awaitingHello,
      );
      _remoteProfile = remoteProfile;
      _remoteIdentityPublicKey = remoteIdentityPublicKey;
      _remoteEphemeralPublicKey = remoteEphemeralPublicKey;
      _remoteNonce = null;
      _transcript = transcript;
      _transition(PeerSocketPhase.awaitingHello, PeerSocketPhase.awaitingProof);
      return AuthEnvelope.challenge(
        protocolVersion: _negotiatedProtocolVersion,
        peerId: localProfile.uid,
        identityPublicKey: localIdentity.publicKeyBase64Url,
        ephemeralPublicKey: localEphemeralPublicKey,
        nonce: encodeAuthBase64Url(_localNonce),
        peerNonceCommitment: hello.nonceCommitment,
        profileDigest: encodeAuthBase64Url(localProfile.canonicalDigest()),
        signature: signature,
        pairingRequired: pairingRequired,
        profile: localProfile.toJson(),
      );
    } on AuthHandshakeException {
      rethrow;
    } catch (_) {
      return _fail('invalid_hello');
    }
  }

  Future<void> receiveChallenge(AuthEnvelope challenge) async {
    _require(PeerSocketRole.client, PeerSocketPhase.awaitingChallenge);
    try {
      if (challenge.action != AuthAction.challenge) {
        _fail<void>('unexpected_action');
      }
      if (!_supportsProtocolVersion(challenge.protocolVersion)) {
        _fail<void>(
          challenge.protocolVersion < minimumProtocolVersion
              ? 'peer_upgrade_required'
              : 'local_upgrade_required',
        );
      }
      _negotiatedProtocolVersion = challenge.protocolVersion;
      final commitment = commitClientNonce(_localNonce);
      final echoed = decodeOptional32(challenge.peerNonceCommitment);
      if (echoed == null || !constantTimeEquals(echoed, commitment)) {
        _fail<void>('nonce_mismatch');
      }
      final remoteProfile = _decodeProfile(
        challenge,
        expectedProtocolVersion: challenge.protocolVersion,
      );
      if (remoteProfile.uid != challenge.peerId) {
        _fail<void>('profile_peer_mismatch');
      }
      if (intendedPeerId.isNotEmpty && remoteProfile.uid != intendedPeerId) {
        _fail<void>('wrong_intended_peer');
      }
      if (intendedPublicKeyHash.isNotEmpty &&
          identityPublicKeyHash(challenge.identityPublicKey!) !=
              intendedPublicKeyHash) {
        _fail<void>('wrong_intended_pkh');
      }
      final remoteIdentityPublicKey = challenge.identityPublicKey!;
      final remoteEphemeralPublicKey = AuthSessionKeys.parseEphemeralPublicKey(
        challenge.ephemeralPublicKey!,
      );
      final remoteNonce = decodeAuthBase64Url(
        challenge.nonce!,
        expectedLength: 32,
      );
      final localEphemeralPublicKey = await _continueAfter(
        AuthSessionKeys.publicKeyBase64Url(_localEphemeralKeyPair),
        PeerSocketPhase.awaitingChallenge,
      );
      final transcript = AuthTranscript.fromWire(
        protocolVersion: _negotiatedProtocolVersion,
        clientMinProtocolVersion: _clientMinProtocolVersion,
        clientMaxProtocolVersion: _clientMaxProtocolVersion,
        clientProfile: localProfile,
        serverProfile: remoteProfile,
        clientIdentityKey: localIdentity.publicKeyBase64Url,
        serverIdentityKey: remoteIdentityPublicKey,
        clientEphemeralKey: localEphemeralPublicKey,
        serverEphemeralKey: challenge.ephemeralPublicKey!,
        clientNonce: _localNonce,
        clientNonceCommitment: commitment,
        serverNonce: remoteNonce,
        intendedPkh: intendedPublicKeyHash,
        serverPairingRequired: challenge.pairingRequired!,
      );
      final valid = await _continueAfter(
        verifyDeviceSignature(
          publicKeyBase64Url: remoteIdentityPublicKey,
          message: transcript.challengeBytes(),
          signatureBase64Url: challenge.signature!,
        ),
        PeerSocketPhase.awaitingChallenge,
      );
      if (!valid) {
        _fail<void>('invalid_challenge_signature');
      }
      _remoteProfile = remoteProfile;
      _remoteIdentityPublicKey = remoteIdentityPublicKey;
      _remoteEphemeralPublicKey = remoteEphemeralPublicKey;
      _remoteNonce = remoteNonce;
      _transcript = transcript;
      _transition(
        PeerSocketPhase.awaitingChallenge,
        PeerSocketPhase.awaitingLocalApproval,
      );
    } on AuthHandshakeException {
      rethrow;
    } catch (_) {
      _fail<void>('invalid_challenge');
    }
  }

  Future<AuthEnvelope> createProof({String reason = 'approved'}) async {
    if (role != PeerSocketRole.client ||
        isClosed ||
        (phase != PeerSocketPhase.awaitingLocalApproval &&
            phase != PeerSocketPhase.awaitingResult) ||
        _transcript == null) {
      return _fail('unexpected_phase');
    }
    if (_proofCreated) {
      return _fail('duplicate_proof');
    }
    final expectedPhase = phase;
    _proofCreated = true;
    _localProofReason = reason;
    final signature = await _continueAfter(
      localIdentity.sign(_transcript!.proofBytes(reason: reason)),
      expectedPhase,
    );
    return AuthEnvelope.proof(
      protocolVersion: _negotiatedProtocolVersion,
      peerId: localProfile.uid,
      nonce: encodeAuthBase64Url(_localNonce),
      peerNonce: encodeAuthBase64Url(_remoteNonce!),
      profileDigest: encodeAuthBase64Url(localProfile.canonicalDigest()),
      signature: signature,
      reason: reason,
    );
  }

  Future<void> receiveProof(AuthEnvelope proof) async {
    _require(PeerSocketRole.server, PeerSocketPhase.awaitingProof);
    try {
      _requireEnvelope(proof, AuthAction.proof);
      // The revealed nonce is checked against the hello before anything is
      // computed from it.
      final revealed = decodeAuthBase64Url(proof.nonce!, expectedLength: 32);
      final transcript = _transcript!.revealClientNonce(revealed);
      if (transcript == null) {
        _fail<void>('nonce_commitment_mismatch');
      }
      if (proof.peerId != remotePeerId ||
          !constantTimeEquals(
            decodeAuthBase64Url(proof.peerNonce!, expectedLength: 32),
            _localNonce,
          ) ||
          !constantTimeEquals(
            decodeAuthBase64Url(proof.profileDigest, expectedLength: 32),
            _remoteProfile!.canonicalDigest(),
          )) {
        _fail<void>('proof_mismatch');
      }
      final valid = await _continueAfter(
        verifyDeviceSignature(
          publicKeyBase64Url: remoteIdentityPublicKey,
          message: transcript.proofBytes(reason: proof.reason!),
          signatureBase64Url: proof.signature!,
        ),
        PeerSocketPhase.awaitingProof,
      );
      if (!valid) {
        _fail<void>('invalid_proof_signature');
      }
      _transcript = transcript;
      _remoteNonce ??= revealed;
      _remoteProofReason = proof.reason!;
      _transition(
        PeerSocketPhase.awaitingProof,
        PeerSocketPhase.awaitingLocalApproval,
      );
    } on AuthHandshakeException {
      rethrow;
    } catch (_) {
      _fail<void>('invalid_proof');
    }
  }

  Future<AuthEnvelope> createApproval({
    required bool allow,
    required String reason,
  }) async {
    final expectedPhase = allow
        ? PeerSocketPhase.awaitingResult
        : PeerSocketPhase.awaitingLocalApproval;
    _require(PeerSocketRole.client, expectedPhase);
    if (!_approvalResolved ||
        _approvalAllowed != allow ||
        _transcript == null ||
        (allow && reason != _localProofReason)) {
      return _fail('approval_required');
    }
    final signature = await _continueAfter(
      localIdentity.sign(
        _transcript!.approvalBytes(allow: allow, reason: reason),
      ),
      expectedPhase,
    );
    return AuthEnvelope.approval(
      protocolVersion: _negotiatedProtocolVersion,
      peerId: localProfile.uid,
      nonce: encodeAuthBase64Url(_localNonce),
      peerNonce: encodeAuthBase64Url(_remoteNonce!),
      profileDigest: encodeAuthBase64Url(localProfile.canonicalDigest()),
      signature: signature,
      allow: allow,
      reason: reason,
    );
  }

  Future<bool> receiveApproval(AuthEnvelope approval) async {
    _require(PeerSocketRole.server, PeerSocketPhase.awaitingLocalApproval);
    try {
      _requireEnvelope(approval, AuthAction.approval);
      if (_remoteApprovalResolved) {
        return _fail('duplicate_approval');
      }
      if (approval.peerId != remotePeerId ||
          !constantTimeEquals(
            decodeAuthBase64Url(approval.nonce!, expectedLength: 32),
            _remoteNonce!,
          ) ||
          !constantTimeEquals(
            decodeAuthBase64Url(approval.peerNonce!, expectedLength: 32),
            _localNonce,
          ) ||
          !constantTimeEquals(
            decodeAuthBase64Url(approval.profileDigest, expectedLength: 32),
            _remoteProfile!.canonicalDigest(),
          )) {
        return _fail('approval_mismatch');
      }
      final valid = await _continueAfter(
        verifyDeviceSignature(
          publicKeyBase64Url: remoteIdentityPublicKey,
          message: _transcript!.approvalBytes(
            allow: approval.allow!,
            reason: approval.reason!,
          ),
          signatureBase64Url: approval.signature!,
        ),
        PeerSocketPhase.awaitingLocalApproval,
      );
      if (!valid) {
        return _fail('invalid_approval_signature');
      }
      if (approval.allow! && approval.reason != _remoteProofReason) {
        return _fail('approval_reason_mismatch');
      }
      _remoteApprovalResolved = true;
      _remoteApprovalAllowed = approval.allow!;
      _remoteApprovalReason = approval.reason!;
      return approval.allow!;
    } on AuthHandshakeException {
      rethrow;
    } catch (_) {
      return _fail('invalid_approval');
    }
  }

  bool resolveLocalApproval({required int generation, required bool allow}) {
    if (generation != connectionGeneration ||
        !_canResolveLocalApproval ||
        _approvalResolved) {
      return false;
    }
    _approvalResolved = true;
    _approvalAllowed = allow;
    if (role == PeerSocketRole.client && allow) {
      _transition(
        PeerSocketPhase.awaitingLocalApproval,
        PeerSocketPhase.awaitingResult,
      );
    }
    return true;
  }

  void Function(bool) guardApprovalCallback(void Function(bool) callback) {
    final generation = connectionGeneration;
    var delivered = false;
    return (allow) {
      if (delivered ||
          generation != connectionGeneration ||
          !_canDeliverPairingDecision ||
          isClosed) {
        return;
      }
      delivered = true;
      callback(allow);
    };
  }

  Future<AuthEnvelope> createResult({
    required bool allow,
    required String reason,
  }) async {
    _require(PeerSocketRole.server, PeerSocketPhase.awaitingLocalApproval);
    final decisionMatches = allow ? isMutuallyApproved : hasPairingRejection;
    if (!decisionMatches || _transcript == null) {
      return _fail('approval_result_mismatch');
    }
    final signature = await _continueAfter(
      localIdentity.sign(
        _transcript!.resultBytes(allow: allow, reason: reason),
      ),
      PeerSocketPhase.awaitingLocalApproval,
    );
    final result = AuthEnvelope.result(
      protocolVersion: _negotiatedProtocolVersion,
      peerId: localProfile.uid,
      nonce: encodeAuthBase64Url(_localNonce),
      peerNonce: encodeAuthBase64Url(_remoteNonce!),
      profileDigest: encodeAuthBase64Url(localProfile.canonicalDigest()),
      signature: signature,
      allow: allow,
      reason: reason,
    );
    _completePairingResolution();
    if (allow) {
      _authenticationApproved = true;
    }
    return result;
  }

  Future<bool> receiveResult(AuthEnvelope result) async {
    if (role != PeerSocketRole.client ||
        isClosed ||
        (phase != PeerSocketPhase.awaitingLocalApproval &&
            phase != PeerSocketPhase.awaitingResult)) {
      return _fail('unexpected_phase');
    }
    final expectedPhase = phase;
    try {
      _requireEnvelope(result, AuthAction.result);
      if (result.peerId != remotePeerId ||
          !constantTimeEquals(
            decodeAuthBase64Url(result.nonce!, expectedLength: 32),
            _remoteNonce!,
          ) ||
          !constantTimeEquals(
            decodeAuthBase64Url(result.peerNonce!, expectedLength: 32),
            _localNonce,
          ) ||
          !constantTimeEquals(
            decodeAuthBase64Url(result.profileDigest, expectedLength: 32),
            _remoteProfile!.canonicalDigest(),
          )) {
        return _fail('result_mismatch');
      }
      final valid = await _continueAfter(
        verifyDeviceSignature(
          publicKeyBase64Url: remoteIdentityPublicKey,
          message: _transcript!.resultBytes(
            allow: result.allow!,
            reason: result.reason!,
          ),
          signatureBase64Url: result.signature!,
        ),
        expectedPhase,
      );
      if (!valid) {
        return _fail('invalid_result_signature');
      }
      _completePairingResolution();
      if (!result.allow!) {
        close();
        return false;
      }
      if (expectedPhase != PeerSocketPhase.awaitingResult ||
          !_approvalResolved ||
          !_approvalAllowed) {
        return _fail('approval_required');
      }
      _authenticationApproved = true;
      return true;
    } on AuthHandshakeException {
      rethrow;
    } catch (_) {
      return _fail('invalid_result');
    }
  }

  Future<bool> commitAuthentication({
    required int generation,
    required Future<void> Function() persistIdentity,
    required Future<void> Function() registerPeer,
  }) async {
    final expectedPhase = role == PeerSocketRole.server
        ? PeerSocketPhase.awaitingLocalApproval
        : PeerSocketPhase.awaitingResult;
    if (generation != connectionGeneration ||
        isClosed ||
        phase != expectedPhase ||
        !_authenticationApproved ||
        _authenticationCommitted) {
      return false;
    }
    _authenticationCommitted = true;
    try {
      await _continueAfter(persistIdentity(), expectedPhase);
      await _enableCodec(expectedPhase);
      await _continueAfter(registerPeer(), expectedPhase);
      _transition(expectedPhase, PeerSocketPhase.authenticated);
      _handshakeTimer.cancel();
      return true;
    } catch (_) {
      close();
      rethrow;
    }
  }

  void close() {
    if (_closed) {
      return;
    }
    _closed = true;
    phase = PeerSocketPhase.closing;
    _handshakeTimer.cancel();
    _outboundQueue?.abort();
    _codec?.close();
    _codec = null;
    _clearMediaKeys();
    _localEphemeralKeyPair.destroy();
    _localNonce.fillRange(0, _localNonce.length, 0);
    _remoteNonce?.fillRange(0, _remoteNonce!.length, 0);
    _remoteNonce = null;
    _transcript = null;
    _completePairingResolution();
    _closedCompleter.complete();
  }

  void _completePairingResolution() {
    if (!_pairingResolvedCompleter.isCompleted) {
      _pairingResolvedCompleter.complete();
    }
  }

  Future<void> _enableCodec(PeerSocketPhase expectedPhase) async {
    final keys = await AuthSessionKeys.derive(
      localEphemeralKeyPair: _localEphemeralKeyPair,
      remoteEphemeralPublicKey: _remoteEphemeralPublicKey!,
      transcriptHash: _transcript!.transcriptHash(),
    );
    Uint8List? sendMediaBytes;
    Uint8List? receiveMediaBytes;
    AuthenticatedFrameCodec? unattachedCodec;
    try {
      _requirePhase(expectedPhase);
      final nextCodec = role == PeerSocketRole.client
          ? await AuthenticatedFrameCodec.create(
              sendKey: keys.clientToServerChat,
              receiveKey: keys.serverToClientChat,
            )
          : await AuthenticatedFrameCodec.create(
              sendKey: keys.serverToClientChat,
              receiveKey: keys.clientToServerChat,
            );
      unattachedCodec = nextCodec;
      _requirePhase(expectedPhase);
      final sendMediaKey = role == PeerSocketRole.client
          ? keys.clientToServerMedia
          : keys.serverToClientMedia;
      final receiveMediaKey = role == PeerSocketRole.client
          ? keys.serverToClientMedia
          : keys.clientToServerMedia;
      sendMediaBytes = Uint8List.fromList(await sendMediaKey.extractBytes());
      receiveMediaBytes = Uint8List.fromList(
        await receiveMediaKey.extractBytes(),
      );
      _requirePhase(expectedPhase);
      _codec = nextCodec;
      _mediaSendKey = sendMediaBytes;
      _mediaReceiveKey = receiveMediaBytes;
      unattachedCodec = null;
      sendMediaBytes = null;
      receiveMediaBytes = null;
    } finally {
      sendMediaBytes?.fillRange(0, sendMediaBytes.length, 0);
      receiveMediaBytes?.fillRange(0, receiveMediaBytes.length, 0);
      unattachedCodec?.close();
      keys.destroy();
    }
  }

  void _clearMediaKeys() {
    _mediaSendKey?.fillRange(0, _mediaSendKey!.length, 0);
    _mediaReceiveKey?.fillRange(0, _mediaReceiveKey!.length, 0);
    _mediaSendKey = null;
    _mediaReceiveKey = null;
  }

  T _withMediaKey<T>(Uint8List? source, T Function(Uint8List key) action) {
    if (!isAuthenticated || source == null) {
      throw const AuthHandshakeException('media_key_missing');
    }
    final scopedKey = Uint8List.fromList(source);
    try { return action(scopedKey); } finally { scopedKey.fillRange(0, scopedKey.length, 0); }
  }

  Future<T> _withMediaKeyAsync<T>(
    Uint8List? source, Future<T> Function(Uint8List key) action,
  ) async {
    if (!isAuthenticated || source == null) {
      throw const AuthHandshakeException('media_key_missing');
    }
    final scopedKey = Uint8List.fromList(source);
    try { return await action(scopedKey); } finally { scopedKey.fillRange(0, scopedKey.length, 0); }
  }

  WirePeerProfile _decodeProfile(
    AuthEnvelope envelope, {
    required int expectedProtocolVersion,
  }) {
    final profileJson = envelope.profile;
    if (profileJson == null) {
      return _fail('missing_profile');
    }
    final profile = WirePeerProfile.fromJson(profileJson);
    if (profile.protocolVersion != expectedProtocolVersion) {
      return _fail('upgrade_required');
    }
    final claimedDigest = decodeAuthBase64Url(
      envelope.profileDigest,
      expectedLength: 32,
    );
    if (!constantTimeEquals(claimedDigest, profile.canonicalDigest())) {
      return _fail('profile_digest_mismatch');
    }
    return profile;
  }

  void _require(PeerSocketRole expectedRole, PeerSocketPhase expectedPhase) {
    if (role != expectedRole) {
      _fail<void>('unexpected_phase');
    }
    _requirePhase(expectedPhase);
  }

  void _requirePhase(PeerSocketPhase expectedPhase) {
    if (isClosed) {
      throw const AuthHandshakeException('session_closed');
    }
    if (phase != expectedPhase) {
      _fail<void>('unexpected_phase');
    }
  }

  Future<T> _continueAfter<T>(
    Future<T> operation,
    PeerSocketPhase expectedPhase,
  ) async {
    final result = await operation;
    _requirePhase(expectedPhase);
    return result;
  }

  void _transition(PeerSocketPhase expectedPhase, PeerSocketPhase nextPhase) {
    _requirePhase(expectedPhase);
    phase = nextPhase;
  }

  void _requireEnvelope(AuthEnvelope envelope, AuthAction action) {
    if (envelope.action != action ||
        envelope.protocolVersion != _negotiatedProtocolVersion) {
      _fail<void>(
        envelope.protocolVersion == _negotiatedProtocolVersion
            ? 'unexpected_action'
            : 'upgrade_required',
      );
    }
  }

  void _selectIncomingProtocolRange(int remoteMin, int remoteMax) {
    if (remoteMax < minimumProtocolVersion) {
      _fail<void>('peer_upgrade_required');
    }
    if (remoteMin > protocolVersion) {
      _fail<void>('local_upgrade_required');
    }
    _clientMinProtocolVersion = remoteMin;
    _clientMaxProtocolVersion = remoteMax;
    _negotiatedProtocolVersion = math.min(protocolVersion, remoteMax);
  }

  Never _fail<T>(String code) {
    close();
    throw AuthHandshakeException(code);
  }
}
