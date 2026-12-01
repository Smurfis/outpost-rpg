#!/usr/bin/env bash
set -euo pipefail
apk="$1"
out="$2"
pkg=com.fivestarinteractive.outpost.voxel.native05probe
capture() {
  adb logcat -d -v threadtime > "$out/emulator-logcat.log" || true
  adb shell dumpsys activity exit-info "$pkg" > "$out/emulator-exit.log" || true
  adb shell run-as "$pkg" cat files/native_startup.txt > "$out/emulator-checkpoint.log" || true
  adb exec-out screencap -p > "$out/emulator-world.png" || true
}
trap capture EXIT
adb install "$apk"
adb shell wm size 1280x720
adb shell wm density 160
adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1
# This package alone has a test feature which selects the real title's
# Adventure / Solo flow. Never exported to the ARM64 phone artifact.
for i in $(seq 1 90); do
  adb logcat -d -v brief > "$out/emulator-progress.log"
  if grep -Fq 'NATIVE BOOT: world alive after reveal (30 seconds)' "$out/emulator-progress.log"; then
    adb shell pidof "$pkg" | grep -E '[0-9]+'
    grep -Fq 'NATIVE BOOT: loading screen painted' "$out/emulator-progress.log"
    grep -Fq 'NATIVE STARTUP: world revealed' "$out/emulator-progress.log"
    echo "ANDROID 11 EXPORTED STARTUP PASS"
    exit 0
  fi
  sleep 3
done
echo "ANDROID 11 EXPORTED STARTUP FAIL"
exit 1
