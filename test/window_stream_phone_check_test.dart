import 'package:flutter_test/flutter_test.dart';
import 'package:whisper/window_stream/adb/adb_host_client.dart';
import 'package:whisper/window_stream/adb/phone_check_schedule.dart';
import 'package:whisper/window_stream/android/phone_trust.dart';

/// Whisper used to ask a phone it could not stream again every 4 seconds,
/// and without a pause while another phone was offline in adb's list. Each
/// question starts a process on the phone: it kept one warm for hours with
/// nothing to see on the computer.
void main() {
  AdbDevice phone(int transport) => AdbDevice(
    serial: 'phone',
    state: AdbDeviceState.device,
    transportId: transport,
  );

  late int asked;
  late PhoneCheckResult answer;
  late PhoneCheckSchedule checks;
  setUp(() {
    asked = 0;
    answer = PhoneCheckResult.answered;
    checks = PhoneCheckSchedule((device) async {
      asked++;
      await Future<void>.delayed(const Duration(seconds: 1));
      return answer;
    });
  });

  testWidgets('a phone that answered is left alone until something changes', (
    tester,
  ) async {
    for (var i = 0; i < 600; i++) {
      checks.listed(phone(1));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump(const Duration(days: 1));
    expect(asked, 1);

    checks.listed(phone(2)); // Plugged in again.
    await tester.pump(const Duration(seconds: 2));
    expect(asked, 2);

    checks.again('phone'); // Its Whisper connected.
    await tester.pump(const Duration(seconds: 2));
    expect(asked, 3);

    checks.forget('phone');
    checks.again('phone');
    await tester.pump(const Duration(days: 1));
    expect(asked, 3);
  });

  testWidgets('a phone that does not answer gets a few more tries', (
    tester,
  ) async {
    answer = PhoneCheckResult.unanswered;
    final tries = 1 + PhoneCheckSchedule.retryDelays.length;
    checks.listed(phone(1));
    for (var i = 0; i < 600; i++) {
      checks.listed(phone(1));
      await tester.pump(const Duration(seconds: 1));
    }
    expect(asked, tries);

    checks.again('phone');
    await tester.pump(const Duration(seconds: 2));
    expect(asked, tries + 1);
    checks.clear();
    await tester.pump(const Duration(days: 1));
    expect(asked, tries + 1);
  });

  // Pairing finishes, or the cable is plugged in again, while the phone is
  // still answering: that answer is out of date and nothing else asks.
  testWidgets('news during a question leads to one more', (tester) async {
    checks.listed(phone(1));
    await tester.pump(const Duration(milliseconds: 500));
    checks
      ..again('phone')
      ..again('phone');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(minutes: 5));
    expect(asked, 2);

    checks.again('phone');
    await tester.pump(const Duration(milliseconds: 500));
    checks
      ..forget('phone')
      ..listed(phone(2));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(minutes: 5));
    expect(asked, 4);
  });

  test('no answer is not taken for a phone without Whisper', () async {
    Future<PhoneWhisperIdentity?> read(AdbShellResult result) =>
        PhoneTrust.read(_Adb(result), 'phone');
    const missing = 'Error while accessing provider: Could not find provider';
    expect(
      await read(
        const AdbShellResult(exitCode: 1, stdout: '', stderr: missing),
      ),
      isNull,
    );
    // The connection broke before the command ended.
    await expectLater(
      read(const AdbShellResult(exitCode: -1, stdout: '', stderr: '')),
      throwsA(anything),
    );
  });
}

class _Adb extends AdbHostClient {
  _Adb(this.result);

  final AdbShellResult result;

  @override
  Future<AdbShellResult> shell(
    String serial,
    String command, {
    Duration timeout = const Duration(seconds: 20),
  }) async => result;
}
