import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:whisper/helper/desktop_quick_send_hotkey.dart';
import 'package:whisper/helper/desktop_window_attention.dart';
import 'package:whisper/helper/toast.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/page/device_list/quick_send_targets.dart';
import 'package:whisper/socket/svrmanager.dart';
import 'package:whisper/state/desktop_quick_send_inbox.dart';
import 'package:whisper/widget/desktop_quick_send_dialog.dart';

/// Quick send on a desktop: what the shortcut, the tray and the system's share
/// menu put in [DesktopQuickSendInbox] is shown with a choice of devices, then
/// sent to the one picked.
class DesktopQuickSendFlow {
  DesktopQuickSendFlow({
    required this.context,
    required this.targets,
    required this.selectedPeerId,
  });

  /// Null once the window's page is gone.
  final BuildContext? Function() context;
  final QuickSendTargets targets;

  /// The device on screen, offered first.
  final String? Function() selectedPeerId;

  final DesktopQuickSendInbox _inbox = DesktopQuickSendInbox.shared;
  late final DesktopQuickSendHotKeyController _hotKey =
      DesktopQuickSendHotKeyController(inbox: _inbox);
  bool _dialogVisible = false;
  bool _scheduled = false;

  /// The device is chosen already: no dialog meanwhile.
  bool _sendingDirectly = false;
  String? _lastPresentedDraftId;

  void start() {
    unawaited(
      _inbox.setClipboardCaptureHandler(
        (nativeEntryId) => _hotKey.captureClipboard(
          revealWindow: revealDesktopWindowForAttention,
          nativeEntryId: nativeEntryId,
        ),
      ),
    );
    _inbox.addListener(_onInboxChanged);
    unawaited(_initialize());
  }

  void stop() {
    _inbox.removeListener(_onInboxChanged);
    unawaited(_inbox.setClipboardCaptureHandler(null));
    unawaited(_hotKey.unregister());
  }

  /// Asks where the clipboard should go.
  Future<void> sendClipboard() =>
      _hotKey.captureClipboard(revealWindow: revealDesktopWindowForAttention);

  /// One click sends: no chooser, the device has been picked.
  Future<void> sendClipboardTo(String peerId) async {
    _sendingDirectly = true;
    try {
      final result = await _hotKey.captureClipboard(revealWindow: () async {});
      if (result.isAccepted) await _sendTo(peerId);
    } finally {
      _sendingDirectly = false;
    }
  }

  /// Asks where the files should go.
  Future<void> sendFiles(List<String> paths) async {
    await _inbox.addSystemShare(filePaths: paths);
    await revealDesktopWindowForAttention();
  }

  /// Shows the dialog when something is waiting that has not been shown yet.
  void present() {
    if (_sendingDirectly || _scheduled || !_canPresent) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      unawaited(_present());
    });
    // The callback alone does not ask for a frame.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool get _canPresent =>
      context() != null &&
      targets.loaded &&
      !_dialogVisible &&
      !_inbox.isSending &&
      _inbox.hasPendingDrafts &&
      _inbox.drafts.last.id != _lastPresentedDraftId;

  Future<void> _initialize() async {
    await _inbox.initialize();
    final shouldPresent = _inbox.takePresentationRequest();
    if (!shouldPresent && _inbox.hasPendingDrafts) {
      _lastPresentedDraftId = _inbox.drafts.last.id;
    }
    _showRejection();
    final registered = await _hotKey.register(
      revealWindow: revealDesktopWindowForAttention,
    );
    final l10n = _l10n;
    if (l10n == null) return;
    if (!registered) {
      showAppToast(
        l10n.desktopQuickSendShortcutUnavailable,
        tone: AppToastTone.warning,
      );
    }
    present();
  }

  AppLocalizations? get _l10n => switch (context()) {
    final context? => AppLocalizations.of(context)!,
    null => null,
  };

  void _onInboxChanged() {
    _showRejection();
    present();
  }

  void _showRejection() {
    final l10n = _l10n;
    if (l10n == null) return;
    final rejection = _inbox.takePendingRejection();
    if (rejection == null) return;
    final message = switch (rejection.reason) {
      DesktopQuickSendRejectionReason.draftLimitExceeded =>
        l10n.desktopQuickSendDraftLimit,
      DesktopQuickSendRejectionReason.fileLimitExceeded =>
        l10n.desktopQuickSendFileLimit,
      DesktopQuickSendRejectionReason.textLimitExceeded =>
        l10n.desktopQuickSendTextLimit,
      DesktopQuickSendRejectionReason.pathLimitExceeded ||
      DesktopQuickSendRejectionReason.invalidPath =>
        l10n.desktopQuickSendInvalidPath,
      DesktopQuickSendRejectionReason.clipboardSnapshotUnavailable =>
        l10n.desktopQuickSendClipboardSnapshotUnavailable,
    };
    showAppToast(message, tone: AppToastTone.warning);
    unawaited(_inbox.acknowledgePresentedRejection());
  }

  Future<void> _present() async {
    final page = context();
    if (page == null || !_canPresent) return;
    _lastPresentedDraftId = _inbox.drafts.last.id;
    _dialogVisible = true;
    String? peerId;
    try {
      targets.refresh();
      peerId = await showDesktopQuickSendDialog(
        page,
        drafts: _inbox.drafts,
        targets: targets,
        initialPeerId:
            _inbox.drafts.first.preferredTargetPeerId ?? selectedPeerId(),
      );
    } finally {
      _dialogVisible = false;
    }
    if (peerId != null) await _sendTo(peerId);
    present();
  }

  Future<void> _sendTo(String peerId) async {
    final l10n = _l10n;
    if (l10n == null) return;
    targets.refresh();
    if (!targets.value.any((candidate) => candidate.id == peerId)) {
      showAppToast(
        l10n.desktopQuickSendFailedRetained,
        tone: AppToastTone.error,
      );
      return;
    }
    DesktopQuickSendOutcome outcome;
    try {
      final result = await _inbox.sendPendingTo(
        peerId: peerId,
        trustedIdentityHashFor: targets.identityHashFor,
        sendText: (targetPeerId, draftId, pinnedHash, text) =>
            WsSvrManager().sendQuickTextToAcknowledged(
              targetPeerId,
              text,
              source: 'desktop-quick-send',
              intentId: jsonEncode(<String>[draftId, pinnedHash]),
              expectedPublicKeyHash: pinnedHash,
            ),
        sendFile: (targetPeerId, fileIntentId, pinnedHash, path) =>
            WsSvrManager().sendQuickFileToDurably(
              targetPeerId,
              path,
              source: 'desktop-quick-send-file',
              intentId: fileIntentId,
              expectedPublicKeyHash: pinnedHash,
            ),
      );
      outcome = result.outcome;
    } on Object {
      outcome = DesktopQuickSendOutcome.retained;
    }
    if (context() == null) return;
    final (message, tone) = switch (outcome) {
      DesktopQuickSendOutcome.completed => (
        l10n.desktopQuickSendSent,
        AppToastTone.success,
      ),
      DesktopQuickSendOutcome.targetConflict => (
        l10n.desktopQuickSendTargetConflict,
        AppToastTone.warning,
      ),
      DesktopQuickSendOutcome.targetIdentityInvalid => (
        l10n.desktopQuickSendTargetNeedsReselection,
        AppToastTone.warning,
      ),
      DesktopQuickSendOutcome.retained => (
        l10n.desktopQuickSendFailedRetained,
        AppToastTone.error,
      ),
    };
    showAppToast(message, tone: tone);
  }
}
