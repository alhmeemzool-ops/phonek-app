#!/usr/bin/env bash
set -euo pipefail

API_LEVEL="${1:?Android API level is required}"
PACKAGE="com.phonek.phonek_app"
APK="build/app/outputs/flutter-apk/app-debug.apk"

test -s "$APK"
adb wait-for-device
adb shell getprop ro.build.version.release
adb shell getprop ro.build.version.sdk
adb install -r "$APK"
# Ignore emulator boot and previous-process errors; inspect only this launch.
adb logcat -c
adb shell am force-stop "$PACKAGE"
adb shell monkey -p "$PACKAGE" 1
sleep 35

if adb shell pidof "$PACKAGE" >/dev/null 2>&1; then
  echo "PASS: PhoneK process stayed alive after launch on API $API_LEVEL"
else
  echo "FAIL: PhoneK process was not running after launch on API $API_LEVEL"
  adb logcat -d -s AndroidRuntime:E Flutter:E flutter:V
  exit 1
fi

adb shell screencap -p /sdcard/phonek-smoke.png
adb pull /sdcard/phonek-smoke.png "phonek-smoke-$API_LEVEL.png"
adb logcat -d -s AndroidRuntime:E Flutter:E flutter:V > "phonek-logcat-$API_LEVEL.txt"

if grep -E 'FATAL EXCEPTION|Unhandled Exception|E/flutter' "phonek-logcat-$API_LEVEL.txt"; then
  echo "Review runtime error log for API $API_LEVEL"
  exit 1
fi
