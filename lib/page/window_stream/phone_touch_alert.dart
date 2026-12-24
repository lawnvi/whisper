import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../helper/toast.dart';
import '../../l10n/app_localizations.dart';
import '../../window_stream/android/agent/android_agent_source.dart';
import '../../window_stream/window_stream_coordinator.dart';
import 'package:whisper/theme/whisper_ui.dart';
import 'package:whisper/widget/glass_dialog.dart';

/// Tells the desktop user when a phone's own screen stopped taking touches
/// because of a page streaming left behind, and offers to close that page.
class PhoneTouchAlertHost extends StatefulWidget {
  const PhoneTouchAlertHost({super.key, required this.child});

  final Widget child;

  @override
  State<PhoneTouchAlertHost> createState() => _PhoneTouchAlertHostState();
}

class _PhoneTouchAlertHostState extends State<PhoneTouchAlertHost> {
  StreamSubscription<PhoneTouchAlert>? _alerts;
  PhoneTouchAlert? _alert;
  BlockedApp? _app;
  String _label = '';
  bool _fixing = false;

  @override
  void initState() {
    super.initState();
    _alerts = WindowStreamCoordinator.shared.touchAlerts.listen(_onAlert);
  }

  @override
  void dispose() {
    _alerts?.cancel();
    super.dispose();
  }

  Future<void> _onAlert(PhoneTouchAlert alert) async {
    if (_alert != null) {
      return;
    }
    final app = alert.apps.first;
    var label = app.appId;
    try {
      for (final entry in await alert.source.apps()) {
        if (entry.id == app.appId) {
          label = entry.label;
          break;
        }
      }
    } catch (_) {
      // The package name will do.
    }
    if (!mounted) {
      return;
    }
    unawaited(windowManager.show());
    unawaited(windowManager.focus());
    setState(() {
      _alert = alert;
      _app = app;
      _label = label;
    });
  }

  Future<void> _fix() async {
    final alert = _alert;
    final app = _app;
    if (alert == null || app == null || _fixing) {
      return;
    }
    setState(() => _fixing = true);
    final l10n = AppLocalizations.of(context)!;
    final ok = await alert.source
        .repairTouch(app.taskId)
        .catchError((_) => false);
    if (!mounted) {
      return;
    }
    setState(() {
      _alert = null;
      _fixing = false;
    });
    showAppToast(
      ok ? l10n.windowStreamTouchBlockedFixed : l10n.remoteFilesFailed,
      tone: ok ? AppToastTone.success : AppToastTone.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    final alert = _alert;
    return Stack(
      children: [
        widget.child,
        if (alert != null)
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: ColoredBox(
                color: context.wc.scrim,
                child: _card(context, alert),
              ),
            ),
          ),
      ],
    );
  }

  Widget _card(BuildContext context, PhoneTouchAlert alert) {
    final l10n = AppLocalizations.of(context)!;
    return WhisperAlertDialog(
      icon: _fixing
          ? const CupertinoActivityIndicator(radius: 17)
          : Icon(
              CupertinoIcons.hand_raised_slash_fill,
              size: 34,
              color: context.wc.warn,
            ),
      title: l10n.windowStreamTouchBlockedTitle(alert.source.info.name),
      content: Text(l10n.windowStreamTouchBlockedBody(_label)),
      actions: [
        WhisperDialogButton(
          label: l10n.windowStreamTouchBlockedLater,
          onPressed: () => setState(() => _alert = null),
        ),
        WhisperDialogButton(
          label: l10n.windowStreamTouchBlockedFix,
          prominent: true,
          onPressed: _fixing ? null : () => unawaited(_fix()),
        ),
      ],
    );
  }
}
