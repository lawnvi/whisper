import 'dart:async';

import 'adb_host_client.dart';

/// How a look at a phone ended, as far as looking again goes.
enum PhoneCheckResult {
  /// The phone answered. It would say the same again until something changes.
  answered,

  /// No answer (slow, busy, going away): worth a few more tries.
  unanswered,
}

/// Decides when a phone adb lists is asked who its Whisper is.
///
/// Every question starts a process on the phone (`content call`: about a
/// second, 0.4 s of it CPU), so there is no polling: a phone nobody paired
/// can stay plugged in for days. It is asked once per adb connection, and
/// [again] when something happened that can change the answer.
class PhoneCheckSchedule {
  PhoneCheckSchedule(this._check);

  /// Waits before the further tries when a phone does not answer.
  static const retryDelays = [
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(minutes: 1),
  ];

  final Future<PhoneCheckResult> Function(AdbDevice device) _check;
  final _phones = <String, _Phone>{};

  /// adb lists [device] as usable. The whole list comes again whenever any
  /// device in it stirs, many times a minute while a wireless phone is
  /// offline, so only a new connection is a reason to ask.
  void listed(AdbDevice device) {
    final phone = _phones.putIfAbsent(device.serial, _Phone.new);
    final known = phone.device;
    phone.device = device;
    if (known == null || known.transportId != device.transportId) {
      _ask(phone);
    }
  }

  /// Something happened that can change what the phone [serial] answers.
  void again(String serial) {
    final phone = _phones[serial];
    if (phone != null && phone.device != null) {
      _ask(phone);
    }
  }

  /// The phone [serial] is no longer usable, or what it had here was lost:
  /// it counts as new when it is [listed] next.
  void forget(String serial) {
    final phone = _phones[serial];
    if (phone == null) {
      return;
    }
    phone.device = null;
    phone.retry?.cancel();
    if (!phone.asking) {
      _phones.remove(serial);
    }
  }

  void clear() => _phones.keys.toList().forEach(forget);

  void _ask(_Phone phone) {
    phone.retries = 0;
    unawaited(_run(phone));
  }

  Future<void> _run(_Phone phone) async {
    phone.retry?.cancel();
    if (phone.asking) {
      // What it is answering now may already be out of date.
      phone.askAgain = true;
      return;
    }
    phone.asking = true;
    var device = phone.device;
    var result = PhoneCheckResult.answered;
    var serial = '';
    while (device != null) {
      serial = device.serial;
      phone.askAgain = false;
      try {
        result = await _check(device);
      } catch (_) {
        result = PhoneCheckResult.unanswered;
      }
      device = phone.askAgain ? phone.device : null;
    }
    phone.asking = false;
    if (phone.device == null) {
      _phones.remove(serial);
    } else if (result == PhoneCheckResult.unanswered &&
        phone.retries < retryDelays.length) {
      phone.retry = Timer(
        retryDelays[phone.retries++],
        () => unawaited(_run(phone)),
      );
    }
  }
}

class _Phone {
  /// As adb lists it now; null once it is forgotten.
  AdbDevice? device;
  bool asking = false;
  bool askAgain = false;
  int retries = 0;
  Timer? retry;
}
