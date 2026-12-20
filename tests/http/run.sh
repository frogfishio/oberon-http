#!/bin/sh
set -u
exe=$1 profile=$2 log=$3
"$exe" >"$log" 2>&1
rc=$?
cat "$log"
if [ "$rc" -ne 0 ]; then exit "$rc"; fi
case "$profile" in
  request-debug|request-optimized|responses-debug|responses-optimized|loopback-debug|wrong-debug)
    grep -F 'live_records=0' "$log" >/dev/null || exit 1
    if grep -E 'live_records=[1-9]' "$log" >/dev/null; then exit 1; fi ;;
esac
