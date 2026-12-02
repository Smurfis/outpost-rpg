#!/usr/bin/env bash
set -euo pipefail
apk="$1"
out="$2"
pkg=com.fivestarinteractive.outpost.voxel.native06classicprobe
capture() {
  adb logcat -d -v threadtime > "$out/classic-android-logcat.log" || true
  adb exec-out screencap -p > "$out/emulator-classic-world.png" || true
}
trap capture EXIT
adb install "$apk"
adb shell am force-stop "$pkg"
adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1
pid=""
for i in $(seq 1 60); do
  pid="$(adb shell pidof "$pkg" | tr -d '\r' || true)"
  [[ "$pid" =~ ^[0-9]+$ ]] && break
  sleep 1
done
[[ "$pid" =~ ^[0-9]+$ ]]
progress="$out/classic-android-progress.log"
for i in $(seq 1 150); do
  adb logcat -d --pid="$pid" -v threadtime > "$progress"
  test "$(adb shell pidof "$pkg" | tr -d '\r')" = "$pid"
  if grep -Ei 'Fatal signal|FATAL EXCEPTION|SCRIPT ERROR' "$progress"; then exit 1; fi
  if grep -Fq 'CLASSIC WORLD AND HUD ALIVE 30 SECONDS' "$progress"; then
    grep -Fq 'NATIVE BOOT: classic loading painted' "$progress"
    grep -Fq 'NATIVE BOOT: classic world revealed' "$progress"
    echo "CLASSIC ANDROID STARTUP PASS pid=$pid"
    exit 0
  fi
  sleep 3
done
exit 1
