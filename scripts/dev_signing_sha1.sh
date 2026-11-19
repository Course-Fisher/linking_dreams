#!/usr/bin/env bash
# Print the SHA-1 of the project-local DEBUG signing key, formatted for the
# Google Cloud console.
#
# Why this key exists: Google allows one registration per (package name, SHA-1)
# pair across ALL Cloud projects. The stock ~/.android/debug.keystore is shared
# by every app on the machine, and its pairing with com.coursefisher.app was
# already claimed by a project we don't control — so Google Sign-In failed on
# every local build with "[28444] Developer console is not set up correctly"
# and the console refused to register the pair again. android/dev-debug.keystore
# is unique to this repo, so it registers cleanly.
#
#   scripts/dev_signing_sha1.sh
#
# Register the printed value at Google Auth Platform › Clients › Create client
# › Android, with the package name shown. No app rebuild is needed afterwards —
# the Android client only has to EXIST for the pair; nothing references its id.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KEYSTORE="$HERE/android/dev-debug.keystore"
ALIAS="coursefisher-dev"
STOREPASS="android"
PKG="com.coursefisher.app"

if [ ! -f "$KEYSTORE" ]; then
  echo "Missing $KEYSTORE" >&2
  echo "Recreate it with:" >&2
  echo "  keytool -genkeypair -v -keystore \"$KEYSTORE\" -storetype PKCS12 \\" >&2
  echo "    -alias $ALIAS -keyalg RSA -keysize 2048 -validity 10950 \\" >&2
  echo "    -storepass $STOREPASS -keypass $STOREPASS \\" >&2
  echo "    -dname \"CN=Course Fisher Dev, OU=Development, O=Course Fisher, L=Kathmandu, C=NP\"" >&2
  echo "NOTE: a regenerated key has a DIFFERENT SHA-1 and must be re-registered." >&2
  exit 1
fi

command -v keytool >/dev/null || { echo "keytool not on PATH (install a JDK)" >&2; exit 1; }

SHA1="$(keytool -list -v -keystore "$KEYSTORE" -alias "$ALIAS" -storepass "$STOREPASS" 2>/dev/null \
  | grep -m1 'SHA1:' | awk '{print $2}')"
[ -n "$SHA1" ] || { echo "Could not read SHA-1 from $KEYSTORE (wrong alias or password?)" >&2; exit 1; }

echo "=== Google Auth Platform › Clients › Create client › Android ==="
echo "Package name : $PKG"
echo "SHA-1        : $SHA1"
echo
echo "This is the key every LOCAL build (debug, and release without"
echo "android/key.properties) is signed with. Play builds use the Play signing"
echo "key instead, which is registered separately."
