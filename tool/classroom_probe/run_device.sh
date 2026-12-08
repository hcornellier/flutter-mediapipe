#!/usr/bin/env bash
# TEST BRANCH ONLY (test/classroom-real-models): runs
# gallery/integration_test/classroom_real_model_test.dart once per model on a
# booted device (Android emulator or iOS simulator), keeps each log and its
# CLASSROOM_RESULT line under build/classroom/, and on a failure prints the
# device's memory-killer and crash lines.
#   bash tool/classroom_probe/run_device.sh <device> <models,comma-separated> <android|ios>
set -uo pipefail
device=${1:?device}
models=${2:?models}
platform=${3:?platform}
root=$(cd "$(dirname "$0")/../.." && pwd)
out=$root/build/classroom
mkdir -p "$out"
cd "$root/gallery"
status=0
for model in ${models//,/ }; do
  log=$out/$platform-$model.log
  start=$(date +%s)
  if [ "$platform" = android ]; then
    timeout --kill-after=30 2700 flutter test -d "$device" \
      integration_test/classroom_real_model_test.dart \
      --dart-define=CLASSROOM_MODEL="$model" --reporter expanded > "$log" 2>&1
    rc=$?
  else
    perl -e 'alarm shift; exec @ARGV' 2700 flutter test -d "$device" \
      integration_test/classroom_real_model_test.dart \
      --dart-define=CLASSROOM_MODEL="$model" --reporter expanded > "$log" 2>&1
    rc=$?
  fi
  echo "== $platform $model: exit $rc after $(( $(date +%s) - start )) s (build + install + test)"
  grep -v '^\s*$' "$log" | tail -60
  grep -o 'CLASSROOM_RESULT .*' "$log" | sed 's/^CLASSROOM_RESULT //' > "$out/$platform-$model.json" || true
  if [ "$rc" != 0 ] || ! grep -q 'All tests passed!' "$log"; then
    status=1
    echo "::error::$platform $model failed (exit $rc)"
    if [ "$platform" = android ]; then
      adb -s "$device" logcat -d -t 3000 > "$out/$platform-$model.logcat.txt" 2>&1 || true
      grep -i -E 'lowmemorykiller|lmkd|oom|out of memory|fatal|SIGSEGV|SIGABRT|mediapipe|litert|Killing' \
        "$out/$platform-$model.logcat.txt" | tail -80 || true
      adb -s "$device" shell cat /proc/meminfo | head -5 || true
    else
      xcrun simctl spawn "$device" log show --last 10m --style compact \
        --predicate 'eventMessage CONTAINS[c] "jetsam" OR eventMessage CONTAINS[c] "memory" OR process == "Runner"' \
        > "$out/$platform-$model.simlog.txt" 2>&1 || true
      tail -80 "$out/$platform-$model.simlog.txt" || true
    fi
  fi
  if [ "$platform" = android ]; then
    adb -s "$device" shell cat /proc/meminfo | head -3 || true
  fi
done
exit $status
