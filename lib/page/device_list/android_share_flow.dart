import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:whisper/helper/android_document_picker.dart';
import 'package:whisper/helper/android_system_share.dart';
import 'package:whisper/helper/toast.dart';
import 'package:whisper/helper/whisper_file_picker.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/page/device_list/quick_send_targets.dart';
import 'package:whisper/socket/svrmanager.dart';
import 'package:whisper/state/android_system_share_inbox.dart';
import 'package:whisper/state/android_system_share_router.dart';
import 'package:whisper/widget/quick_send_chooser.dart';

/// What other Android apps share to Whisper: asks which device each share is
/// for and sends it, waiting for the device when it is not connected.
class AndroidShareFlow {
  AndroidShareFlow({
    required this.context,
    required this.targets,
    required this.discardLeftovers,
  });

  /// Null once the window's page is gone.
  final BuildContext? Function() context;
  final QuickSendTargets targets;

  /// Transfers of an earlier run whose shared files are gone. Runs before
  /// anything new is taken in.
  final Future<void> Function() discardLeftovers;

  final AndroidSystemShareInbox _inbox = AndroidSystemShareInbox.shared;
  late final AndroidSystemShareRouter _router = AndroidSystemShareRouter(
    inbox: _inbox,
    isConnected: WsSvrManager().isConnectedTo,
    trustedIdentityHashFor: targets.identityHashFor,
    sendText: _sendText,
    sendItem: _sendItem,
  );
  bool _sheetVisible = false;
  bool _scheduled = false;
  bool _retrying = false;

  /// Put off by the user: asked about again only when they say so.
  final Set<String> _deferred = <String>{};

  void start() {
    _inbox.addListener(_onInboxChanged);
    unawaited(discardLeftovers().then((_) => _inbox.initialize()));
  }

  void stop() => _inbox.removeListener(_onInboxChanged);

  /// The devices changed: one a share waits for may be back.
  void devicesChanged() {
    _present();
    unawaited(_retryConnected());
  }

  AppLocalizations? get _l10n => switch (context()) {
    final context? => AppLocalizations.of(context)!,
    null => null,
  };

  void _onInboxChanged() {
    if (context() == null) return;
    AndroidSystemShareFailure? latestFailure;
    for (var f = _inbox.takeFailure(); f != null; f = _inbox.takeFailure()) {
      latestFailure = f;
    }
    if (latestFailure case final failure?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final l10n = _l10n;
        if (l10n == null) return;
        showAppToast(
          failure.reason == AndroidSystemShareFailureReason.queueFull
              ? l10n.androidSystemShareQueueFull
              : l10n.androidSystemShareRejected,
          tone: AppToastTone.error,
        );
      });
      // The callback alone does not ask for a frame.
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    _deferred.retainAll(_inbox.pendingEvents.map((event) => event.id).toSet());
    _present();
  }

  void _present() {
    if (context() == null || !targets.loaded || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      unawaited(_presentNext());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _presentNext() async {
    if (context() == null || _sheetVisible) return;
    for (final event in _inbox.pendingEvents) {
      if (!_deferred.contains(event.id) &&
          _router.targetPeerIdFor(event.id) == null) {
        return _ask(event);
      }
    }
  }

  Future<void> _ask(AndroidSystemShareEvent event) async {
    final page = context();
    if (page == null || _sheetVisible || _inbox.event(event.id) == null) {
      return;
    }
    _sheetVisible = true;
    String? peerId;
    try {
      targets.refresh();
      peerId = await showQuickSendSheet(
        page,
        items: <QuickSendItem>[
          if (event.text.trim().isNotEmpty) QuickSendItem.text(event.text),
          for (final item in event.items)
            QuickSendItem.file(
              name: item.displayName,
              source: item.uri,
              mimeType: item.mimeType,
              size: item.size,
            ),
        ],
        targets: targets,
      );
    } finally {
      _sheetVisible = false;
    }
    final l10n = _l10n;
    if (l10n == null || _inbox.event(event.id) == null) return;
    if (peerId == null) {
      _deferred.add(event.id);
      showAppToast(
        l10n.androidSystemShareStillPending,
        action: AppToastAction(
          label: l10n.androidSystemShareChooseAction,
          onPressed: () => _askAgain(event.id),
        ),
      );
      _present();
      return;
    }
    _deferred.remove(event.id);
    _saySending(peerId);
    _showResult(await _router.sendTo(event.id, peerId));
    _present();
  }

  void _askAgain(String eventId) {
    _deferred.remove(eventId);
    if (_inbox.event(eventId) case final event?) unawaited(_ask(event));
  }

  Future<void> _retry(String eventId) async {
    if (context() == null || _inbox.event(eventId) == null) return;
    final peerId = _router.targetPeerIdFor(eventId);
    if (peerId == null) {
      _present();
      return;
    }
    _saySending(peerId);
    _showResult(await _router.retry(eventId));
  }

  Future<void> _retryConnected() async {
    if (_retrying) return;
    _retrying = true;
    try {
      (await _router.retryConnected()).forEach(_showResult);
    } finally {
      _retrying = false;
    }
  }

  void _saySending(String peerId) {
    final l10n = _l10n;
    if (l10n == null || !WsSvrManager().isConnectedTo(peerId)) return;
    showAppToast(l10n.androidSystemShareSendingTo(_nameOf(peerId)));
  }

  void _showResult(AndroidSystemShareRouteResult result) {
    final l10n = _l10n;
    if (l10n == null) return;
    final name = _nameOf(result.peerId);
    switch (result.outcome) {
      case AndroidSystemShareRouteOutcome.completed:
        showAppToast(
          l10n.androidSystemShareSentTo(name),
          tone: AppToastTone.success,
        );
      case AndroidSystemShareRouteOutcome.waitingForConnection:
        showAppToast(l10n.androidSystemShareWaitingForDevice(name));
      case AndroidSystemShareRouteOutcome.failed ||
          AndroidSystemShareRouteOutcome.targetConflict:
        showAppToast(
          l10n.androidSystemShareFailedRetained,
          tone: AppToastTone.error,
          action: AppToastAction(
            label: l10n.retry,
            onPressed: () => unawaited(_retry(result.eventId)),
          ),
        );
      case AndroidSystemShareRouteOutcome.targetIdentityInvalid:
        _deferred.add(result.eventId);
        showAppToast(
          l10n.androidSystemShareTargetNeedsReselection,
          tone: AppToastTone.warning,
          action: AppToastAction(
            label: l10n.androidSystemShareChooseAction,
            onPressed: () => _askAgain(result.eventId),
          ),
        );
      case AndroidSystemShareRouteOutcome.missingEvent:
        break;
    }
  }

  String _nameOf(String peerId) {
    for (final candidate in targets.devices()) {
      if (candidate.uid == peerId) return candidate.label;
    }
    return peerId;
  }

  /// The identity the share was pinned to when its device was picked, null
  /// when the device no longer has it.
  String? _pinnedHash(String peerId, String eventId) {
    final pinned = _inbox.event(eventId)?.targetPublicKeyHash;
    return pinned == null ||
            pinned.isEmpty ||
            targets.identityHashFor(peerId) != pinned
        ? null
        : pinned;
  }

  Future<bool> _sendText(String peerId, AndroidSystemShareEvent event) async {
    final pinnedHash = _pinnedHash(peerId, event.id);
    if (pinnedHash == null) return false;
    return WsSvrManager().sendQuickTextToAcknowledged(
      peerId,
      event.text,
      source: 'android-system-share',
      intentId: jsonEncode(<String>[event.id, pinnedHash]),
      expectedPublicKeyHash: pinnedHash,
    );
  }

  Future<bool> _sendItem(
    String peerId,
    AndroidSystemShareEvent event,
    AndroidSystemShareItem item,
  ) async {
    final pinnedHash = _pinnedHash(peerId, event.id);
    if (pinnedHash == null) return false;
    var size = item.size;
    var name = item.displayName;
    var lastModified = event.receivedAt;
    if (size == null) {
      final metadata = await AndroidDocumentPicker.shared.metadata(item.uri);
      if (metadata == null || metadata.size < 0) return false;
      size = metadata.size;
      if (name.isEmpty) name = metadata.name;
      if (metadata.lastModified > 0) lastModified = metadata.lastModified;
    }
    return WsSvrManager().sendQuickPickedFileToDurably(
      peerId,
      PickedTransferFile(
        name: name,
        size: size,
        lastModified: lastModified,
        androidContentUri: item.uri,
      ),
      source: 'android-system-share-file',
      intentId: jsonEncode(<String>[event.id, item.uri, pinnedHash]),
      expectedPublicKeyHash: pinnedHash,
    );
  }
}
