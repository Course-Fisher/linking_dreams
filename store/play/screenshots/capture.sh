#!/usr/bin/env bash
# Capture real Play Store screenshots from a connected device or emulator.
#
#   ./capture.sh            # capture one screenshot, named by timestamp
#   ./capture.sh home       # capture and name it 01-home.png (prefix auto-increments)
#
# Requires: adb on PATH, one device connected (`adb devices`), the RELEASE build
# of the app installed and signed in with a demo account that has enrolments.
set -euo pipefail

OUT_DIR="$(cd "$(dirname "$0")" && pwd)"
command -v adb >/dev/null || { echo "adb not found on PATH" >&2; exit 1; }
[ "$(adb devices | grep -c 'device$')" -eq 1 ] || {
  echo "Need exactly one connected device. 'adb devices' shows:" >&2
  adb devices >&2; exit 1
}

# Play rejects cluttered status bars; demo mode pins a clean one.
enable_demo_mode() {
  adb shell settings put global sysui_demo_allowed 1
  adb shell am broadcast -a com.android.systemui.demo -e command enter >/dev/null
  adb shell am broadcast -a com.android.systemui.demo -e command clock -e hhmm 0930 >/dev/null
  adb shell am broadcast -a com.android.systemui.demo -e command battery -e level 100 -e plugged false >/dev/null
  adb shell am broadcast -a com.android.systemui.demo -e command network -e wifi show -e level 4 >/dev/null
  adb shell am broadcast -a com.android.systemui.demo -e command network -e mobile show -e level 4 -e datatype false >/dev/null
  adb shell am broadcast -a com.android.systemui.demo -e command notifications -e visible false >/dev/null
}
trap 'adb shell am broadcast -a com.android.systemui.demo -e command exit >/dev/null 2>&1 || true' EXIT

enable_demo_mode
sleep 1

if [ $# -ge 1 ]; then
  n=$(printf '%02d' $(( $(ls "$OUT_DIR"/[0-9][0-9]-*.png 2>/dev/null | wc -l) + 1 )))
  name="${n}-${1}.png"
else
  name="shot-$(date +%H%M%S).png"
fi

adb exec-out screencap -p > "$OUT_DIR/$name"
size=$(python3 -c "import struct,sys;d=open('$OUT_DIR/$name','rb').read(24);print('x'.join(map(str,struct.unpack('>II',d[16:24]))))" 2>/dev/null || echo "?")
echo "saved $name  ($size)"
echo "Play needs 2-8 phone screenshots; you now have $(ls "$OUT_DIR"/*.png 2>/dev/null | wc -l | tr -d ' ')."
