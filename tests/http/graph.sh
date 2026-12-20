#!/bin/sh
set -eu
work=$1 graph=$2
lease="oberon-$(cat /proc/sys/kernel/random/uuid)"
trap 'gritpack sources release --lease "$lease" >&2' EXIT HUP INT TERM
cd "$work"
gritpack sources pack --root Main --lease "$lease" --provided SYSTEM --provided C --provided Host --provided Host.Console --provided Host.Process --provided Host.Children --provided Host.Files --provided Host.Directories --provided Host.Events --provided Host.Net --provided Host.UDP --provided Host.Workers > "$graph"
jq -e '.complete == true and all(.imports[]; .outcome == "bound" or .outcome == "external") and any(.modules[]; .name == "Main") and any(.modules[]; .name == "HTTP")' "$graph" >/dev/null
printf 'Gritpack bound all %s imports\n' "$(jq '.imports | length' "$graph")"
