#!/usr/bin/env bash
set -euo pipefail
apk="$1"
out="$2"
pkg=com.fivestarinteractive.outpost.voxel.native06probe
attempt=0
capture() {
  adb logcat -d -v threadtime > "$out/emulator-$attempt-logcat.log" || true
  adb shell dumpsys activity exit-info "$pkg" > "$out/emulator-$attempt-exit.log" || true
  adb shell run-as "$pkg" cat files/native_startup.txt > "$out/emulator-$attempt-checkpoint.log" || true
  adb exec-out screencap -p > "$out/emulator-$attempt-world.png" || true
}
trap capture EXIT
adb install "$apk"
adb shell wm size 1280x720
adb shell wm density 160
# Fresh process each time, same save data. Only disposable CI emulator logs
# are cleared; never run this script against a user's physical device.
for attempt in 1 2 3; do
  adb shell am force-stop "$pkg"
  adb logcat -c
  adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1
  passed=0
  for i in $(seq 1 120); do
    adb logcat -d -v brief > "$out/emulator-$attempt-progress.log"
    if grep -Fq 'NATIVE BOOT: world alive after reveal (30 seconds)' "$out/emulator-$attempt-progress.log"; then
      adb shell pidof "$pkg" | grep -E '[0-9]+'
      grep -Fq 'NATIVE BOOT: loading screen painted' "$out/emulator-$attempt-progress.log"
      grep -Fq 'NATIVE CRASH ISOLATION: SQLite stream only; no scripted generator' "$out/emulator-$attempt-progress.log"
      grep -Fq 'NATIVE STARTUP: world revealed' "$out/emulator-$attempt-progress.log"
      if grep -Ei 'Fatal signal|FATAL EXCEPTION|NATIVE STARTUP: ERROR|SCRIPT ERROR' "$out/emulator-$attempt-progress.log"; then exit 1; fi
      passed=1
      break
    fi
    sleep 3
  done
  capture
  test "$passed" = 1
  echo "ANDROID 11 EXPORTED STARTUP PASS attempt=$attempt"
done
