part of 'audio_media_isolate.dart';

// What the main isolate answers the audio isolate besides its commands:
// whether a token is good (the token table lives in the main isolate), and
// how long the sound lanes wait (for transfers there to give way).

class _PendingClaim {
  _PendingClaim(this.claim, this.sessionId, this.token, this.expires);

  final SessionUpgradeClaim claim;
  final String sessionId;
  final String token;
  final Timer expires;
}

extension on _PendingClaim {
  void _release() {
    expires.cancel();
    claim.destroy();
  }
}

/// Token checks for the audio isolate's own media port.
extension _ClaimAnswers on _IsolateClient {
  void _lookupClaim(_ClaimLookup lookup) {
    final broker = _media._manager.claimBroker;
    final claim = broker?.lookup(
      sessionId: lookup.sessionId,
      token: lookup.token,
      remoteAddress: lookup.remoteAddress,
    );
    final sendKey = claim != null && claim.reverse
        ? broker?.sendKeyFor(claim)
        : null;
    if (claim != null && claim.reverse && sendKey == null) claim.destroy();
    if (claim == null || claim.isDestroyed) {
      send(_ClaimAnswer(lookup.requestId, null));
      return;
    }
    // Released if the proof never comes.
    final expires = Timer(const Duration(seconds: 10), () {
      _claims.remove(lookup.requestId)?._release();
    });
    _claims[lookup.requestId] = _PendingClaim(
      claim,
      lookup.sessionId,
      lookup.token,
      expires,
    );
    send(
      _ClaimAnswer(
        lookup.requestId,
        claim.withMediaPacketContext(
          (mediaMacKey, channelBinding) => _ClaimData(
            namespace: claim.namespace,
            sessionId: claim.sessionId,
            peerId: claim.peerId,
            connectionGeneration: claim.connectionGeneration,
            mediaMacKey: Uint8List.fromList(mediaMacKey),
            channelBinding: Uint8List.fromList(channelBinding),
            sendKey: sendKey,
          ),
        ),
      ),
    );
  }

  void _consumeClaim(int requestId) {
    final pending = _claims.remove(requestId);
    if (pending == null) {
      send(_ConsumeAnswer(requestId, false));
      return;
    }
    final consumed = _media._manager.claimBroker?.consume(
      sessionId: pending.sessionId,
      token: pending.token,
      expected: pending.claim,
    );
    pending._release();
    consumed?.destroy();
    send(_ConsumeAnswer(requestId, consumed != null));
  }
}
