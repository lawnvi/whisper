import 'package:flutter/foundation.dart';

/// What a stream is told about swiping past finished ads: how often to look
/// and the words that say an ad can be swiped away. The phone's agent also
/// wants its ad mark on the screen and no countdown in the text
/// (`AdSwipePolicy.java`).
@immutable
class AdSwipeRule {
  const AdSwipeRule({required this.seconds, required this.words});

  /// From a viewer's `viewport`, cut to what a phone is willing to look for.
  /// Null when it says nothing about ads, as older viewers do.
  static AdSwipeRule? fromWire(Map<String, Object?> payload) {
    final seconds = payload[_secondsKey];
    if (seconds is! int) {
      return null;
    }
    final words = payload[_wordsKey];
    return AdSwipeRule(
      seconds: seconds.clamp(0, 60),
      words: words is List ? clean(words.whereType<String>()) : const [],
    );
  }

  static const off = AdSwipeRule(seconds: 0, words: []);
  static const maxWords = 8;
  static const maxRunes = 30;
  static const _secondsKey = 'adSwipe';
  static const _wordsKey = 'adSwipeWords';

  /// Between looks; 0: off.
  final int seconds;

  /// Any one of them will do; none: the agent's own.
  final List<String> words;

  Map<String, Object?> toWire() => {_secondsKey: seconds, _wordsKey: words};

  /// Trimmed, without empty or repeated ones, within the limits.
  static List<String> clean(Iterable<String> words) => {
    for (final word in words)
      if (word.trim() case final kept when kept.isNotEmpty)
        String.fromCharCodes(kept.runes.take(maxRunes)).trim(),
  }.take(maxWords).toList();

  @override
  bool operator ==(Object other) =>
      other is AdSwipeRule &&
      other.seconds == seconds &&
      listEquals(other.words, words);

  @override
  int get hashCode => Object.hash(seconds, Object.hashAll(words));
}
