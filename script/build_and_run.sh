#!/usr/bin/env bash
case "${BASH:-}" in
  */bash|bash) ;;
  *) exec /usr/bin/env bash "$0" "$@" ;;
esac

set -euo pipefail

MODE="${1:-run}"
APP_NAME="whisper"
DEBUG_APP_BUNDLE="build/macos/Build/Products/Debug/whisper.app"
RELEASE_APP_BUNDLE="build/macos/Build/Products/Release/whisper.app"
X64_DERIVED_DATA="${WHISPER_MACOS_X64_DERIVED_DATA:-build/macos-x64}"
X64_RELEASE_APP_BUNDLE="$X64_DERIVED_DATA/Build/Products/Release/whisper.app"
PACKAGES_DIR="build/macos-packages"
DEBUG_ENTITLEMENTS="macos/Runner/DebugProfile.entitlements"
RELEASE_ENTITLEMENTS="macos/Runner/Release.entitlements"
INTEL_VIRTUAL_HID_ENTITLEMENTS="macos/Runner/IntelVirtualHID.entitlements"
SIGN_IDENTITY="${WHISPER_MACOS_SIGN_IDENTITY:-Whisper Local Development}"
RESOLVED_SIGN_IDENTITY=""
KEYCHAIN="${WHISPER_MACOS_KEYCHAIN:-${HOME}/Library/Keychains/login.keychain-db}"
KEYCHAIN_PASSWORD="${WHISPER_MACOS_KEYCHAIN_PASSWORD:-whisper-ci}"
CERTIFICATE_P12_BASE64="${WHISPER_MACOS_CERTIFICATE_P12_BASE64:-}"
CERTIFICATE_PASSWORD="${WHISPER_MACOS_CERTIFICATE_PASSWORD:-}"
REQUIRE_STABLE_SIGNING="${WHISPER_MACOS_REQUIRE_STABLE_SIGNING:-0}"
DMG_ROOT="${WHISPER_MACOS_DMG_ROOT:-dmg-root}"
DMG_PATH="${WHISPER_MACOS_DMG_PATH:-whisper.dmg}"
ARM64_DMG_PATH="${WHISPER_MACOS_ARM64_DMG_PATH:-whisper-arm64.dmg}"
X64_DMG_PATH="${WHISPER_MACOS_X64_DMG_PATH:-whisper-x86_64.dmg}"
DMG_APP_BUNDLE_NAME="Whisper.app"
DMG_LAYOUT="script/dmg_layout.DS_Store"
TEMP_DIRS=()
CLEAN_MACOS_NATIVE_ASSET_STAGING_ON_EXIT=0
FLUTTER_UPDATE_ARGS=()
if [[ -n "${WHISPER_UPDATE_CHANNEL:-}" ]]; then
  FLUTTER_UPDATE_ARGS+=(
    "--dart-define=WHISPER_UPDATE_CHANNEL=${WHISPER_UPDATE_CHANNEL}"
  )
fi
# WHISPER_DART_DEFINES adds more, separated by spaces.
for extra_define in ${WHISPER_DART_DEFINES:-}; do
  FLUTTER_UPDATE_ARGS+=("--dart-define=${extra_define}")
done

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

cleanup_temp_dirs() {
  if [[ ${#TEMP_DIRS[@]} -eq 0 ]]; then
    return
  fi

  local temp_dir
  for temp_dir in "${TEMP_DIRS[@]}"; do
    rm -rf "$temp_dir"
  done
}

cleanup_macos_native_asset_staging() {
  # Flutter stages every macOS architecture at the same path. An Intel
  # cross-build can otherwise leave x86_64 dylibs for the next arm64 build.
  rm -rf build/native_assets/macos .dart_tool/flutter_build
}

prepare_macos_native_asset_staging() {
  local required_arch="$1"
  local binary
  local architectures

  if [[ ! -d build/native_assets/macos ]]; then
    if compgen -G '.dart_tool/flutter_build/*/native_assets.json' >/dev/null; then
      cleanup_macos_native_asset_staging
    fi
    return
  fi

  while IFS= read -r -d '' binary; do
    if ! file "$binary" | grep -q 'Mach-O'; then
      continue
    fi
    architectures="$(lipo -archs "$binary")"
    if [[ " $architectures " != *" $required_arch "* ]]; then
      cleanup_macos_native_asset_staging
      return
    fi
  done < <(find build/native_assets/macos -type f -print0)
}

cleanup() {
  cleanup_temp_dirs
  if [[ "$CLEAN_MACOS_NATIVE_ASSET_STAGING_ON_EXIT" == "1" ]]; then
    cleanup_macos_native_asset_staging
  fi
}
trap cleanup EXIT

ensure_local_signing_identity() {
  if security find-certificate -c "$SIGN_IDENTITY" "$KEYCHAIN" >/dev/null 2>&1; then
    return
  fi

  local tmpdir
  tmpdir="$(mktemp -d)"
  TEMP_DIRS+=("$tmpdir")

  openssl req -newkey rsa:2048 -nodes \
    -keyout "$tmpdir/key.pem" \
    -x509 -days 3650 \
    -out "$tmpdir/cert.pem" \
    -subj "/CN=$SIGN_IDENTITY/" \
    -addext "extendedKeyUsage=codeSigning" \
    -addext "keyUsage=digitalSignature" >/dev/null 2>&1

  openssl pkcs12 -legacy -export \
    -inkey "$tmpdir/key.pem" \
    -in "$tmpdir/cert.pem" \
    -out "$tmpdir/cert.p12" \
    -name "$SIGN_IDENTITY" \
    -passout pass:whisper-dev >/dev/null 2>&1

  security import "$tmpdir/cert.p12" \
    -k "$KEYCHAIN" \
    -P "whisper-dev" \
    -T /usr/bin/codesign \
    -T /usr/bin/security
}

use_ci_keychain_if_needed() {
  if [[ -n "${WHISPER_MACOS_KEYCHAIN:-}" || -z "${RUNNER_TEMP:-}" ]]; then
    return
  fi
  KEYCHAIN="$RUNNER_TEMP/whisper-signing.keychain-db"
}

unlock_signing_keychain() {
  if [[ ! -f "$KEYCHAIN" ]]; then
    security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
  fi
  security set-keychain-settings -lut 21600 "$KEYCHAIN"
  security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"

  local existing_keychain
  local existing_keychains=()
  while IFS= read -r existing_keychain; do
    existing_keychain="$(
      printf '%s\n' "$existing_keychain" |
        sed -E 's/^[[:space:]]*"//; s/"[[:space:]]*$//'
    )"
    if [[ -n "$existing_keychain" && "$existing_keychain" != "$KEYCHAIN" ]]; then
      existing_keychains+=("$existing_keychain")
    fi
  done < <(security list-keychains -d user)
  security list-keychains -d user -s "$KEYCHAIN" "${existing_keychains[@]}"
}

import_stable_signing_identity() {
  if [[ -z "$CERTIFICATE_P12_BASE64" ]]; then
    if [[ "$REQUIRE_STABLE_SIGNING" == "1" ]]; then
      echo "WHISPER_MACOS_CERTIFICATE_P12_BASE64 is required for stable CI signing" >&2
      exit 1
    fi
    ensure_local_signing_identity
    return
  fi
  if [[ -z "$CERTIFICATE_PASSWORD" ]]; then
    echo "WHISPER_MACOS_CERTIFICATE_PASSWORD is required when importing a signing certificate" >&2
    exit 1
  fi

  use_ci_keychain_if_needed
  unlock_signing_keychain

  local tmpdir
  tmpdir="$(mktemp -d)"
  TEMP_DIRS+=("$tmpdir")

  printf '%s' "$CERTIFICATE_P12_BASE64" |
    openssl base64 -A -d -out "$tmpdir/cert.p12"

  if ! security find-certificate -c "$SIGN_IDENTITY" "$KEYCHAIN" >/dev/null 2>&1; then
    security import "$tmpdir/cert.p12" \
      -k "$KEYCHAIN" \
      -P "$CERTIFICATE_PASSWORD" \
      -T /usr/bin/codesign \
      -T /usr/bin/security
    security set-key-partition-list \
      -S apple-tool:,apple:,codesign: \
      -s \
      -k "$KEYCHAIN_PASSWORD" \
      "$KEYCHAIN" >/dev/null
  fi
}

resolve_signing_identity() {
  local identity_line
  identity_line="$(
    security find-identity -p codesigning "$KEYCHAIN" |
      awk -v identity="$SIGN_IDENTITY" \
        'index($0, "\"" identity "\"") || $2 == identity { print; exit }'
  )"

  if [[ -z "$identity_line" ]]; then
    echo "Signing identity '$SIGN_IDENTITY' was not found in $KEYCHAIN" >&2
    echo "Available code signing identities in $KEYCHAIN:" >&2
    security find-identity -p codesigning "$KEYCHAIN" >&2 || true
    exit 1
  fi

  RESOLVED_SIGN_IDENTITY="$(awk '{print $2}' <<<"$identity_line")"
}

ensure_signing_identity() {
  import_stable_signing_identity
  resolve_signing_identity
}

sign_app() {
  local app_bundle="$1"
  local entitlements="$2"
  # Releases run with the hardened runtime. Without it any process of the
  # user can load its own code into Whisper (DYLD_INSERT_LIBRARIES, say in the
  # login item's plist) and use Whisper's Accessibility and Screen Recording
  # grants. Its library check wants a team ID, which this identity lacks, so
  # the entitlements turn that check off; DYLD_ variables stay ignored.
  # Debug builds keep the Dart JIT and stay without it.
  local runtime=()
  if [[ "${3:-}" == "release" ]]; then
    runtime=(--options runtime)
  fi
  ensure_signing_identity
  # The microphone driver sits in Resources, where --deep does not reach. It
  # is signed on its own, with the app's certificate: the app installs it
  # only when that certificate signed it.
  local driver="$app_bundle/Contents/Resources/WhisperMicrophone.driver"
  if [[ -d "$driver" ]]; then
    /usr/bin/codesign --force --options runtime \
      --sign "$RESOLVED_SIGN_IDENTITY" \
      --keychain "$KEYCHAIN" \
      "$driver"
  fi
  /usr/bin/codesign --force --deep ${runtime[@]+"${runtime[@]}"} \
    --sign "$RESOLVED_SIGN_IDENTITY" \
    --keychain "$KEYCHAIN" \
    --entitlements "$entitlements" \
    "$app_bundle"
  /usr/bin/codesign --verify --deep --strict --verbose=2 "$app_bundle"
}

build_debug_app() {
  local host_arch
  local entitlements
  host_arch="$(uname -m)"
  entitlements="$DEBUG_ENTITLEMENTS"
  if [[ "$host_arch" == "x86_64" ]]; then
    entitlements="$INTEL_VIRTUAL_HID_ENTITLEMENTS"
  fi
  prepare_macos_native_asset_staging "$host_arch"
  flutter build macos --debug "${FLUTTER_UPDATE_ARGS[@]}"
  dart script/prune_flutter_assets.dart macos \
    "$DEBUG_APP_BUNDLE/Contents/Frameworks/App.framework/Versions/A/Resources/flutter_assets"
  script/build_whisper_microphone.sh --embed "$DEBUG_APP_BUNDLE"
  sign_app "$DEBUG_APP_BUNDLE" "$entitlements"
}

# `flutter build macos` produces both architectures on any host. The arguments
# are the ones that will be packaged.
build_universal_release_app() {
  local arch
  for arch in "$@"; do
    prepare_macos_native_asset_staging "$arch"
  done
  flutter build macos "${FLUTTER_UPDATE_ARGS[@]}"
  dart script/prune_flutter_assets.dart macos \
    "$RELEASE_APP_BUNDLE/Contents/Frameworks/App.framework/Versions/A/Resources/flutter_assets"
  script/build_whisper_microphone.sh --embed "$RELEASE_APP_BUNDLE"
}

# Turns a universal app into the one for a single kind of Mac.
finish_release_app() {
  local app_bundle="$1"
  local arch="$2"
  local entitlements="$RELEASE_ENTITLEMENTS"
  if [[ "$arch" == "x86_64" ]]; then
    entitlements="$INTEL_VIRTUAL_HID_ENTITLEMENTS"
  fi
  thin_bundle_to_architecture "$app_bundle" "$arch"
  verify_bundle_architecture "$app_bundle" "$arch"
  sign_app "$app_bundle" "$entitlements" release
}

build_release_app() {
  local host_arch
  host_arch="$(uname -m)"
  build_universal_release_app "$host_arch"
  finish_release_app "$RELEASE_APP_BUNDLE" "$host_arch"
}

# Both packages from one build, each from its own copy of the universal app.
package_all_release_dmgs() {
  local arch
  local app_bundle

  build_universal_release_app arm64 x86_64
  rm -rf "$PACKAGES_DIR"
  for arch in arm64 x86_64; do
    app_bundle="$PACKAGES_DIR/$arch/whisper.app"
    mkdir -p "$PACKAGES_DIR/$arch"
    cp -R "$RELEASE_APP_BUNDLE" "$app_bundle"
    finish_release_app "$app_bundle" "$arch"
  done
  package_release_dmg "$PACKAGES_DIR/arm64/whisper.app" "$ARM64_DMG_PATH"
  package_release_dmg "$PACKAGES_DIR/x86_64/whisper.app" "$X64_DMG_PATH"
}

# Must run before signing: this rewrites the binaries.
thin_bundle_to_architecture() {
  local app_bundle="$1"
  local arch="$2"
  local binary
  local kind

  while IFS= read -r -d '' binary; do
    # Read the whole output: with pipefail, `file | grep -q` can lose to SIGPIPE.
    kind="$(file -b "$binary")"
    if [[ "$kind" != *Mach-O* || "$(lipo -archs "$binary")" != *" "* ]]; then
      continue
    fi
    lipo -thin "$arch" "$binary" -output "$binary.thin"
    mv "$binary.thin" "$binary"
  done < <(find "$app_bundle/Contents" -type f -print0)
}

verify_bundle_architecture() {
  local app_bundle="$1"
  local required_arch="$2"
  local binary
  local kind
  local architectures

  while IFS= read -r -d '' binary; do
    kind="$(file -b "$binary")"
    if [[ "$kind" != *Mach-O* ]]; then
      continue
    fi
    architectures="$(lipo -archs "$binary")"
    if [[ "$architectures" != "$required_arch" ]]; then
      echo "Expected only $required_arch: $binary ($architectures)" >&2
      exit 1
    fi
  done < <(
    find "$app_bundle/Contents/MacOS" "$app_bundle/Contents/Frameworks" \
      -type f -print0
  )
}

build_release_x64_app() {
  CLEAN_MACOS_NATIVE_ASSET_STAGING_ON_EXIT=1
  prepare_macos_native_asset_staging x86_64
  flutter build macos --release --config-only "${FLUTTER_UPDATE_ARGS[@]}"
  xcodebuild \
    -workspace macos/Runner.xcworkspace \
    -scheme Runner \
    -configuration Release \
    -destination 'platform=macOS,arch=x86_64' \
    -derivedDataPath "$X64_DERIVED_DATA" \
    ARCHS=x86_64 \
    ONLY_ACTIVE_ARCH=YES \
    CODE_SIGNING_ALLOWED=NO \
    build
  dart script/prune_flutter_assets.dart macos \
    "$X64_RELEASE_APP_BUNDLE/Contents/Frameworks/App.framework/Versions/A/Resources/flutter_assets"
  script/build_whisper_microphone.sh --embed "$X64_RELEASE_APP_BUNDLE"
  thin_bundle_to_architecture "$X64_RELEASE_APP_BUNDLE" x86_64
  verify_bundle_architecture "$X64_RELEASE_APP_BUNDLE" x86_64
  sign_app "$X64_RELEASE_APP_BUNDLE" "$INTEL_VIRTUAL_HID_ENTITLEMENTS" release
}

package_release_dmg() {
  local app_bundle="${1:-$RELEASE_APP_BUNDLE}"
  local dmg_path="${2:-$DMG_PATH}"

  rm -rf "$DMG_ROOT" "$dmg_path"
  mkdir -p "$DMG_ROOT"
  cp -R "$app_bundle" "$DMG_ROOT/$DMG_APP_BUNDLE_NAME"
  ln -s /Applications "$DMG_ROOT/Applications"
  # Prebuilt by script/make_dmg_layout.py: release runners have no Finder to script.
  cp "$DMG_LAYOUT" "$DMG_ROOT/.DS_Store"
  hdiutil create -volname "Whisper" -srcfolder "$DMG_ROOT" -ov -format UDZO \
    -imagekey zlib-level=9 "$dmg_path"
  hdiutil verify "$dmg_path"
}

# The project keeps a deployment target that newer Xcode releases refuse to
# build. When the installed SDK needs a later one, raise it for this build
# only, so that an Xcode which still accepts the project's target, such as the
# one release builds run on, keeps producing an app for the older systems.
apply_macos_deployment_target_floor() {
  local sdk_path
  local sdk_minimum
  local project_target
  local override_dir

  sdk_path="$(xcrun --sdk macosx --show-sdk-path 2>/dev/null || true)"
  sdk_minimum="$(
    /usr/bin/plutil -extract SupportedTargets.macosx.MinimumDeploymentTarget \
      raw "$sdk_path/SDKSettings.json" 2>/dev/null || true
  )"
  project_target="$(
    sed -n 's/^[[:space:]]*MACOSX_DEPLOYMENT_TARGET = \([0-9.]*\);$/\1/p' \
      macos/Runner.xcodeproj/project.pbxproj | sort -V | head -n 1
  )"
  if [[ ! "$sdk_minimum" =~ ^[0-9]+(\.[0-9]+)*$ || -z "$project_target" ]]; then
    return
  fi
  if [[ "$(printf '%s\n%s\n' "$sdk_minimum" "$project_target" |
    sort -V | head -n 1)" == "$sdk_minimum" ]]; then
    return
  fi

  override_dir="$(mktemp -d)"
  TEMP_DIRS+=("$override_dir")
  printf 'MACOSX_DEPLOYMENT_TARGET = %s\n' "$sdk_minimum" \
    >"$override_dir/deployment-target.xcconfig"
  # xcodebuild applies this file over every target, plugins included.
  export XCODE_XCCONFIG_FILE="$override_dir/deployment-target.xcconfig"
  echo "This Xcode builds for macOS $sdk_minimum or later;" \
    "using that instead of the project's $project_target." >&2
}

open_app() {
  /usr/bin/open -n "$DEBUG_APP_BUNDLE"
}

run_debug_app() {
  pkill -x "$APP_NAME" >/dev/null 2>&1 || true
  build_debug_app
  open_app
}

apply_macos_deployment_target_floor

case "$MODE" in
  run)
    run_debug_app
    ;;
  --debug|debug)
    pkill -x "$APP_NAME" >/dev/null 2>&1 || true
    build_debug_app
    lldb -- "$DEBUG_APP_BUNDLE/Contents/MacOS/$APP_NAME"
    ;;
  --logs|logs)
    run_debug_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    pkill -x "$APP_NAME" >/dev/null 2>&1 || true
    build_debug_app
    WHISPER_REMOTE_INPUT_TRACE=1 \
      "$DEBUG_APP_BUNDLE/Contents/MacOS/$APP_NAME"
    ;;
  --verify|verify)
    run_debug_app
    sleep 2
    pgrep -x "$APP_NAME" >/dev/null
    ;;
  package-macos|--package-macos|release|--release)
    build_release_app
    package_release_dmg "$RELEASE_APP_BUNDLE"
    ;;
  package-macos-x64|--package-macos-x64)
    if [[ -z "${WHISPER_MACOS_DMG_PATH+x}" ]]; then
      DMG_PATH="whisper-x86_64.dmg"
    fi
    build_release_x64_app
    package_release_dmg "$X64_RELEASE_APP_BUNDLE"
    ;;
  package-macos-all|--package-macos-all)
    package_all_release_dmgs
    ;;
  *)
    echo "usage: $0 [run|--debug|--logs|--telemetry|--verify|package-macos|package-macos-x64|package-macos-all]" >&2
    exit 2
    ;;
esac
