#!/usr/bin/env bash
# Print the certificate that actually signed the app installed on a phone.
#
# Google Sign-In on Android matches package name + SHA-1 of the certificate on
# the INSTALLED APK against the Android OAuth clients in the Google Cloud
# project. Play re-signs every upload with its App Signing key, and the SHA-1
# shown in Play Console › Setup › App signing has been observed NOT to match
# what Play ships. The only trustworthy source is the APK on a phone that
# installed from Play — which is what this script reads.
#
#   scripts/play_installed_signer.sh                 # default flavour, single device
#   scripts/play_installed_signer.sh prod            # flavour name (see FLAVOURS)
#   scripts/play_installed_signer.sh prod ZY22ABC123 # + adb serial when several devices
#   PACKAGE=com.example.other scripts/play_installed_signer.sh   # override package
#
# Output: installer, signer DN and SHA-1 (uppercased, colon-separated) ready
# to paste into Google Auth Platform › Clients › Create client › Android.
# Exit 2 if the installed build did not come from the Play Store.
set -euo pipefail

# Map a Gradle product flavour → applicationId. There is a single flavour
# today (android/app/build.gradle.kts has no productFlavors), so every name
# resolves to the same package; add cases here if flavours are added.
# (Plain `case`, not `declare -A`: macOS ships bash 3.2.)
package_for_flavour() {
  case "$1" in
    default|prod|production) echo "com.coursefisher.app" ;;
    *) return 1 ;;
  esac
}

FLAVOUR="${1:-default}"
SERIAL="${2:-}"

if [ -n "${PACKAGE:-}" ]; then
  PKG="$PACKAGE"
elif ! PKG="$(package_for_flavour "$FLAVOUR")"; then
  echo "Unknown flavour '$FLAVOUR'. Known: default, prod, production (or set PACKAGE=...)" >&2
  exit 1
fi

command -v adb >/dev/null || { echo "adb not found on PATH" >&2; exit 1; }

ADB=(adb)
if [ -n "$SERIAL" ]; then
  ADB+=(-s "$SERIAL")
else
  count="$(adb devices | grep -c 'device$' || true)"
  if [ "$count" -ne 1 ]; then
    echo "Need exactly one connected device, or pass a serial as the 2nd argument. 'adb devices -l' shows:" >&2
    adb devices -l >&2
    exit 1
  fi
fi

# apksigner ships with build-tools; pick the newest installed version.
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
APKSIGNER="$(ls -d "$SDK"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1 || true)"
[ -x "$APKSIGNER" ] || { echo "apksigner not found under $SDK/build-tools — install Android build-tools" >&2; exit 1; }

DEVICE_LABEL="$("${ADB[@]}" shell getprop ro.product.model | tr -d '\r')"
echo "Device   : ${SERIAL:-$(adb devices | awk 'NR==2{print $1}')} ($DEVICE_LABEL)"
echo "Package  : $PKG"

APK_PATH="$("${ADB[@]}" shell pm path "$PKG" | tr -d '\r' | grep '^package:' | head -1 | sed 's/^package://')"
[ -n "$APK_PATH" ] || { echo "$PKG is not installed on this device" >&2; exit 1; }
echo "APK path : $APK_PATH"

INSTALLER="$("${ADB[@]}" shell dumpsys package "$PKG" | tr -d '\r' | grep -m1 -E 'installerPackageName=' | sed 's/.*installerPackageName=//' || true)"
echo "Installer: ${INSTALLER:-unknown}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
"${ADB[@]}" pull "$APK_PATH" "$WORK/installed.apk" >/dev/null 2>&1

CERTS="$("$APKSIGNER" verify --print-certs "$WORK/installed.apk")"
DN="$(echo "$CERTS" | grep -m1 'Signer #1 certificate DN' | sed 's/.*DN: //')"
SHA1_RAW="$(echo "$CERTS" | grep -m1 'Signer #1 certificate SHA-1 digest' | awk '{print $NF}')"
SHA1="$(echo "$SHA1_RAW" | tr 'a-f' 'A-F' | sed 's/../&:/g; s/:$//')"

echo "Signer DN: $DN"
echo
echo "=== Paste into Google Auth Platform › Clients › Create client › Android ==="
echo "Package name : $PKG"
echo "SHA-1        : $SHA1"
echo

if [ "$INSTALLER" != "com.android.vending" ]; then
  echo "WARNING: this build was NOT installed from the Play Store (installer='${INSTALLER:-none}')." >&2
  echo "         The SHA-1 above is the sideload/debug signer, not Play's App Signing key." >&2
  echo "         Install the app from the Play listing (internal/closed testing) and re-run." >&2
  exit 2
fi
echo "Installed from Play — this SHA-1 is the one Google checks for Play users."
