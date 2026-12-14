import 'package:whisper/theme/radix_colors.dart';

/// DESIGN.md `voice-orb`: the orb on the microphone page. It shows what the
/// phone hears, so it is the one coloured, moving gradient in the interface.
/// The same in light and dark.
abstract final class WhisperVoiceOrb {
  /// The sky from top to bottom, the current wandering through it, the clouds.
  static const top = Radix.blue4;
  static const mid = Radix.blue8;
  static const deep = Radix.blue9;
  static const swirl = Radix.indigo9;
  static const cloud = Radix.white;

  /// Grey and asleep, it goes this far toward the page: to white on a light
  /// one, to black on a dark one.
  static const asleepLight = .3, asleepDark = .45;

  /// Its diameter, open and silent. Closed it is [asleep] of that, at full
  /// voice [loud], held down [pressed].
  static const size = 216.0;
  static const asleep = .86, loud = 1.16, pressed = .94;

  /// How fast the clouds drift: closed, open, and added at full voice.
  static const driftAsleep = .3, driftLive = 1.0, driftVoice = 2.4;

  /// The glow round it reaches this far (of the radius) open and silent, and
  /// all the way at full voice.
  static const auraSilent = .12;

  /// Each time the voice jumps by [rippleOnset] above [rippleFloor], a ring
  /// goes out from the rim to [rippleReach] of the radius and fades, over
  /// `WhisperLoops.wave`; no more often than [rippleGap].
  static const rippleFloor = .22, rippleOnset = .12, rippleReach = .55;
  static const rippleGap = Duration(milliseconds: 280);

  /// It breathes all the time, a little; while connecting deeper, at
  /// `WhisperLoops.wave`.
  static const breathe = Duration(milliseconds: 4200);
  static const breath = .012, connectingBreath = .035;
}
