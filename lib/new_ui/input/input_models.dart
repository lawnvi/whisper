import 'package:flutter/foundation.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/new_ui/input/input_rules.dart';
import 'package:whisper/remote_input/remote_input_layout.dart';

// What the keyboard and mouse page shows, as `ShellInputController` gives it.

/// One screen on the canvas: a whole device, its displays drawn apart.
@immutable
class InputScreen {
  const InputScreen({
    required this.peerId,
    required this.name,
    required this.isSelf,
    required this.bounds,
    required this.displays,
    required this.main,
    required this.device,
    required this.status,
  });

  final String peerId, name;
  final bool isSelf;
  final RemoteInputScreenRect bounds;

  /// Placed in the arrangement, like [bounds].
  final List<RemoteInputScreenRect> displays;

  /// The display with the menu bar, one of [displays], which also shows the
  /// status.
  final RemoteInputScreenRect main;

  /// Null for this device.
  final DeviceData? device;
  final InputScreenStatus status;
}

enum InputCandidateState { available, unsupported }

@immutable
class InputCandidate {
  const InputCandidate({required this.device, required this.state});

  final DeviceData device;
  final InputCandidateState state;

  bool get enabled => state == InputCandidateState.available;
}

/// What the line under the canvas is about.
sealed class InputFooter {
  const InputFooter();
}

class InputFooterHint extends InputFooter {
  const InputFooterHint();
}

class InputFooterExit extends InputFooter {
  const InputFooterExit(this.shortcut);

  final String shortcut;
}

/// Sharing is on but the pointer is kept here. [shortcut] is how to undo it,
/// null when the system did not give this app the keys.
class InputFooterLocked extends InputFooter {
  const InputFooterLocked(this.shortcut);

  final String? shortcut;
}

class InputFooterNoTargets extends InputFooter {
  const InputFooterNoTargets();
}

class InputFooterPermission extends InputFooter {
  const InputFooterPermission();
}

class InputFooterFailed extends InputFooter {
  const InputFooterFailed();
}

class InputFooterScreen extends InputFooter {
  const InputFooterScreen({
    required this.screen,
    required this.side,
    required this.failure,
  });

  final InputScreen screen;
  final InputSide side;

  /// Why it says 没有连上, with a retry beside it. Null when it is fine.
  final InputFailure? failure;
}
