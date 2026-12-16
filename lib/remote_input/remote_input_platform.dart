import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:whisper/remote_input/realtime/remote_input_realtime.dart';
import 'package:whisper/remote_input/remote_input_layout.dart';
import 'package:whisper/remote_input/remote_input_protocol.dart';

typedef RemoteInputTextShortcutHandler =
    FutureOr<bool> Function(RemoteInputTextShortcut shortcut);
typedef RemoteInputLocalPasteHandler = FutureOr<bool> Function();

enum RemoteInputTextShortcut { selectAll, copy, cut, paste, undo, redo }

bool handleRemoteInputTextShortcut(RemoteInputTextShortcut shortcut) {
  final context = primaryFocus?.context;
  if (context == null || !context.mounted) {
    return false;
  }

  switch (shortcut) {
    case RemoteInputTextShortcut.selectAll:
      return _invokeRemoteInputTextIntent(
        context,
        const SelectAllTextIntent(SelectionChangedCause.keyboard),
      );
    case RemoteInputTextShortcut.copy:
      return _invokeRemoteInputTextIntent(
        context,
        CopySelectionTextIntent.copy,
      );
    case RemoteInputTextShortcut.cut:
      return _invokeRemoteInputTextIntent(
        context,
        const CopySelectionTextIntent.cut(SelectionChangedCause.keyboard),
      );
    case RemoteInputTextShortcut.paste:
      return _invokeRemoteInputTextIntent(
        context,
        const PasteTextIntent(SelectionChangedCause.keyboard),
      );
    case RemoteInputTextShortcut.undo:
      return _invokeRemoteInputTextIntent(
        context,
        const UndoTextIntent(SelectionChangedCause.keyboard),
      );
    case RemoteInputTextShortcut.redo:
      return _invokeRemoteInputTextIntent(
        context,
        const RedoTextIntent(SelectionChangedCause.keyboard),
      );
  }
}

bool _invokeRemoteInputTextIntent<T extends Intent>(
  BuildContext context,
  T intent,
) {
  // Actions.handler lost the concrete intent lookup in newer Flutter versions.
  // Supplying the runtime intent keeps this compatible across toolchains.
  final action = Actions.maybeFind<Intent>(context, intent: intent);
  if (action == null) {
    return false;
  }
  Actions.maybeInvoke<Intent>(context, intent);
  return true;
}

bool _hasFocusedEditableText() {
  final focus = primaryFocus;
  final context = focus?.context;
  if (focus?.hasFocus != true || context == null || !context.mounted) {
    return false;
  }
  final editable = context.findAncestorWidgetOfExactType<EditableText>();
  return editable != null && !editable.readOnly;
}

class RemoteInputPlatform {
  RemoteInputPlatform({
    MethodChannel? channel,
    RemoteInputTextShortcutHandler? textShortcutHandler,
  }) : _channel = channel ?? const MethodChannel(channelName),
       _textShortcutHandler =
           textShortcutHandler ?? handleRemoteInputTextShortcut {
    _channel.setMethodCallHandler(handleNativeMethodCall);
  }

  static const String channelName = 'com.vireen.whisper/remote_input';

  /// Windows: what the screen says beside the pointer at a shared edge when
  /// an administrator's window keeps it from going across, in the app's
  /// language. Set by the window, which knows it.
  static String elevatedHint = '';

  final MethodChannel _channel;
  final RemoteInputTextShortcutHandler _textShortcutHandler;
  RemoteInputLocalPasteHandler? _localPasteHandler;
  final StreamController<RemoteInputPacketFrame> _inputEvents =
      StreamController<RemoteInputPacketFrame>.broadcast();
  final StreamController<PlatformRemoteInputRelease> _releases =
      StreamController<PlatformRemoteInputRelease>.broadcast();
  final StreamController<PlatformRemoteInputError> _errors =
      StreamController<PlatformRemoteInputError>.broadcast();
  final StreamController<PlatformRemoteInputDiagnostic> _diagnostics =
      StreamController<PlatformRemoteInputDiagnostic>.broadcast();

  Stream<RemoteInputPacketFrame> get inputEvents => _inputEvents.stream;
  Stream<PlatformRemoteInputRelease> get releases => _releases.stream;
  Stream<PlatformRemoteInputError> get errors => _errors.stream;
  Stream<PlatformRemoteInputDiagnostic> get diagnostics => _diagnostics.stream;

  void configureLocalPasteHandler(RemoteInputLocalPasteHandler? handler) {
    _localPasteHandler = handler;
  }

  Future<Map<String, Object?>?>? _entryPoints;
  Future<void>? _captureFeed;

  /// The native functions the realtime isolate calls directly (capture's
  /// callback, injection), asked once; null where there are none yet.
  Future<Map<String, Object?>?> ffiEntryPoints() => _entryPoints ??= _channel
      .invokeMapMethod<String, Object?>('ffiEntryPoints')
      .then<Map<String, Object?>?>((entry) => entry)
      .catchError((Object _) => null);

  /// Where the realtime isolate runs and native capture can hand it events
  /// directly, has it do so, once; what it does not route comes back to
  /// [inputEvents]. Elsewhere they come by this channel, as before.
  Future<void> _connectCaptureFeed() {
    if (!RemoteInputRealtime.shared.running) return Future<void>.value();
    return _captureFeed ??= () async {
      final entry = await ffiEntryPoints();
      if (entry == null) return;
      await RemoteInputRealtime.shared.attachCapture(
        entry,
        deliver: _inputEvents.add,
      );
    }();
  }

  Future<void> startCapture({
    required String sessionId,
    required RemoteInputEdge edge,
    required String releaseHotkey,
    // Shortcut that keeps the pointer here instead of ending the sharing, in
    // the form "ctrl+alt+l". Capture backends that do not know it ignore it.
    String lockHotkey = '',
    String displayId = '',
    int segmentStart = 0,
    int segmentEnd = 0,
    List<RemoteInputEdgeMapping> edgeMappings =
        const <RemoteInputEdgeMapping>[],
  }) async {
    await _connectCaptureFeed();
    return _channel.invokeMethod<void>('startCapture', <String, dynamic>{
      'sessionId': sessionId,
      'edge': edge.name,
      'releaseHotkey': releaseHotkey,
      if (lockHotkey.isNotEmpty) 'lockHotkey': lockHotkey,
      if (elevatedHint.isNotEmpty) 'elevatedHint': elevatedHint,
      if (displayId.isNotEmpty) 'displayId': displayId,
      'segmentStart': segmentStart,
      'segmentEnd': segmentEnd,
      if (edgeMappings.isNotEmpty)
        'segments': edgeMappings
            .map(
              (mapping) => <String, dynamic>{
                'displayId': mapping.sourceDisplayId,
                'edge': mapping.sourceEdge.name,
                'start': mapping.sourceSegmentStart,
                'end': mapping.sourceSegmentEnd,
                'routeId': mapping.effectiveRouteId,
              },
            )
            .toList(),
    });
  }

  Future<void> stopCapture({required String sessionId}) {
    return _channel.invokeMethod<void>('stopCapture', <String, dynamic>{
      'sessionId': sessionId,
    });
  }

  Future<void> pauseCapture({
    required String sessionId,
    int releaseSequence = 0,
    int releaseActivationSequence = 0,
    double releaseEdgeUnit = 0,
    String displayId = '',
    RemoteInputEdge? edge,
    int segmentStart = 0,
    int segmentEnd = 0,
    String routeId = '',
  }) {
    return _channel.invokeMethod<void>('pauseCapture', <String, dynamic>{
      'sessionId': sessionId,
      'releaseSequence': releaseSequence,
      'releaseActivationSequence': releaseActivationSequence,
      'releaseEdgeUnit': releaseEdgeUnit,
      if (displayId.isNotEmpty) 'displayId': displayId,
      if (edge != null) 'edge': edge.name,
      if (segmentStart != 0 || segmentEnd != 0) ...{
        'segmentStart': segmentStart,
        'segmentEnd': segmentEnd,
      },
      if (routeId.isNotEmpty) 'routeId': routeId,
    });
  }

  Future<void> startInjection({
    required String sessionId,
    RemoteInputMode mode = RemoteInputMode.edgeTraversal,
    String displayId = '',
    RemoteInputEdge? edge,
    int segmentStart = 0,
    int segmentEnd = 0,
    List<RemoteInputEdgeMapping> edgeMappings =
        const <RemoteInputEdgeMapping>[],
  }) {
    return _channel.invokeMethod<void>('startInjection', <String, dynamic>{
      'sessionId': sessionId,
      if (mode == RemoteInputMode.manual) 'mode': mode.name,
      if (displayId.isNotEmpty) 'displayId': displayId,
      if (edge != null) 'edge': edge.name,
      'segmentStart': segmentStart,
      'segmentEnd': segmentEnd,
      if (edgeMappings.isNotEmpty)
        'mappings': edgeMappings.map((mapping) => mapping.toJson()).toList(),
    });
  }

  Future<void> updateInjectionRoutes({
    required String sessionId,
    required List<RemoteInputEdgeMapping> edgeMappings,
  }) {
    return _channel
        .invokeMethod<void>('updateInjectionRoutes', <String, dynamic>{
          'sessionId': sessionId,
          'mappings': edgeMappings.map((mapping) => mapping.toJson()).toList(),
        });
  }

  Future<RemoteInputTopology> displayTopology() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'getDisplayTopology',
    );
    if (result == null) {
      return RemoteInputTopology.fallback();
    }
    return RemoteInputTopology.fromJson(result);
  }

  Future<void> injectEvent(RemoteInputPacketFrame event) {
    return _channel.invokeMethod<void>('injectEvent', <String, dynamic>{
      'sessionId': event.sessionId,
      'sequence': event.sequence,
      'timestampMicros': event.timestampMicros,
      'eventType': event.eventType.name,
      'payload': event.payload,
    });
  }

  Future<void> stopInjection({required String sessionId}) {
    return _channel.invokeMethod<void>('stopInjection', <String, dynamic>{
      'sessionId': sessionId,
    });
  }

  Future<dynamic> handleNativeMethodCall(MethodCall call) async {
    if (call.method == 'onInputEvent') {
      final arguments = Map<Object?, Object?>.from(call.arguments as Map);
      final payload = arguments['payload'];
      if (payload is! Uint8List) {
        throw const FormatException('onInputEvent missing payload bytes');
      }
      _inputEvents.add(
        RemoteInputPacketFrame(
          sessionId: arguments['sessionId'] as String? ?? '',
          sequence: arguments['sequence'] as int? ?? 0,
          timestampMicros: arguments['timestampMicros'] as int? ?? 0,
          eventType: _eventTypeArgument(arguments['eventType']),
          payload: payload,
        ),
      );
      return null;
    }

    if (call.method == 'onRelease') {
      final arguments = Map<Object?, Object?>.from(call.arguments as Map);
      _releases.add(
        PlatformRemoteInputRelease(
          sessionId: arguments['sessionId'] as String? ?? '',
          reason: arguments['reason'] as String? ?? 'release',
          sequence: arguments['sequence'] as int? ?? 0,
          activationSequence: arguments['activationSequence'] as int? ?? 0,
          edgeUnit: _doubleArgument(arguments['edgeUnit']),
          sourceEdgeUnit: arguments['sourceEdgeUnit'] as bool? ?? false,
          sourceDisplayId: arguments['sourceDisplayId'] as String? ?? '',
          sourceEdge: _nullableEdgeArgument(arguments['sourceEdge']),
          sourceSegmentStart: _intArgument(arguments['sourceSegmentStart']),
          sourceSegmentEnd: _intArgument(arguments['sourceSegmentEnd']),
          routeId: arguments['routeId'] as String? ?? '',
        ),
      );
      return null;
    }

    if (call.method == 'onError') {
      final arguments = Map<Object?, Object?>.from(call.arguments as Map);
      _errors.add(
        PlatformRemoteInputError(
          sessionId: arguments['sessionId'] as String? ?? '',
          message: arguments['message'] as String? ?? 'Remote input failed',
        ),
      );
      return null;
    }

    if (call.method == 'onDiagnostic') {
      final arguments = Map<Object?, Object?>.from(call.arguments as Map);
      _diagnostics.add(
        PlatformRemoteInputDiagnostic(
          sessionId: arguments['sessionId'] as String? ?? '',
          message: arguments['message'] as String? ?? '',
        ),
      );
      return null;
    }

    if (call.method == 'onTextShortcut') {
      final arguments = Map<Object?, Object?>.from(call.arguments as Map);
      final shortcut = _textShortcutArgument(arguments['shortcut']);
      if (shortcut == null) {
        return false;
      }
      return Future<bool>.value(_textShortcutHandler(shortcut));
    }

    if (call.method == 'onLocalPasteShortcut') {
      final arguments = Map<Object?, Object?>.from(call.arguments as Map);
      final handler = _localPasteHandler;
      final shouldReplay = handler == null
          ? true
          : await Future<bool>.value(handler());
      if (!shouldReplay) {
        return false;
      }
      if (arguments['appActive'] != true) {
        return true;
      }
      if (!_hasFocusedEditableText()) {
        return shouldReplay;
      }
      final handled = await Future<bool>.value(
        _textShortcutHandler(RemoteInputTextShortcut.paste),
      );
      return !handled;
    }

    throw MissingPluginException(
      'No remote input platform handler for ${call.method}',
    );
  }

  RemoteInputEventType _eventTypeArgument(Object? value) {
    final name = value as String?;
    for (final eventType in RemoteInputEventType.values) {
      if (eventType.name == name) {
        return eventType;
      }
    }
    return RemoteInputEventType.release;
  }

  RemoteInputTextShortcut? _textShortcutArgument(Object? value) {
    final name = value as String?;
    for (final shortcut in RemoteInputTextShortcut.values) {
      if (shortcut.name == name) {
        return shortcut;
      }
    }
    return null;
  }

  double _doubleArgument(Object? value) {
    if (value is num) {
      return value.toDouble();
    }
    return 0;
  }

  int _intArgument(Object? value) {
    if (value is num) {
      return value.toInt();
    }
    return 0;
  }

  RemoteInputEdge? _nullableEdgeArgument(Object? value) {
    final name = value as String?;
    for (final edge in RemoteInputEdge.values) {
      if (edge.name == name) {
        return edge;
      }
    }
    return null;
  }
}

class PlatformRemoteInputRelease {
  const PlatformRemoteInputRelease({
    required this.sessionId,
    required this.reason,
    this.sequence = 0,
    this.activationSequence = 0,
    this.edgeUnit = 0,
    this.sourceEdgeUnit = false,
    this.sourceDisplayId = '',
    this.sourceEdge,
    this.sourceSegmentStart = 0,
    this.sourceSegmentEnd = 0,
    this.routeId = '',
  });

  final String sessionId;
  final String reason;
  final int sequence;
  final int activationSequence;
  final double edgeUnit;
  final bool sourceEdgeUnit;
  final String sourceDisplayId;
  final RemoteInputEdge? sourceEdge;
  final int sourceSegmentStart;
  final int sourceSegmentEnd;
  final String routeId;
}

class PlatformRemoteInputError {
  const PlatformRemoteInputError({
    required this.sessionId,
    required this.message,
  });

  final String sessionId;
  final String message;
}

class PlatformRemoteInputDiagnostic {
  const PlatformRemoteInputDiagnostic({
    required this.sessionId,
    required this.message,
  });

  final String sessionId;
  final String message;
}
