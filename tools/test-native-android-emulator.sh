#!/usr/bin/env bash
set -euo pipefail
apk="$1"
out="$2"
pkg=com.fivestarinteractive.outpost.voxel.native06probe
attempt=0
previous_pid=""
capture() {
  adb logcat -d -v threadtime > "$out/emulator-$attempt-logcat.log" || true
  adb shell dumpsys activity exit-info "$pkg" > "$out/emulator-$attempt-exit.log" || true
  adb shell run-as "$pkg" cat files/native_startup.txt > "$out/emulator-$attempt-checkpoint.log" || true
  adb exec-out screencap -p > "$out/emulator-$attempt-world.png" || true
}
current_pid() {
  adb shell pidof "$pkg" 2>/dev/null | tr -d '\r' || true
}
trap capture EXIT
adb install "$apk"
adb shell wm size 1280x720
adb shell wm density 160
# Each launch must prove its own markers; logcat -c did not reliably clear
# previous-process records on Android 11. Never accept a stale PID's success.
for attempt in 1 2 3; do
  adb shell am force-stop "$pkg"
  for i in $(seq 1 30); do
    [[ -z "$(current_pid)" ]] && break
    sleep 1
  done
  test -z "$(current_pid)"
  adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1
  pid=""
  for i in $(seq 1 60); do
    candidate="$(current_pid)"
    if [[ "$candidate" =~ ^[0-9]+$ && "$candidate" != "$previous_pid" ]]; then
      pid="$candidate"
      break
    fi
    sleep 1
  done
  if [[ -z "$pid" ]]; then
    echo "No new Android process for attempt=$attempt" >&2
    exit 1
  fi
  echo "ANDROID 11 STARTUP attempt=$attempt pid=$pid"
  passed=0
  progress="$out/emulator-$attempt-progress.log"
  for i in $(seq 1 120); do
    adb logcat -d --pid="$pid" -v threadtime > "$progress"
    if [[ "$(current_pid)" != "$pid" ]]; then
      echo "Android process disappeared or restarted: attempt=$attempt pid=$pid" >&2
      exit 1
    fi
    if grep -Ei 'Fatal signal|FATAL EXCEPTION|NATIVE STARTUP: ERROR|SCRIPT ERROR' "$progress"; then
      exit 1
    fi
    if grep -Fq 'NATIVE BOOT: world alive after reveal (30 seconds)' "$progress"; then
      grep -Fq 'NATIVE BOOT: loading screen painted' "$progress"
      grep -Fq 'NATIVE CRASH ISOLATION: SQLite stream only; no scripted generator' "$progress"
      grep -Fq 'NATIVE STARTUP: world revealed' "$progress"
      test "$(current_pid)" = "$pid"
      passed=1
      break
    fi
    sleep 3
  done
  capture
  test "$passed" = 1
  echo "ANDROID 11 EXPORTED STARTUP PASS attempt=$attempt pid=$pid"
  # Exercise a real Android activity pause/resume once per installed APK.
  # Do not accept a newly spawned process or a previous process's marker.
  if [[ "$attempt" == 1 ]]; then
    adb shell input keyevent KEYCODE_HOME
    paused=0
    for i in $(seq 1 30); do
      adb logcat -d --pid="$pid" -v threadtime > "$progress"
      test "$(current_pid)" = "$pid"
      if grep -Fq 'NATIVE BOOT: application paused' "$progress"; then
        paused=1
        break
      fi
      sleep 1
    done
    test "$paused" = 1
    adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1
    resumed=0
    for i in $(seq 1 30); do
      adb logcat -d --pid="$pid" -v threadtime > "$progress"
      test "$(current_pid)" = "$pid"
      # Require resume after the last pause, not an initial startup event.
      if awk '/NATIVE BOOT: application paused/{seen=1;resumed=0} /NATIVE BOOT: application resumed/{if(seen)resumed=1} END{exit !resumed}' "$progress"; then
        resumed=1
        break
      fi
      sleep 1
    done
    test "$resumed" = 1
    sleep 10
    test "$(current_pid)" = "$pid"
    adb logcat -d --pid="$pid" -v threadtime > "$progress"
    if grep -Ei 'Fatal signal|FATAL EXCEPTION|NATIVE STARTUP: ERROR|SCRIPT ERROR' "$progress"; then exit 1; fi
    echo "ANDROID 11 BACKGROUND RESUME PASS pid=$pid"
    capture
  fi
  previous_pid="$pid"
done
trap - EXIT
