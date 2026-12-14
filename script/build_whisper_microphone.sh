#!/usr/bin/env bash
# Builds, signs and (with --install) installs the Whisper Microphone driver
# (macos/WhisperMicrophone/), the virtual microphone another device's
# microphone plays into. --remove takes it away. Installing and removing ask
# for an administrator password and restart Core Audio: all sound on this Mac
# stops for a second or two.
#
# The app carries it too (script/build_and_run.sh runs --embed) and installs
# it from Settings; --install here is for working on the driver itself.
#
#   script/build_whisper_microphone.sh                build into build/macos-microphone
#   script/build_whisper_microphone.sh --install      build, then install
#   script/build_whisper_microphone.sh --remove       uninstall
#   script/build_whisper_microphone.sh --embed <app>  build unsigned into the app's
#                                                     Resources; signing the app signs it
set -euo pipefail

cd "$(dirname "$0")/.."
SOURCE_DIR="macos/WhisperMicrophone"
OUT_DIR="build/macos-microphone"
BUNDLE="$OUT_DIR/WhisperMicrophone.driver"
HAL_DIR="/Library/Audio/Plug-Ins/HAL"
INSTALLED="$HAL_DIR/WhisperMicrophone.driver"
# The feasibility probe of 2026-12-14 (docs/records), removed on install.
OLD_PROBE="$HAL_DIR/WhisperMicProbe.driver"
SIGN_IDENTITY="${WHISPER_MACOS_SIGN_IDENTITY:-Whisper Local Development}"
MODE="${1:-build}"

run_as_admin() {
  local command="$1"
  local escaped="${command//\\/\\\\}"
  escaped="${escaped//\"/\\\"}"
  /usr/bin/osascript -e "do shell script \"$escaped\" with prompt \"Whisper needs to install its microphone driver.\" with administrator privileges"
}

restart_core_audio="launchctl kickstart -k system/com.apple.audio.coreaudiod 2>/dev/null || killall coreaudiod"

if [[ "$MODE" == "--remove" ]]; then
  run_as_admin "rm -rf '$INSTALLED' '$OLD_PROBE'; $restart_core_audio"
  echo "Removed $INSTALLED"
  exit 0
fi

if [[ "$MODE" == "--embed" ]]; then
  BUNDLE="${2:?usage: --embed <app bundle>}/Contents/Resources/WhisperMicrophone.driver"
fi
rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS"
cp "$SOURCE_DIR/Info.plist" "$BUNDLE/Contents/Info.plist"
clang -arch arm64 -arch x86_64 -mmacosx-version-min=10.15 -O2 -Wall -Wextra -Werror \
  -bundle -o "$BUNDLE/Contents/MacOS/WhisperMicrophone" \
  "$SOURCE_DIR/WhisperMicrophone.c" -framework CoreFoundation
if [[ "$MODE" == "--embed" ]]; then
  echo "Embedded $BUNDLE"
  exit 0
fi
codesign --force --timestamp=none --options runtime --sign "$SIGN_IDENTITY" "$BUNDLE"
echo "Built $BUNDLE"

if [[ "$MODE" == "--install" ]]; then
  source_path="$(cd "$OUT_DIR" && pwd)/WhisperMicrophone.driver"
  run_as_admin "rm -rf '$INSTALLED' '$OLD_PROBE' && ditto '$source_path' '$INSTALLED' && chown -R root:wheel '$INSTALLED' && (xattr -cr '$INSTALLED' || true) && ($restart_core_audio)"
  echo "Installed $INSTALLED"
fi
