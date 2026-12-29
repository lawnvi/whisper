import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release workflow publishes normalized artifact file names', () {
    final workflow = File('.github/workflows/release.yml').readAsStringSync();

    expect(workflow, contains('PACKAGE_VERSION='));
    expect(workflow, contains(r'whisper-${PACKAGE_VERSION}-macos-arm64.dmg'));
    expect(workflow, contains(r'whisper-${PACKAGE_VERSION}-macos-x86_64.dmg'));
    expect(workflow, contains(r'whisper-${PACKAGE_VERSION}-ios-unsigned.ipa'));
    expect(
      workflow,
      contains(r'whisper-$($env:PACKAGE_VERSION)-windows-x86_64.exe'),
    );
    expect(workflow, contains(r'whisper-${PACKAGE_VERSION}-linux-amd64.deb'));
    expect(workflow, contains(r'whisper-${PACKAGE_VERSION}-linux-x86_64.rpm'));
    expect(
      workflow,
      contains(r'whisper-${PACKAGE_VERSION}-linux-x86_64.AppImage'),
    );
    expect(
      workflow,
      contains(r'whisper-${PACKAGE_VERSION}-android-universal.apk'),
    );
    expect(
      workflow,
      contains(r'whisper-${PACKAGE_VERSION}-android-arm64-v8a.apk'),
    );
    expect(
      workflow,
      contains(r'whisper-${PACKAGE_VERSION}-android-armeabi-v7a.apk'),
    );
    expect(
      workflow,
      contains(r'whisper-${PACKAGE_VERSION}-android-x86_64.apk'),
    );
  });

  test('release assets are published once for each release trigger', () {
    final workflow = File('.github/workflows/release.yml').readAsStringSync();
    final releaseActions = RegExp(
      'uses: softprops/action-gh-release@',
    ).allMatches(workflow);

    expect(workflow, contains('publish-release:'));
    expect(workflow, contains('uses: actions/download-artifact@v4'));
    expect(workflow, contains('merge-multiple: true'));
    expect(workflow, contains('      - build-on-macos'));
    expect(workflow, contains('      - package-windows'));
    expect(workflow, contains('      - build-on-linux'));
    expect(workflow, contains('files: release-assets/**/*'));
    expect(workflow, contains('overwrite_files: true'));
    expect(releaseActions.length, 2);
    expect(
      workflow,
      contains("if: \${{ startsWith(github.ref, 'refs/tags/') }}"),
    );
    expect(
      workflow,
      contains("if: \${{ github.event_name == 'workflow_dispatch' }}"),
    );
  });

  test('a manual run of every platform replaces the whole dev release', () {
    final workflow = File('.github/workflows/release.yml').readAsStringSync();
    final publish = workflow.substring(workflow.indexOf('  publish-release:'));
    final allTarget = publish.substring(
      publish.indexOf("inputs.target == 'all' &&"),
      publish.indexOf("inputs.target == 'macos' &&"),
    );

    for (final job in <String>[
      'build-on-macos',
      'package-windows',
      'build-on-linux',
    ]) {
      expect(allTarget, contains("needs.$job.result == 'success'"));
    }
    // The macOS packages keep the requested version in their names.
    final macos = workflow.substring(
      workflow.indexOf('  build-on-macos:'),
      workflow.indexOf('  build-on-windows:'),
    );
    expect(macos, contains(r'PACKAGE_VERSION="$REQUESTED_VERSION"'));
    expect(
      workflow,
      contains('Verify manually published version matches pubspec version'),
    );
  });

  test('manually rebuilt macOS packages can update their dev release', () {
    final workflow = File('.github/workflows/release.yml').readAsStringSync();

    expect(workflow, contains('publish:'));
    final publish = workflow.substring(workflow.indexOf('  publish-release:'));
    expect(publish, contains("inputs.target == 'macos' &&"));
    expect(workflow, contains('inputs.publish'));
    expect(workflow, contains("inputs.version != ''"));
    expect(workflow, contains("format('dev-v{0}', inputs.version)"));
    expect(publish, contains("needs.build-on-macos.result == 'success'"));
  });
}
