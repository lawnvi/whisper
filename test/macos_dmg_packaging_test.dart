import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release workflow builds both signed DMGs on one runner', () {
    final workflow = File('.github/workflows/release.yml').readAsStringSync();

    expect(workflow, contains('runs-on: macos-15'));
    expect(workflow, contains('architecture: arm64'));
    expect(workflow, isNot(contains('runs-on: macos-15-intel')));
    expect(workflow, contains("flutter-version: '3.44.9'"));
    expect(workflow, contains('script/build_and_run.sh package-macos-all\n'));
    expect(workflow, contains(r'whisper-${PACKAGE_VERSION}-macos-arm64.dmg'));
    expect(workflow, contains(r'whisper-${PACKAGE_VERSION}-macos-x86_64.dmg'));
    expect(workflow, contains('WHISPER_MACOS_CERTIFICATE_P12_BASE64'));
    expect(workflow, contains('WHISPER_MACOS_REQUIRE_STABLE_SIGNING: "1"'));
  });

  test('only an Xcode that needs it gets a later deployment target', () {
    final script = File('script/build_and_run.sh').readAsStringSync();
    final project = File(
      'macos/Runner.xcodeproj/project.pbxproj',
    ).readAsStringSync();

    // Release builds keep supporting the systems the project targets.
    expect(project, contains('MACOSX_DEPLOYMENT_TARGET = 10.15;'));
    expect(project, isNot(contains('MACOSX_DEPLOYMENT_TARGET = 12')));

    final floor = RegExp(
      r'apply_macos_deployment_target_floor\(\) \{[\s\S]*?\n\}',
    ).firstMatch(script)!.group(0)!;
    expect(floor, contains('SupportedTargets.macosx.MinimumDeploymentTarget'));
    final override = floor.indexOf('export XCODE_XCCONFIG_FILE=');
    expect(override, isNot(-1));
    // Both ways out come first: an unreadable SDK, and one that still accepts
    // the project's target.
    expect(
      RegExp(r'\n    return\n').allMatches(floor.substring(0, override)),
      hasLength(2),
    );
    expect(
      script,
      contains('\napply_macos_deployment_target_floor\n\ncase "\$MODE" in'),
    );
  });

  test(
    'release workflow disables experimental Flutter Swift Package Manager',
    () {
      final workflow = File('.github/workflows/release.yml').readAsStringSync();
      final disableSpm = workflow.indexOf(
        'flutter config --no-enable-swift-package-manager',
      );
      final installDependencies = workflow.indexOf(
        'name: Install dependencies',
      );

      expect(disableSpm, isNot(-1));
      expect(installDependencies, isNot(-1));
      expect(disableSpm, lessThan(installDependencies));
    },
  );

  test('release DMG contains an Applications drop target', () {
    final workflow = File('.github/workflows/release.yml').readAsStringSync();
    final packageScript = File('script/build_and_run.sh').readAsStringSync();

    expect(workflow, contains('script/build_and_run.sh package-macos-all'));
    expect(packageScript, contains(r'mkdir -p "$DMG_ROOT"'));
    expect(
      packageScript,
      contains(r'ln -s /Applications "$DMG_ROOT/Applications"'),
    );
    expect(packageScript, contains(r'-srcfolder "$DMG_ROOT"'));
    expect(
      packageScript,
      isNot(
        contains('-srcfolder build/macos/Build/Products/Release/whisper.app'),
      ),
    );
  });

  test('release DMG carries its prebuilt Finder window layout', () {
    final packageScript = File('script/build_and_run.sh').readAsStringSync();

    expect(File('script/dmg_layout.DS_Store').existsSync(), isTrue);
    expect(packageScript, contains('DMG_LAYOUT="script/dmg_layout.DS_Store"'));
    expect(packageScript, contains(r'cp "$DMG_LAYOUT" "$DMG_ROOT/.DS_Store"'));
  });

  test('macOS package script can import a stable signing certificate', () {
    final script = File('script/build_and_run.sh').readAsStringSync();

    expect(script, contains('WHISPER_MACOS_CERTIFICATE_P12_BASE64'));
    expect(script, contains('WHISPER_MACOS_CERTIFICATE_PASSWORD'));
    expect(script, contains(r'security import "$tmpdir/cert.p12"'));
    expect(script, contains('security set-key-partition-list'));
    expect(script, contains('WHISPER_MACOS_REQUIRE_STABLE_SIGNING'));
    expect(
      script,
      contains(r'security find-identity -p codesigning "$KEYCHAIN"'),
    );
    expect(
      script,
      isNot(contains(r'security find-identity -p codesigning -v "$KEYCHAIN"')),
    );
    expect(script, contains('RESOLVED_SIGN_IDENTITY'));
    expect(script, contains(r'--sign "$RESOLVED_SIGN_IDENTITY"'));
    expect(script, contains(r'--keychain "$KEYCHAIN"'));
    expect(script, contains('TEMP_DIRS=()'));
    expect(script, contains('cleanup_temp_dirs'));
    expect(script, isNot(contains("trap 'rm -rf \"\$tmpdir\"' RETURN")));
  });

  test('macOS package script can cross-build an Intel-only package', () {
    final script = File('script/build_and_run.sh').readAsStringSync();

    expect(script, contains('package-macos-x64'));
    expect(script, contains("-destination 'platform=macOS,arch=x86_64'"));
    expect(script, contains('ARCHS=x86_64'));
    expect(script, contains('ONLY_ACTIVE_ARCH=YES'));
    expect(script, contains('verify_bundle_architecture'));
    expect(script, contains('DMG_PATH="whisper-x86_64.dmg"'));
    expect(script, contains('cleanup_macos_native_asset_staging'));
    expect(script, contains('rm -rf build/native_assets/macos'));
    expect(script, contains('.dart_tool/flutter_build'));
    expect(script, contains('prepare_macos_native_asset_staging x86_64'));
  });

  // Signed the other way round, Intel Macs lose the virtual keyboard and mouse,
  // and Apple silicon Macs get a permission meant only for Intel.
  test('only the Intel package gets the virtual HID permission', () {
    final script = File('script/build_and_run.sh').readAsStringSync();
    final finish = RegExp(
      r'finish_release_app\(\) \{[\s\S]*?\n\}',
    ).firstMatch(script)!.group(0)!;

    expect(finish, contains(r'entitlements="$RELEASE_ENTITLEMENTS"'));
    expect(
      finish,
      contains(
        'if [[ "\$arch" == "x86_64" ]]; then\n'
        '    entitlements="\$INTEL_VIRTUAL_HID_ENTITLEMENTS"',
      ),
    );
    // Thinning rewrites the binaries, so it comes before the signature.
    expect(
      finish.indexOf('thin_bundle_to_architecture'),
      lessThan(finish.indexOf('sign_app')),
    );
  });

  test('macOS package script can be launched through sh', () async {
    final result = await Process.run('sh', [
      'script/build_and_run.sh',
      '__invalid__',
    ]);

    expect(result.exitCode, 2);
    expect(result.stderr, contains('usage:'));
    expect(result.stderr, isNot(contains('syntax error')));
    expect(result.stderr, isNot(contains('unbound variable')));
  }, skip: Platform.isWindows);
}
