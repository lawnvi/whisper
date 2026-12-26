import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/ad_swipe_rule.dart';

/// Whether streamed short-drama apps are swiped on to the next episode once
/// an ad has run its time, and how often the phone looks. The phone's agent
/// does the looking and the swiping (`AdSwipe.java`); off until chosen here,
/// because apps on the phone can tell that an accessibility service runs.
class AdSwipeSetting extends ChangeNotifier {
  /// The apps the agent knows the ads of (`AdSwipe.APPS`).
  static const Set<String> apps = {'com.kylin.read', 'com.phoenix.read'};
  static const List<int> intervals = [3, 5, 10];
  static const int defaultSeconds = 5;

  /// How Hongguo 7.5.1 says that an ad can be swiped away.
  static const List<String> defaultWords = ['上滑继续', '继续上滑', '上滑精彩继续'];
  static const _onKey = 'window_stream.ad_swipe';
  static const _secondsKey = 'window_stream.ad_swipe_seconds';
  static const _wordsKey = 'window_stream.ad_swipe_words';

  bool _on = false;
  int _seconds = defaultSeconds;
  List<String> _words = defaultWords;
  Future<void>? _loaded;

  bool get on => _on;
  int get seconds => _seconds;

  List<String> get words => _words;

  /// What a stream is told.
  AdSwipeRule get active =>
      _on ? AdSwipeRule(seconds: _seconds, words: _words) : AdSwipeRule.off;

  static String join(List<String> words) => words.join('，');
  static List<String> split(String typed) =>
      AdSwipeRule.clean(typed.split(RegExp('[,，、;；\\n]')));

  /// Reads what was chosen before (once).
  Future<void> load() => _loaded ??= () async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final seconds = prefs.getInt(_secondsKey);
      _on = prefs.getBool(_onKey) ?? false;
      _seconds = intervals.contains(seconds) ? seconds! : defaultSeconds;
      final words = AdSwipeRule.clean(prefs.getStringList(_wordsKey) ?? []);
      _words = words.isEmpty ? defaultWords : words;
      notifyListeners();
    } catch (_) {
      // Settings unavailable: it stays off.
    }
  }();

  Future<void> setOn(bool value) async {
    await load();
    _on = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onKey, value);
  }

  Future<void> setSeconds(int value) async {
    await load();
    _seconds = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_secondsKey, value);
  }

  /// None, or the usual ones: nothing is kept, so a later version's words
  /// apply.
  Future<void> setWords(List<String> value) async {
    await load();
    final usual = value.isEmpty || listEquals(value, defaultWords);
    _words = usual ? defaultWords : value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (usual) {
      await prefs.remove(_wordsKey);
    } else {
      await prefs.setStringList(_wordsKey, value);
    }
  }
}
