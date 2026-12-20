#!/bin/sh
# Pins for the published inputs and the one approved network-status remap.
set -eu
cd "$1"
sum=$(find src gritpack.toml -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum)
case "$2" in
  normal) want=f8c62da43d9c09ecf68c722662431b315547a1fb566da431aaa9ed69c8701315 ;;
  remapped) want=165b00985219c71e297fc0dac94636b29ced6ae1eba688f35bf8db6e2ddfb712 ;;
  *) exit 2 ;;
esac
[ "${sum%% *}" = "$want" ] || { echo 'stdlib identity mismatch' >&2; exit 1; }
