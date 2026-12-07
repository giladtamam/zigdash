#!/bin/sh
# Runs test/run.sh the way the hub would: BusyBox sh and awk, as root,
# with GNU tar and xz (the hub has both). Needs Docker.
#
#   sh test/docker.sh

set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
exec docker run --rm -v "$here":/seed:ro alpine:latest sh -c '
	apk add --quiet --no-progress tar xz binutils >/dev/null &&
	sh /seed/test/run.sh'
