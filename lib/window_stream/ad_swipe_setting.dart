import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether streamed short-drama apps are swiped on to the next episode once
/// an ad has run its time, and how often the phone looks. The phone's agent
/// does the looking and the swiping (`AdSwipe.java`); off until chosen here,
/// because apps on the phone can tell that an accessibility service runs.
class AdSwipeSetting extends ChangeNotifier {
  /// The apps the agent knows the ads of (`AdSwipe.APPS`).
  static const Set<String> apps = {'com.kylin.read', 'com.phoenix.read'};
  static const List<int> intervals = [3, 5, 10];
  static const int defaultSeconds = 5;
  static const _onKey = 'window_stream.ad_swipe';
  static const _secondsKey = 'window_stream.ad_swipe_seconds';

  bool _on = false;
  int _seconds = defaultSeconds;
  Future<void>? _loaded;

  bool get on => _on;
  int get seconds => _seconds;

  /// What a stream is told: the seconds between looks, 0 for off.
  int get active => _on ? _seconds : 0;

  /// Reads what was chosen before (once).
  Future<void> load() => _loaded ??= () async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final seconds = prefs.getInt(_secondsKey);
      _on = prefs.getBool(_onKey) ?? false;
      _seconds = intervals.contains(seconds) ? seconds! : defaultSeconds;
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
}
