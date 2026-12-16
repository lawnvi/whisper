import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:whisper/helper/helper.dart';
import 'package:whisper/helper/local.dart';
import 'package:whisper/helper/privacy_log.dart';
import 'package:whisper/remote_input/remote_input_controller_watch.dart';
import 'package:whisper/remote_input/remote_input_failure_reason.dart';
import 'package:whisper/remote_input/remote_input_key_translation.dart';
import 'package:whisper/remote_input/remote_input_layout.dart';
import 'package:whisper/remote_input/remote_input_lifecycle.dart';
import 'package:whisper/remote_input/remote_input_manager.dart';
import 'package:whisper/remote_input/remote_input_packet_transport.dart';
import 'package:whisper/remote_input/remote_input_platform.dart';
import 'package:whisper/remote_input/remote_input_protocol.dart';
import 'package:whisper/remote_input/remote_input_runtime_state.dart';
import 'package:whisper/remote_input/remote_clipboard_paste_watch.dart';
import 'package:whisper/remote_input/remote_clipboard_transfer.dart';
import 'package:whisper/remote_input/realtime/remote_input_realtime.dart';
import 'package:whisper/remote_input/remote_input_scroll.dart';
import 'package:whisper/remote_input/remote_input_sink_pipeline.dart';
import 'package:whisper/socket/media_channel_dial.dart';

export 'package:whisper/remote_input/remote_input_runtime_state.dart';

typedef RemoteInputControlSender =
    void Function(RemoteInputControlMessage control);
typedef RemoteInputTransportFactory =
    Future<RemoteInputPacketTransport> Function(Uri uri);
typedef RemoteInputKeyTranslatorFactory =
    RemoteInputKeyTranslator Function(RemoteInputPlatformKind platform);
typedef RemoteInputPlatformKindProvider = RemoteInputPlatformKind Function();
typedef RemoteInputScrollMultiplierProvider = Future<double> Function();
typedef RemoteClipboardPastePreparer =
    Future<RemoteClipboardPasteResult> Function({
      required String peerId,
      required String sessionId,
    });

/// A paste that could not wait for its files: true once they are here and
/// it should go ahead (see `RemoteClipboardPasteWatch.follow`).
typedef RemoteClipboardPasteDeferrer =
    Future<bool> Function({
      required String sessionId,
      required Future<RemoteClipboardPasteResult> pending,
      required Future<Object?> front,
      Future<PasteFolder?>? folder,
    });

class RemoteInputCoordinator extends ChangeNotifier {
  RemoteInputCoordinator({
    RemoteInputManager? manager,
    RemoteInputPlatform? platform,
    RemoteInputTransportFactory? transportFactory,
    RemoteInputKeyTranslatorFactory? keyTranslatorFactory,
    RemoteInputPlatformKindProvider? platformKindProvider,
    RemoteInputScrollMultiplierProvider? scrollMultiplierProvider,
    RemoteClipboardPastePreparer? remoteClipboardPastePreparer,
    RemoteClipboardSessionCleaner? remoteClipboardSessionCleaner,
    Duration nativeInjectionTimeout = const Duration(seconds: 2),
    this.controllerQuietFor = const Duration(seconds: 3),
  }) : _manager = manager ?? RemoteInputManager.shared,
       _platform = platform ?? RemoteInputPlatform(),
       _transportFactory = transportFactory,
       _keyTranslatorFactory =
           keyTranslatorFactory ??
           ((platform) => RemoteInputKeyTranslator(targetPlatform: platform)),
       _platformKindProvider =
           platformKindProvider ?? currentRemoteInputPlatformKind,
       _scrollMultiplierProvider =
           scrollMultiplierProvider ??
           LocalSetting().remoteInputScrollMultiplier,
       _remoteClipboardPastePreparer = remoteClipboardPastePreparer,
       _nativeInjectionTimeout = nativeInjectionTimeout,
       assert(nativeInjectionTimeout.inMicroseconds > 0) {
    if (remoteClipboardSessionCleaner != null) {
      _manager.configureSessionCleanup(remoteClipboardSessionCleaner);
    }
  }

  static final RemoteInputCoordinator shared = RemoteInputCoordinator();
  static const int _packetTraceLimit = 8;
  static const int maxPendingInjectionItems =
      RemoteInputSinkPipeline.maxPendingItems;
  static const int maxPendingInjectionBytes =
      RemoteInputSinkPipeline.maxPendingBytes;

  final RemoteInputManager _manager;
  final RemoteInputPlatform _platform;
  final RemoteInputTransportFactory? _transportFactory;
  final RemoteInputKeyTranslatorFactory _keyTranslatorFactory;
  final RemoteInputPlatformKindProvider _platformKindProvider;
  final RemoteInputScrollMultiplierProvider _scrollMultiplierProvider;
  final Duration _nativeInjectionTimeout;

  /// See [RemoteInputControllerWatch.quietFor].
  final Duration controllerQuietFor;
  RemoteInputControllerWatch? _controllerWatch;
  RemoteClipboardPastePreparer? _remoteClipboardPastePreparer;
  RemoteClipboardPasteDeferrer? _remoteClipboardPasteDeferrer;

  RemoteInputRuntimeState _state = const RemoteInputRuntimeState.idle();
  late final RemoteInputLifecycleOwner _lifecycle = _manager.lifecycle
      .createOwner(cleanup: _disposeLocal);
  RemoteInputControlSender? _sendControl;
  RemoteInputPacketCallback? _packetHandler;
  void Function(String sessionId)? _sessionClosedHandler;
  RemoteInputPacketTransport? _transport;

  /// The controlled side's session: what it does with each packet.
  RemoteInputSink? _sink;
  StreamSubscription<RemoteInputPacketFrame>? _inputSubscription;
  StreamSubscription<PlatformRemoteInputRelease>? _releaseSubscription;
  StreamSubscription<PlatformRemoteInputError>? _errorSubscription;
  StreamSubscription<PlatformRemoteInputDiagnostic>? _diagnosticSubscription;
  StreamSubscription<void>? _transportDoneSubscription;
  int _latestSourceInputSequence = 0;
  int _latestSourceActivationSequence = 0;
  int _latestManualSequence = 0;
  int _sourcePacketTraceCount = 0;
  double _scrollMultiplier = 1.0;
  RemoteInputControlMessage? _sinkControlMessage;

  RemoteInputMode _mode = RemoteInputMode.edgeTraversal;
  Timer? _manualHeartbeat;
  Timer? _manualDeadline;
  Completer<bool>? _pendingText;
  int _pendingTextSequence = 0;
  bool get isManual => _mode == RemoteInputMode.manual;
  bool get isSendingText => _pendingText != null;

  RemoteInputRuntimeState get state => _state;
  RemoteInputPlatform get platform => _platform;

  void _watchController(String sessionId) {
    _controllerWatch?.cancel();
    _controllerWatch = RemoteInputControllerWatch(
      laneHealthy: () => _manager.controllerLaneHealthy(sessionId),
      controlled: () =>
          _state.sessionId == sessionId &&
          _state.status == RemoteInputRuntimeStatus.active,
      onGone: () {
        if (_state.sessionId != sessionId) return;
        _trace(
          RemoteInputDiagnosticKind.transportClosed,
          role: RemoteInputRuntimeRole.sink,
          reason: RemoteInputFailureReason.transport,
        );
        // As when the WebSocket closes: stopping lets go of every key and
        // button held here.
        unawaited(stopLocal());
      },
      quietFor: controllerQuietFor,
    );
  }

  void _armManualDeadline(Duration duration) {
    _manualDeadline?.cancel();
    final sessionId = _state.sessionId;
    _manualDeadline = Timer(duration, () {
      if (!isManual || _state.sessionId != sessionId) {
        return;
      }
      final sender = _sendControl;
      unawaited(
        sender == null ? stopLocal() : stopSharing(sendControl: sender),
      );
    });
  }

  int sendManualInput(
    RemoteInputEventType type,
    Map<String, dynamic> payload,
  ) => _sendManualPacket(type, payload);

  int _sendManualPacket(
    RemoteInputEventType type,
    Map<String, dynamic> payload, {
    bool textTransaction = false,
  }) {
    if (!isManual ||
        !_state.isActive ||
        _state.role != RemoteInputRuntimeRole.source ||
        _transport == null ||
        (isSendingText &&
            !textTransaction &&
            type != RemoteInputEventType.heartbeat)) {
      return 0;
    }
    final packet = RemoteInputPacketFrame(
      sessionId: _state.sessionId,
      sequence: ++_latestSourceInputSequence,
      timestampMicros: DateTime.now().microsecondsSinceEpoch,
      eventType: type,
      payload: Uint8List.fromList(utf8.encode(jsonEncode(payload))),
    );
    _validateManualPacket(packet);
    try {
      _transport!.send(packet);
    } catch (_) {
      unawaited(stopLocal());
      return 0;
    }
    return packet.sequence;
  }

  Future<bool> sendManualText(String text) async {
    if (isSendingText || text.isEmpty || utf8.encode(text).length > 4096) {
      return false;
    }
    // Install the result listener before sending; a fake or local transport may
    // reply synchronously. Only heartbeat packets may pass this transaction.
    final pending = Completer<bool>();
    _pendingText = pending;
    _pendingTextSequence = _latestSourceInputSequence + 1;
    final sequence = _sendManualPacket(RemoteInputEventType.textCommit, {
      'text': text,
    }, textTransaction: true);
    if (sequence == 0) {
      _pendingText = null;
      return false;
    }
    notifyListeners();
    try {
      return await pending.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () => false,
      );
    } finally {
      if (identical(_pendingText, pending)) {
        _pendingText = null;
        notifyListeners();
      }
    }
  }

  void _validateManualPacket(RemoteInputPacketFrame packet) {
    final value = jsonDecode(utf8.decode(packet.payload));
    if (value is! Map<String, dynamic>) {
      throw const FormatException('invalid manual input');
    }
    bool finite(String key) =>
        value[key] is num && (value[key] as num).isFinite;
    final valid = switch (packet.eventType) {
      RemoteInputEventType.heartbeat => value.isEmpty,
      RemoteInputEventType.mouseMove =>
        finite('deltaX') &&
            finite('deltaY') &&
            value['activeStart'] != true &&
            !value.containsKey('buttons'),
      RemoteInputEventType.mouseWheel =>
        finite('scrollDeltaX') &&
            finite('scrollDeltaY') &&
            (value['scrollUnit'] == 'pixel' || value['scrollUnit'] == 'wheel'),
      RemoteInputEventType.mouseButton =>
        (value['button'] == 0 || value['button'] == 1) && value['down'] is bool,
      RemoteInputEventType.key =>
        value['macKeyCode'] is int &&
            (value['macKeyCode'] as int) >= 0 &&
            (value['macKeyCode'] as int) < 128 &&
            value['down'] is bool,
      RemoteInputEventType.textCommit =>
        value['text'] is String &&
            (value['text'] as String).isNotEmpty &&
            utf8.encode(value['text'] as String).length <= 4096,
      _ => false,
    };
    if (!valid) throw const FormatException('invalid manual input payload');
  }

  void configureRemoteClipboard({
    required RemoteClipboardPastePreparer preparePaste,
    required RemoteClipboardSessionCleaner clearSession,
    RemoteClipboardPasteDeferrer? deferPaste,
  }) {
    _remoteClipboardPastePreparer = preparePaste;
    _remoteClipboardPasteDeferrer = deferPaste;
    _manager.configureSessionCleanup(clearSession);
  }

  @visibleForTesting
  int get debugPendingInjectionItems => switch (_sink) {
    RemoteInputSinkPipeline(:final retainedItems) => retainedItems,
    _ => 0,
  };

  @visibleForTesting
  int get debugPendingInjectionBytes => switch (_sink) {
    RemoteInputSinkPipeline(:final retainedBytes) => retainedBytes,
    _ => 0,
  };

  void updateScrollMultiplier(double multiplier) {
    _scrollMultiplier = RemoteInputScrollNormalizer.clampMultiplier(multiplier);
    _sink?.scrollMultiplier = _scrollMultiplier;
  }

  Future<RemoteInputTopology> displayTopology() {
    return _platform.displayTopology();
  }

  bool get _hasLiveSession =>
      _state.status != RemoteInputRuntimeStatus.idle &&
      _state.status != RemoteInputRuntimeStatus.failed;

  bool get _shouldTraceLifecycle =>
      !kReleaseMode ||
      Platform.environment['WHISPER_REMOTE_INPUT_TRACE'] == '1';

  bool get _shouldTracePackets =>
      Platform.environment['WHISPER_REMOTE_INPUT_TRACE'] == '1';

  void _trace(
    RemoteInputDiagnosticKind kind, {
    RemoteInputRuntimeStatus? state,
    RemoteInputRuntimeRole? role,
    RemoteInputControlAction? action,
    RemoteInputTraceDirection? direction,
    RemoteInputFailureReason? reason,
    bool? allowed,
    bool? enabled,
    int? count,
    Object? localError,
  }) {
    if (!_shouldTraceLifecycle) return;
    privacyLog.event(PrivacyEvent.remoteInputDiagnostic, <PrivacyField, Object>{
      PrivacyField.kind: kind,
      if (state != null) PrivacyField.state: state,
      if (role != null) PrivacyField.role: role,
      if (action != null) PrivacyField.action: action,
      if (direction != null) PrivacyField.direction: direction,
      if (reason != null) PrivacyField.reason: reason,
      if (allowed != null) PrivacyField.allowed: allowed,
      if (enabled != null) PrivacyField.enabled: enabled,
      if (count != null) PrivacyField.count: count,
      if (localError != null)
        PrivacyField.errorType: privacyLog.errorType(localError),
    });
  }

  Future<void> startSharingToConnectedPeer({
    required String sourcePeerId,
    required String sinkPeerId,
    required String sinkHost,
    required int sinkPort,
    RemoteInputEdge? layoutEdge,
    RemoteInputMode mode = RemoteInputMode.edgeTraversal,
    required String releaseHotkey,
    required bool isMutuallyTrusted,
    required bool remoteCanInject,
    required RemoteInputControlSender sendControl,
    String sourceDisplayId = '',
    RemoteInputEdge? sourceEdge,
    int sourceSegmentStart = 0,
    int sourceSegmentEnd = 0,
    String sinkDisplayId = '',
    RemoteInputEdge? sinkEdge,
    int sinkSegmentStart = 0,
    int sinkSegmentEnd = 0,
    List<RemoteInputEdgeMapping> edgeMappings =
        const <RemoteInputEdgeMapping>[],
  }) async {
    _trace(
      RemoteInputDiagnosticKind.startRequested,
      state: _state.status,
      role: _state.role,
      allowed: isMutuallyTrusted,
      enabled: remoteCanInject,
    );
    if (!isMutuallyTrusted || !remoteCanInject) {
      if (_hasLiveSession) throw const RemoteInputBusyException();
      final failureReason = !isMutuallyTrusted
          ? RemoteInputFailureReason.trustRequired
          : RemoteInputFailureReason.unsupported;
      _trace(
        RemoteInputDiagnosticKind.startRejected,
        reason: failureReason,
        allowed: isMutuallyTrusted,
        enabled: remoteCanInject,
      );
      _setState(
        RemoteInputRuntimeState(
          status: RemoteInputRuntimeStatus.failed,
          role: RemoteInputRuntimeRole.none,
          peerId: sinkPeerId,
          errorMessage: failureReason.name,
        ),
      );
      return;
    }

    final generation = await _lifecycle.start();
    if (generation == null) return;
    _mode = mode;
    _sendControl = sendControl;

    final offer = _manager.createOffer(
      sourcePeerId: sourcePeerId,
      sinkPeerId: sinkPeerId,
      layoutEdge: layoutEdge,
      releaseHotkey: releaseHotkey,
      mode: mode,
      sourcePlatform: mode == RemoteInputMode.manual
          ? 'android'
          : _platformKindProvider().name,
      sourceDisplayId: sourceDisplayId,
      sourceEdge: sourceEdge,
      sourceSegmentStart: sourceSegmentStart,
      sourceSegmentEnd: sourceSegmentEnd,
      sinkDisplayId: sinkDisplayId,
      sinkEdge: sinkEdge,
      sinkSegmentStart: sinkSegmentStart,
      sinkSegmentEnd: sinkSegmentEnd,
      edgeMappings: edgeMappings,
      remoteClipboardV1:
          mode == RemoteInputMode.edgeTraversal &&
          _platformKindProvider() != RemoteInputPlatformKind.unknown,
    );
    _setState(
      RemoteInputRuntimeState(
        status: RemoteInputRuntimeStatus.offering,
        role: RemoteInputRuntimeRole.source,
        sessionId: offer.sessionId,
        peerId: sinkPeerId,
      ),
    );
    _trace(RemoteInputDiagnosticKind.offerCreated);
    if (generation != _lifecycle.generation) return;
    try {
      sendControl(offer);
      if (isManual) _armManualDeadline(const Duration(seconds: 5));
    } catch (_) {
      await stopLocal();
      rethrow;
    }
  }

  Future<void> handleControlMessage(
    RemoteInputControlMessage message, {
    required String localPeerId,
    required String remoteHost,
    required int remotePort,
    required bool isMutuallyTrusted,
    required bool localCanInject,
    required RemoteInputControlSender sendControl,
    String remotePlatform = '',
    Uint8List? mediaSendKey,
  }) async {
    _trace(
      RemoteInputDiagnosticKind.controlReceived,
      action: message.action,
      state: _state.status,
      role: _state.role,
      allowed: isMutuallyTrusted,
      enabled: localCanInject,
    );
    switch (message.action) {
      case RemoteInputControlAction.textResult:
        if (isManual &&
            _state.role == RemoteInputRuntimeRole.source &&
            message.mode == _mode &&
            message.sessionId == _state.sessionId &&
            message.sinkPeerId == _state.peerId &&
            message.textSequence == _pendingTextSequence) {
          final pending = _pendingText;
          if (pending != null && !pending.isCompleted) {
            pending.complete(message.textSucceeded);
          }
        }
        break;
      case RemoteInputControlAction.offer:
        await _handleOffer(
          message,
          localPeerId: localPeerId,
          isMutuallyTrusted: isMutuallyTrusted,
          localCanInject: localCanInject,
          sendControl: sendControl,
          remotePlatform: remotePlatform,
        );
        break;
      case RemoteInputControlAction.accept:
        await _handleAccept(
          message,
          localPeerId: localPeerId,
          remoteHost: remoteHost,
          remotePort: remotePort,
          sendControl: sendControl,
          mediaSendKey: mediaSendKey,
        );
        break;
      case RemoteInputControlAction.release:
        await _handleRelease(message);
        break;
      case RemoteInputControlAction.routes:
        await _handleRoutes(message);
        break;
      // Answered by the server before it gets here.
      case RemoteInputControlAction.dialBack:
        break;
      case RemoteInputControlAction.stop:
        _trace(
          RemoteInputDiagnosticKind.controlStopped,
          action: message.action,
        );
        _manager.handleControlMessage(message);
        if (_state.sessionId == message.sessionId) {
          await stopLocal();
        }
        break;
      case RemoteInputControlAction.reject:
      case RemoteInputControlAction.error:
        final failureReason = remoteInputFailureReasonFromWire(
          message.errorMessage,
        );
        _trace(RemoteInputDiagnosticKind.controlError, reason: failureReason);
        _manager.handleControlMessage(message);
        if (_state.sessionId == message.sessionId) {
          final peerId = _state.peerId;
          final stopping = stopLocal();
          final generation = _lifecycle.generation;
          await stopping;
          if (generation != _lifecycle.generation) return;
          _setState(
            RemoteInputRuntimeState(
              status: RemoteInputRuntimeStatus.failed,
              role: RemoteInputRuntimeRole.none,
              sessionId: message.sessionId,
              peerId: peerId,
              errorMessage: failureReason.name,
            ),
          );
        }
        break;
    }
  }

  Future<void> _handleRoutes(RemoteInputControlMessage message) async {
    final generation = _lifecycle.generation;
    final current = _sinkControlMessage;
    if (isManual) return;
    if (_state.role != RemoteInputRuntimeRole.sink ||
        _state.sessionId != message.sessionId ||
        current == null ||
        message.sourcePeerId != current.sourcePeerId ||
        message.sinkPeerId != current.sinkPeerId ||
        message.workspaceRevision <= current.workspaceRevision) {
      return;
    }
    await _platform.updateInjectionRoutes(
      sessionId: message.sessionId,
      edgeMappings: message.edgeMappings,
    );
    if (generation != _lifecycle.generation) return;
    _sinkControlMessage = message;
    _sink?.routing = message;
    _manager.handleControlMessage(message);
  }

  Future<void> stopSharing({required RemoteInputControlSender sendControl}) {
    _sendControl = sendControl;
    return _lifecycle.stop(notifyPeer: true);
  }

  Future<void> stopLocal() => _lifecycle.stop();

  Future<void> _disposeLocal(bool notifyPeer) async {
    final current = _state;
    final wasManual = isManual;
    _manualHeartbeat?.cancel();
    _manualDeadline?.cancel();
    _controllerWatch?.cancel();
    _manualHeartbeat = null;
    _manualDeadline = null;
    _controllerWatch = null;
    final pendingText = _pendingText;
    _pendingText = null;
    if (pendingText != null && !pendingText.isCompleted) {
      pendingText.complete(false);
    }
    final sender = _sendControl;
    _sendControl = null;
    _trace(
      RemoteInputDiagnosticKind.stopped,
      state: current.status,
      role: current.role,
    );
    final transport = _transport;
    _transport = null;
    _sink?.close();
    _sink = null;
    _latestSourceInputSequence = 0;
    _latestSourceActivationSequence = 0;
    _latestManualSequence = 0;
    _sinkControlMessage = null;
    if (identical(_manager.onPacket, _packetHandler)) {
      _manager.onPacket = null;
    }
    if (identical(_manager.onSessionClosed, _sessionClosedHandler)) {
      _manager.onSessionClosed = null;
    }
    _packetHandler = null;
    _sessionClosedHandler = null;
    final cancellations = [
      if (_inputSubscription != null) _inputSubscription!.cancel(),
      if (_releaseSubscription != null) _releaseSubscription!.cancel(),
      if (_errorSubscription != null) _errorSubscription!.cancel(),
      if (_diagnosticSubscription != null) _diagnosticSubscription!.cancel(),
      if (_transportDoneSubscription != null)
        _transportDoneSubscription!.cancel(),
    ];
    _inputSubscription = null;
    _releaseSubscription = null;
    _errorSubscription = null;
    _diagnosticSubscription = null;
    _transportDoneSubscription = null;
    // Invalidate the session before any cleanup yields to a pending start.
    _setState(const RemoteInputRuntimeState.idle());
    if (current.sessionId.isNotEmpty) {
      final session = _manager.session(current.sessionId);
      if (notifyPeer && sender != null && session != null) {
        cancellations.add(
          Future<void>.sync(
            () => sender(
              RemoteInputControlMessage(
                action: RemoteInputControlAction.stop,
                mode: session.mode,
                sessionId: session.sessionId,
                sourcePeerId: session.sourcePeerId,
                sinkPeerId: session.sinkPeerId,
              ),
            ),
          ),
        );
      }
      cancellations.add(_manager.stopSession(current.sessionId));
      if (current.role == RemoteInputRuntimeRole.source && !wasManual) {
        cancellations.add(_platform.stopCapture(sessionId: current.sessionId));
      }
      if (current.role == RemoteInputRuntimeRole.sink) {
        cancellations.add(
          _platform.stopInjection(sessionId: current.sessionId),
        );
      }
    }
    if (transport != null) cancellations.add(transport.close());
    await Future.wait(cancellations);
  }

  Future<void> _handleOffer(
    RemoteInputControlMessage offer, {
    required String localPeerId,
    required bool isMutuallyTrusted,
    required bool localCanInject,
    required RemoteInputControlSender sendControl,
    String remotePlatform = '',
  }) async {
    if (offer.sinkPeerId != localPeerId) {
      _trace(RemoteInputDiagnosticKind.offerIgnored);
      return;
    }
    if (!isMutuallyTrusted || !localCanInject) {
      final failureReason = !isMutuallyTrusted
          ? RemoteInputFailureReason.trustRequired
          : RemoteInputFailureReason.injection;
      _trace(
        RemoteInputDiagnosticKind.offerRejected,
        reason: failureReason,
        allowed: isMutuallyTrusted,
        enabled: localCanInject,
      );
      sendControl(
        RemoteInputControlMessage(
          action: RemoteInputControlAction.reject,
          mode: offer.mode,
          sessionId: offer.sessionId,
          sourcePeerId: offer.sourcePeerId,
          sinkPeerId: offer.sinkPeerId,
          errorMessage: failureReason.name,
        ),
      );
      return;
    }
    if (_hasLiveSession && _state.sessionId == offer.sessionId) return;
    if (!_lifecycle.canStart || _hasLiveSession) {
      _trace(
        RemoteInputDiagnosticKind.offerBusy,
        state: _state.status,
        role: _state.role,
        reason: RemoteInputFailureReason.busy,
      );
      sendControl(
        RemoteInputControlMessage(
          action: RemoteInputControlAction.reject,
          mode: offer.mode,
          sessionId: offer.sessionId,
          sourcePeerId: offer.sourcePeerId,
          sinkPeerId: offer.sinkPeerId,
          errorMessage: RemoteInputFailureReason.busy.name,
        ),
      );
      return;
    }

    final int? generation;
    try {
      generation = await _lifecycle.start();
    } on RemoteInputBusyException {
      sendControl(
        RemoteInputControlMessage(
          action: RemoteInputControlAction.reject,
          mode: offer.mode,
          sessionId: offer.sessionId,
          sourcePeerId: offer.sourcePeerId,
          sinkPeerId: offer.sinkPeerId,
          errorMessage: RemoteInputFailureReason.busy.name,
        ),
      );
      return;
    }
    if (generation == null) return;
    _mode = offer.mode;
    _sendControl = sendControl;

    final accept = _manager.acceptOffer(
      offer,
      sinkPlatform: _platformKindProvider().name,
      remoteClipboardV1:
          !isManual &&
          _platformKindProvider() != RemoteInputPlatformKind.unknown,
    );
    if (accept.action == RemoteInputControlAction.error) {
      await stopLocal();
      _trace(
        RemoteInputDiagnosticKind.offerAcceptFailed,
        reason: RemoteInputFailureReason.protocol,
      );
      sendControl(
        RemoteInputControlMessage(
          action: RemoteInputControlAction.error,
          mode: accept.mode,
          sessionId: accept.sessionId,
          sourcePeerId: accept.sourcePeerId,
          sinkPeerId: accept.sinkPeerId,
          errorMessage: RemoteInputFailureReason.protocol.name,
        ),
      );
      return;
    }
    try {
      _trace(RemoteInputDiagnosticKind.injectionStarting);
      final started = await _startInjection(
        accept,
        generation: generation,
        sendControl: sendControl,
        remotePlatform: remotePlatform,
      );
      if (!started || generation != _lifecycle.generation) return;
      _trace(RemoteInputDiagnosticKind.acceptSent);
      sendControl(accept);
    } catch (error) {
      if (_state.sessionId != offer.sessionId) return;
      final failureReason = remoteInputFailureReasonFor(
        error,
        context: RemoteInputFailureContext.injection,
      );
      _trace(
        RemoteInputDiagnosticKind.injectionFailed,
        reason: failureReason,
        localError: error,
      );
      final failedPeerId = offer.sourcePeerId;
      final stopping = stopLocal();
      final stoppedGeneration = _lifecycle.generation;
      await stopping;
      if (stoppedGeneration != _lifecycle.generation) return;
      _setState(
        RemoteInputRuntimeState(
          status: RemoteInputRuntimeStatus.failed,
          role: RemoteInputRuntimeRole.sink,
          sessionId: offer.sessionId,
          peerId: failedPeerId,
          errorMessage: failureReason.name,
        ),
      );
      sendControl(
        RemoteInputControlMessage(
          action: RemoteInputControlAction.error,
          mode: offer.mode,
          sessionId: offer.sessionId,
          sourcePeerId: offer.sourcePeerId,
          sinkPeerId: offer.sinkPeerId,
          errorMessage: _state.errorMessage,
        ),
      );
    }
  }

  Future<void> _handleAccept(
    RemoteInputControlMessage accept, {
    required String localPeerId,
    required String remoteHost,
    required int remotePort,
    required RemoteInputControlSender sendControl,
    Uint8List? mediaSendKey,
  }) async {
    final current = _state;
    if (accept.mode != _mode ||
        accept.sourcePeerId != localPeerId ||
        current.role != RemoteInputRuntimeRole.source ||
        current.status != RemoteInputRuntimeStatus.offering ||
        current.sessionId != accept.sessionId ||
        current.peerId != accept.sinkPeerId) {
      _trace(RemoteInputDiagnosticKind.offerIgnored);
      return;
    }
    _manager.handleControlMessage(accept);
    try {
      _trace(RemoteInputDiagnosticKind.captureStarting);
      await _startCapture(
        accept,
        remoteHost: remoteHost,
        remotePort: remotePort,
        sendControl: sendControl,
        mediaSendKey: mediaSendKey,
      );
    } catch (error) {
      if (_state.sessionId != accept.sessionId) return;
      final failureReason = remoteInputFailureReasonFor(
        error,
        context: RemoteInputFailureContext.capture,
      );
      _trace(
        RemoteInputDiagnosticKind.captureFailed,
        reason: failureReason,
        localError: error,
      );
      final failedPeerId = accept.sinkPeerId;
      final stopping = stopLocal();
      final generation = _lifecycle.generation;
      await stopping;
      if (generation != _lifecycle.generation) return;
      _setState(
        RemoteInputRuntimeState(
          status: RemoteInputRuntimeStatus.failed,
          role: RemoteInputRuntimeRole.source,
          sessionId: accept.sessionId,
          peerId: failedPeerId,
          errorMessage: failureReason.name,
        ),
      );
      sendControl(
        RemoteInputControlMessage(
          action: RemoteInputControlAction.error,
          mode: accept.mode,
          sessionId: accept.sessionId,
          sourcePeerId: accept.sourcePeerId,
          sinkPeerId: accept.sinkPeerId,
          errorMessage: _state.errorMessage,
        ),
      );
    }
  }

  Future<bool> _startInjection(
    RemoteInputControlMessage message, {
    required int generation,
    required RemoteInputControlSender sendControl,
    String remotePlatform = '',
  }) async {
    _trace(RemoteInputDiagnosticKind.injectionStarting);
    _setState(
      RemoteInputRuntimeState(
        status: RemoteInputRuntimeStatus.connecting,
        role: RemoteInputRuntimeRole.sink,
        sessionId: message.sessionId,
        peerId: message.sourcePeerId,
      ),
    );
    final started = await _lifecycle.startNative(
      generation: generation,
      start: () => _platform.startInjection(
        sessionId: message.sessionId,
        mode: message.mode,
        displayId: message.sinkDisplayId,
        edge: isManual
            ? null
            : message.sinkEdge ?? _oppositeEdge(message.layoutEdge),
        segmentStart: message.sinkSegmentStart,
        segmentEnd: message.sinkSegmentEnd,
        edgeMappings: message.edgeMappings,
      ),
      rollback: () => _platform.stopInjection(sessionId: message.sessionId),
    );
    if (!started || generation != _lifecycle.generation) return false;
    _trace(RemoteInputDiagnosticKind.injectionStarted);
    final targetPlatform = _platformKindProvider();
    final keyTranslator = _keyTranslatorFactory(targetPlatform);
    final sourcePlatform = _effectiveRemotePlatform(
      message.sourcePlatform,
      remotePlatform,
    );
    updateScrollMultiplier(await _loadScrollMultiplier());
    if (generation != _lifecycle.generation) return false;
    _latestManualSequence = 0;
    _sinkControlMessage = message;
    final sink = await openRemoteInputSink(
      routing: message,
      manual: isManual,
      targetPlatform: targetPlatform,
      sourcePlatform: sourcePlatform,
      keyTranslator: keyTranslator,
      scrollMultiplier: _scrollMultiplier,
      host: _SinkHost(this, message, sendControl),
      injectionTimeout: _nativeInjectionTimeout,
      tracePackets: _shouldTracePackets,
      entryPoints: _platform.ffiEntryPoints,
    );
    if (generation != _lifecycle.generation) {
      sink.close();
      return false;
    }
    _sink = sink;
    _releaseSubscription = _platform.releases.listen((release) async {
      if (release.sessionId == message.sessionId) {
        // The sink cannot inject at all (locked screen, secure desktop), so it
        // hands the pointer back even if it never travelled into the screen.
        final blocked = release.reason == 'blocked';
        if (release.reason == 'edge' || blocked) {
          if (isManual) return;
          final view = await sink.view(
            releaseSequence: release.sequence,
            activationSequence: release.activationSequence,
          );
          if (!identical(_sink, sink)) return;
          final routing = _sinkControlMessage ?? message;
          if (blocked) {
            _trace(RemoteInputDiagnosticKind.injectionBlocked);
          } else if (view.early) {
            _trace(RemoteInputDiagnosticKind.earlyReleaseIgnored);
            return;
          }
          if (release.activationSequence == 0 ||
              release.activationSequence == view.latestActivationSequence) {
            _setSinkActivity(message.sessionId, active: false);
          }
          sendControl(
            RemoteInputControlMessage(
              action: RemoteInputControlAction.release,
              sessionId: message.sessionId,
              sourcePeerId: message.sourcePeerId,
              sinkPeerId: message.sinkPeerId,
              // Sources only pause capture for an edge release.
              releaseReason: 'edge',
              releaseSequence: release.sequence > 0
                  ? release.sequence
                  : view.latestPacketSequence,
              releaseActivationSequence: release.activationSequence > 0
                  ? release.activationSequence
                  : view.latestActivationSequence,
              releaseEdgeUnit: _sourceReleaseEdgeUnit(
                sinkEdgeUnit: release.edgeUnit,
                sourceEdgeUnit: release.sourceEdgeUnit,
                message: routing,
                routeId: release.routeId,
                activeMapping: view.activeEdgeMapping,
              ),
              sourceDisplayId: release.sourceDisplayId,
              sourceEdge: release.sourceEdge,
              sourceSegmentStart: release.sourceSegmentStart,
              sourceSegmentEnd: release.sourceSegmentEnd,
              routeId: release.routeId,
            ),
          );
        } else {
          unawaited(stopSharing(sendControl: sendControl));
        }
      }
    });
    _errorSubscription = _platform.errors.listen((error) {
      if (error.sessionId == message.sessionId) {
        _trace(
          RemoteInputDiagnosticKind.platformError,
          reason: RemoteInputFailureReason.injection,
        );
        unawaited(stopSharing(sendControl: sendControl));
      }
    });
    _diagnosticSubscription = _platform.diagnostics.listen((diagnostic) {
      if (diagnostic.sessionId == message.sessionId) {
        _trace(RemoteInputDiagnosticKind.platformDiagnostic);
      }
    });
    if (isManual) {
      _armManualDeadline(const Duration(seconds: 5));
    } else {
      _watchController(message.sessionId);
    }
    _manager.onSessionClosed = _sessionClosedHandler = (sessionId) {
      if (_state.sessionId == sessionId) {
        // Release held keys and cancel pending paste before the socket waits
        // for its receive queue to drain.
        unawaited(stopLocal());
      }
    };
    _manager.onPacket = _packetHandler = (packet) {
      if (isManual) {
        if (packet.sessionId != message.sessionId ||
            packet.sequence <= _latestManualSequence) {
          return Future<void>.value();
        }
        _validateManualPacket(packet);
        _armManualDeadline(const Duration(seconds: 2));
        _latestManualSequence = packet.sequence;
        if (packet.eventType == RemoteInputEventType.heartbeat) {
          return Future<void>.value();
        }
      } else if (packet.eventType == RemoteInputEventType.heartbeat ||
          packet.eventType == RemoteInputEventType.textCommit) {
        throw const FormatException('manual packet in desktop session');
      }
      final taken = sink.accept(packet);
      return taken is Future<void> ? taken : Future<void>.value();
    };
    _setState(
      RemoteInputRuntimeState(
        status: isManual
            ? RemoteInputRuntimeStatus.active
            : RemoteInputRuntimeStatus.armed,
        role: RemoteInputRuntimeRole.sink,
        sessionId: message.sessionId,
        peerId: message.sourcePeerId,
      ),
    );
    _trace(RemoteInputDiagnosticKind.injectionActive);
    return true;
  }

  void _setSinkActivity(String sessionId, {required bool active}) {
    if (_state.sessionId != sessionId ||
        _state.role != RemoteInputRuntimeRole.sink ||
        (_state.status != RemoteInputRuntimeStatus.armed && !_state.isActive)) {
      return;
    }
    final status = active
        ? RemoteInputRuntimeStatus.active
        : RemoteInputRuntimeStatus.armed;
    if (_state.status == status) return;
    _setState(
      RemoteInputRuntimeState(
        status: status,
        role: _state.role,
        sessionId: sessionId,
        peerId: _state.peerId,
      ),
    );
  }

  /// A paste shortcut from the controlling device ([RemoteInputSinkHost]):
  /// held while the files it pastes come, briefly. Past that this Ctrl+V is
  /// put aside and input goes on; once the files are here it is pressed
  /// again, if the same window is still in front.
  Future<RemoteInputPasteDecision> _preparePaste({
    required String peerId,
    required String sessionId,
  }) async {
    final prepare = _remoteClipboardPastePreparer;
    if (prepare == null) {
      traceRemoteClipboard('paste_passthrough', reason: 'not_configured');
      return (through: true, replay: null);
    }
    traceRemoteClipboard('paste_shortcut_detected');
    final generation = _lifecycle.generation;
    final front = foregroundWindowToken();
    final folder = foregroundFolder();
    final pending = prepare(peerId: peerId, sessionId: sessionId);
    final result = await pending
        .then<RemoteClipboardPasteResult?>((result) => result)
        .timeout(remoteClipboardPasteHoldLimit, onTimeout: () => null);
    if (generation != _lifecycle.generation) {
      return (through: false, replay: null);
    }
    traceRemoteClipboard(
      'paste_shortcut_result',
      reason: result?.name ?? 'deferred',
    );
    if (result == RemoteClipboardPasteResult.notAvailable ||
        result == RemoteClipboardPasteResult.prepared) {
      return (through: true, replay: null);
    }
    final defer = _remoteClipboardPasteDeferrer;
    if (result != null || defer == null) {
      return (through: false, replay: null);
    }
    final replay =
        defer(
          sessionId: sessionId,
          pending: pending,
          front: front,
          folder: folder,
        ).then((paste) {
          final again = paste && generation == _lifecycle.generation;
          if (again) traceRemoteClipboard('paste_replayed');
          return again;
        });
    return (through: false, replay: replay);
  }

  /// The pipeline gave up on the session ([RemoteInputSinkHost.failed]).
  void _failSink(
    RemoteInputControlMessage message, {
    required RemoteInputControlSender sendControl,
    required RemoteInputFailureReason reason,
    Object? localError,
  }) {
    if (_state.role != RemoteInputRuntimeRole.sink ||
        _state.sessionId != message.sessionId) {
      return;
    }
    _trace(
      RemoteInputDiagnosticKind.platformError,
      reason: reason,
      localError: localError,
    );
    _manager.onPacket = null;
    _manager.stopSession(message.sessionId);
    try {
      sendControl(
        RemoteInputControlMessage(
          action: RemoteInputControlAction.error,
          mode: message.mode,
          sessionId: message.sessionId,
          sourcePeerId: message.sourcePeerId,
          sinkPeerId: message.sinkPeerId,
          errorMessage: reason.name,
        ),
      );
    } catch (_) {}
    unawaited(_finishFailedInjectionStop(message.sessionId));
  }

  Future<void> _finishFailedInjectionStop(String sessionId) async {
    try {
      await stopLocal();
    } catch (_) {
      if (_state.role == RemoteInputRuntimeRole.sink &&
          _state.sessionId == sessionId) {
        _manager.onPacket = null;
        _setState(const RemoteInputRuntimeState.idle());
      }
    }
  }

  Future<void> _startCapture(
    RemoteInputControlMessage message, {
    required String remoteHost,
    required int remotePort,
    required RemoteInputControlSender sendControl,
    Uint8List? mediaSendKey,
  }) async {
    final edge = message.layoutEdge;
    final generation = _lifecycle.generation;
    if (!isManual && edge == null) {
      _trace(
        RemoteInputDiagnosticKind.captureMissingEdge,
        reason: RemoteInputFailureReason.protocol,
      );
      return;
    }
    final uri = MediaRoute.input.uri(
      host: remoteHost,
      port: isManual && message.transportPort != 0
          ? message.transportPort
          : remotePort,
      sessionId: message.sessionId,
      token: message.transportToken,
    );
    _trace(RemoteInputDiagnosticKind.transportConnecting);
    _setState(
      RemoteInputRuntimeState(
        status: RemoteInputRuntimeStatus.connecting,
        role: RemoteInputRuntimeRole.source,
        sessionId: message.sessionId,
        peerId: message.sinkPeerId,
      ),
    );
    final transportFactory = _transportFactory;
    final RemoteInputPacketTransport transport;
    if (transportFactory != null) {
      transport = await transportFactory(uri);
    } else {
      if (message.transportToken.isEmpty || mediaSendKey == null) {
        throw StateError('authenticated remote input context missing');
      }
      transport = await RemoteInputWebSocketPacketTransport.connect(
        uri,
        mediaMacKey: mediaSendKey,
        accept: message,
        preserveMouseMoves: isManual,
      );
    }
    if (generation != _lifecycle.generation) {
      await transport.close();
      return;
    }
    _transport = transport;
    _transportDoneSubscription = _listenForSourceTransportDone(
      transport,
      sessionId: message.sessionId,
    );
    _trace(RemoteInputDiagnosticKind.transportConnected);
    _latestSourceInputSequence = 0;
    _latestSourceActivationSequence = 0;
    _sourcePacketTraceCount = 0;
    if (isManual) {
      _manualDeadline?.cancel();
      _setState(
        RemoteInputRuntimeState(
          status: RemoteInputRuntimeStatus.active,
          role: RemoteInputRuntimeRole.source,
          sessionId: message.sessionId,
          peerId: message.sinkPeerId,
        ),
      );
      if (sendManualInput(RemoteInputEventType.heartbeat, const {}) == 0 ||
          generation != _lifecycle.generation ||
          !_state.isActive) {
        return;
      }
      _manualHeartbeat = Timer.periodic(const Duration(milliseconds: 500), (_) {
        sendManualInput(RemoteInputEventType.heartbeat, const {});
      });
      return;
    }
    _inputSubscription = _platform.inputEvents.listen((event) {
      if (event.sessionId != message.sessionId) {
        return;
      }
      final annotated = RemoteInputScrollNormalizer.annotateSourceFrame(
        event,
        sourcePlatform: _platformKindProvider(),
      );
      if (_shouldTracePackets && _sourcePacketTraceCount < _packetTraceLimit) {
        _sourcePacketTraceCount++;
        _trace(
          RemoteInputDiagnosticKind.packetObserved,
          direction: RemoteInputTraceDirection.source,
          count: _sourcePacketTraceCount,
        );
      }
      if (event.sequence > _latestSourceInputSequence) {
        _latestSourceInputSequence = event.sequence;
      }
      if (_isActivationStartPacket(event)) {
        _latestSourceActivationSequence = event.sequence;
      }
      transport.send(annotated);
      if (_state.status == RemoteInputRuntimeStatus.armed) {
        _setState(
          RemoteInputRuntimeState(
            status: RemoteInputRuntimeStatus.active,
            role: RemoteInputRuntimeRole.source,
            sessionId: message.sessionId,
            peerId: message.sinkPeerId,
          ),
        );
      }
    });
    _releaseSubscription = _platform.releases.listen((release) {
      if (release.sessionId == message.sessionId) {
        unawaited(stopSharing(sendControl: sendControl));
      }
    });
    _errorSubscription = _platform.errors.listen((error) {
      if (error.sessionId == message.sessionId) {
        _trace(
          RemoteInputDiagnosticKind.platformError,
          reason: RemoteInputFailureReason.capture,
        );
        unawaited(stopSharing(sendControl: sendControl));
      }
    });
    _diagnosticSubscription = _platform.diagnostics.listen((diagnostic) {
      if (diagnostic.sessionId == message.sessionId) {
        _trace(RemoteInputDiagnosticKind.platformDiagnostic);
      }
    });
    final started = await _lifecycle.startNative(
      generation: generation,
      start: () => _platform.startCapture(
        sessionId: message.sessionId,
        edge: message.sourceEdge ?? edge!,
        releaseHotkey: message.releaseHotkey,
        displayId: message.sourceDisplayId,
        segmentStart: message.sourceSegmentStart,
        segmentEnd: message.sourceSegmentEnd,
        edgeMappings: message.edgeMappings,
      ),
      rollback: () => _platform.stopCapture(sessionId: message.sessionId),
    );
    if (!started || generation != _lifecycle.generation) return;
    _trace(RemoteInputDiagnosticKind.captureStarted);
    _setState(
      RemoteInputRuntimeState(
        status: RemoteInputRuntimeStatus.armed,
        role: RemoteInputRuntimeRole.source,
        sessionId: message.sessionId,
        peerId: message.sinkPeerId,
      ),
    );
  }

  StreamSubscription<void>? _listenForSourceTransportDone(
    RemoteInputPacketTransport transport, {
    required String sessionId,
  }) {
    if (transport is! RemoteInputObservablePacketTransport) return null;
    return transport.done.asStream().listen((termination) {
      if (!termination.isUnexpected ||
          _state.role != RemoteInputRuntimeRole.source ||
          _state.sessionId != sessionId) {
        return;
      }
      _trace(RemoteInputDiagnosticKind.transportClosed);
      unawaited(stopLocal());
    });
  }

  Future<void> _handleRelease(RemoteInputControlMessage message) async {
    if (isManual) return;
    final generation = _lifecycle.generation;
    _manager.handleControlMessage(message);
    if (_state.sessionId != message.sessionId ||
        _state.role != RemoteInputRuntimeRole.source ||
        message.releaseReason != 'edge') {
      return;
    }
    if (message.releaseActivationSequence > 0 &&
        _latestSourceActivationSequence > message.releaseActivationSequence) {
      _trace(RemoteInputDiagnosticKind.staleReleaseIgnored);
      return;
    }
    await _platform.pauseCapture(
      sessionId: message.sessionId,
      releaseSequence: message.releaseSequence,
      releaseActivationSequence: message.releaseActivationSequence,
      releaseEdgeUnit: message.releaseEdgeUnit,
      displayId: message.sourceDisplayId,
      edge: message.sourceEdge,
      segmentStart: message.sourceSegmentStart,
      segmentEnd: message.sourceSegmentEnd,
      routeId: message.routeId,
    );
    if (generation != _lifecycle.generation) return;
    _setState(
      RemoteInputRuntimeState(
        status: RemoteInputRuntimeStatus.armed,
        role: RemoteInputRuntimeRole.source,
        sessionId: message.sessionId,
        peerId: _state.peerId,
      ),
    );
  }

  RemoteInputEdgeMapping? _edgeMappingForRouteId(
    String routeId,
    List<RemoteInputEdgeMapping> mappings,
  ) {
    for (final mapping in mappings) {
      if (mapping.effectiveRouteId == routeId) {
        return mapping;
      }
    }
    return null;
  }

  double _sourceReleaseEdgeUnit({
    required double sinkEdgeUnit,
    required bool sourceEdgeUnit,
    required RemoteInputControlMessage message,
    required String routeId,
    required RemoteInputEdgeMapping? activeMapping,
  }) {
    if (sourceEdgeUnit) {
      return sinkEdgeUnit;
    }
    final routeMapping = routeId.isNotEmpty
        ? _edgeMappingForRouteId(routeId, message.edgeMappings)
        : null;
    final mapping = routeMapping ?? activeMapping;
    if (mapping == null ||
        message.sourceSegmentEnd <= message.sourceSegmentStart) {
      return sinkEdgeUnit;
    }
    final sourceCoordinate = mapping.sourceCoordinateForEdgeUnit(sinkEdgeUnit);
    final sourceLength = message.sourceSegmentEnd - message.sourceSegmentStart;
    return ((sourceCoordinate - message.sourceSegmentStart) / sourceLength)
        .clamp(0, 1)
        .toDouble();
  }

  bool _isActivationStartPacket(RemoteInputPacketFrame packet) {
    if (packet.eventType != RemoteInputEventType.mouseMove) {
      return false;
    }
    final payload = _mousePayload(packet);
    return payload != null && payload['activeStart'] == true;
  }

  Map<String, dynamic>? _mousePayload(RemoteInputPacketFrame packet) {
    try {
      final payload = jsonDecode(utf8.decode(packet.payload));
      if (payload is Map<String, dynamic>) {
        return payload;
      }
      if (payload is Map) {
        return Map<String, dynamic>.from(payload);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  RemoteInputEdge? _oppositeEdge(RemoteInputEdge? edge) {
    switch (edge) {
      case RemoteInputEdge.left:
        return RemoteInputEdge.right;
      case RemoteInputEdge.right:
        return RemoteInputEdge.left;
      case RemoteInputEdge.top:
        return RemoteInputEdge.bottom;
      case RemoteInputEdge.bottom:
        return RemoteInputEdge.top;
      case null:
        return null;
    }
  }

  RemoteInputPlatformKind _effectiveRemotePlatform(
    String declaredPlatform,
    String fallbackPlatform,
  ) {
    final declared = remoteInputPlatformKindFromString(declaredPlatform);
    if (declared != RemoteInputPlatformKind.unknown) {
      return declared;
    }
    return remoteInputPlatformKindFromString(fallbackPlatform);
  }

  Future<double> _loadScrollMultiplier() async {
    try {
      return await _scrollMultiplierProvider();
    } catch (error) {
      _trace(RemoteInputDiagnosticKind.settingFallback, localError: error);
      return 1.0;
    }
  }

  void _setState(RemoteInputRuntimeState state) {
    _trace(
      RemoteInputDiagnosticKind.stateChanged,
      state: state.status,
      role: state.role,
    );
    _state = state;
    notifyListeners();
  }
}

/// The coordinator as the place a sink pipeline runs from, on this isolate.
class _SinkHost implements RemoteInputSinkHost {
  _SinkHost(this._owner, this._message, this._sendControl);

  final RemoteInputCoordinator _owner;
  final RemoteInputControlMessage _message;
  final RemoteInputControlSender _sendControl;

  @override
  Future<void> inject(RemoteInputPacketFrame frame) =>
      _owner._platform.injectEvent(frame);

  @override
  void injected(int stampMicros) =>
      _owner._manager.noteInjected(_message.sessionId, stampMicros);

  @override
  void activity({required bool active}) =>
      _owner._setSinkActivity(_message.sessionId, active: active);

  @override
  Future<RemoteInputPasteDecision> preparePaste() => _owner._preparePaste(
    peerId: _message.sourcePeerId,
    sessionId: _message.sessionId,
  );

  @override
  void textResult(int sequence, {required bool succeeded}) => _sendControl(
    RemoteInputControlMessage(
      action: RemoteInputControlAction.textResult,
      mode: RemoteInputMode.manual,
      sessionId: _message.sessionId,
      sourcePeerId: _message.sourcePeerId,
      sinkPeerId: _message.sinkPeerId,
      textSequence: sequence,
      textSucceeded: succeeded,
    ),
  );

  @override
  void failed(RemoteInputFailureReason reason, Object? error) =>
      _owner._failSink(
        _message,
        sendControl: _sendControl,
        reason: reason,
        localError: error,
      );

  @override
  void traced(int count) => _owner._trace(
    RemoteInputDiagnosticKind.packetObserved,
    direction: RemoteInputTraceDirection.sink,
    count: count,
  );
}
