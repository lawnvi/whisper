import 'dart:async';

import 'package:flutter/material.dart';
import 'package:whisper/new_ui/input/input_controller.dart';
import 'package:whisper/new_ui/input/input_rules.dart';
import 'package:whisper/new_ui/share/share_parts.dart';
import 'package:whisper/new_ui/shell/shell_parts.dart';
import 'package:whisper/theme/whisper_ui.dart';

/// `2560×1440`, or how many screens there are when there are several.
String inputResolutionText(BuildContext context, InputScreen screen) {
  final l10n = context.shellL10n;
  if (screen.displays.length > 1) {
    return l10n.inputScreenCount(screen.displays.length);
  }
  return l10n.inputResolution(screen.bounds.width, screen.bounds.height);
}

/// `.gs-foot`: one line, 28 high, whatever it says, so that the canvas above
/// never moves.
class InputFooterBar extends StatelessWidget {
  const InputFooterBar({super.key, required this.controller});

  final ShellInputController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.wc;
    final l10n = context.shellL10n;
    const type = WhisperType(touch: false);
    final muted = TextStyle(fontSize: type.note, color: c.ink2);
    Widget line(String text, {Color? color}) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: color == null ? muted : muted.copyWith(color: color),
    );
    final footer = controller.footer;
    final children = <Widget>[
      switch (footer) {
        InputFooterHint() => const Spacer(),
        InputFooterExit(:final shortcut) => Expanded(
          child: _KeyHint(
            shortcut: shortcut,
            message: context.shellL10n.inputHintExit,
          ),
        ),
        InputFooterLocked(:final shortcut) =>
          shortcut == null
              ? Expanded(child: line(l10n.inputHintLockedNoKey))
              : Expanded(
                  child: _KeyHint(
                    shortcut: shortcut,
                    message: l10n.inputHintLocked,
                  ),
                ),
        InputFooterNoTargets() => Expanded(
          child: line(l10n.remoteInputWorkspaceNoTargets),
        ),
        InputFooterPermission() => Expanded(
          child: line(l10n.inputPermissionNeeded, color: c.warn),
        ),
        InputFooterFailed() => Expanded(
          child: line(l10n.connectFailed, color: c.warn),
        ),
        InputFooterScreen() => const SizedBox.shrink(),
      },
    ];
    if (footer is InputFooterPermission) {
      children.addAll([
        const SizedBox(width: 8),
        ShareButton(
          label: l10n.shareOpenSettings,
          onTap: () => unawaited(controller.openPermission()),
        ),
      ]);
    }
    if (footer is InputFooterScreen) {
      final screen = footer.screen;
      final failure = footer.failure;
      final resolution = inputResolutionText(context, screen);
      final place = switch (footer.side) {
        InputSide.right => l10n.inputSideRight,
        InputSide.left => l10n.inputSideLeft,
        InputSide.above => l10n.inputSideAbove,
        InputSide.below => l10n.inputSideBelow,
        InputSide.elsewhere => l10n.inputSideElsewhere,
      };
      children
        ..clear()
        ..addAll([
          Expanded(
            child: Row(
              children: [
                Flexible(
                  flex: 3,
                  child: Text(
                    screen.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: type.note,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: line(
                    failure == null
                        ? l10n.inputDetail(resolution, place)
                        : resolution,
                  ),
                ),
                if (failure != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 3,
                    child: line(_failureText(context, failure), color: c.warn),
                  ),
                ],
              ],
            ),
          ),
          if (failure != null) ...[
            const SizedBox(width: 8),
            ShareButton(
              label: l10n.retry,
              onTap: () => unawaited(controller.retry(screen.peerId)),
            ),
          ],
          const SizedBox(width: 8),
          // The word lines up with the canvas; its padding hangs outside.
          Transform.translate(
            offset: const Offset(14, 0),
            child: ShareButton(
              label: l10n.inputRemove,
              kind: ShareButtonKind.plain,
              onTap: () => unawaited(controller.remove(screen.peerId)),
            ),
          ),
        ]);
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 28),
      child: Row(children: children),
    );
  }
}

String _failureText(BuildContext context, InputFailure failure) {
  final l10n = context.shellL10n;
  return switch (failure) {
    InputFailure.localNotTrusting => l10n.inputReasonNotTrusted,
    InputFailure.peerNotTrusting => l10n.inputReasonPeerNotTrusting,
    InputFailure.unsupported => l10n.inputReasonUnsupported,
    InputFailure.blocked => l10n.inputReasonBlocked,
    InputFailure.peerPermission => l10n.inputReasonPeerPermission,
    InputFailure.busy => l10n.inputReasonBusy,
    InputFailure.other => l10n.connectFailed,
  };
}

/// A line with a shortcut in it, the keys in a `kbd`. [message] is the line
/// with one placeholder where they go. For the way back, which cannot be left
/// out: the page cannot be clicked while the pointer is on another screen.
class _KeyHint extends StatelessWidget {
  const _KeyHint({required this.shortcut, required this.message});

  final String shortcut;
  final String Function(String) message;

  @override
  Widget build(BuildContext context) {
    final c = context.wc;
    const type = WhisperType(touch: false);
    const mark = '\u0000';
    final parts = message(mark).split(mark);
    final style = TextStyle(fontSize: type.note, color: c.ink2);
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(text: parts.first),
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: c.group,
                borderRadius: BorderRadius.circular(WhisperRadius.xs),
                boxShadow: WhisperShadow.e1(Theme.of(context).brightness),
              ),
              child: Text(
                shortcut,
                style: TextStyle(fontSize: type.tiny, height: 1, color: c.ink),
              ),
            ),
          ),
          if (parts.length > 1) TextSpan(text: parts.last),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
