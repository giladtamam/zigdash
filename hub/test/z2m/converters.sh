#!/usr/bin/env bash
# Runs converters.test.ts: every converter in hub/converters/ inside the real
# Zigbee2MQTT, on its own test mocks. See hub/converters/README.md.
#
#   hub/test/z2m/converters.sh            # Zigbee2MQTT 2.13.0 (the hubs) and 2.14.4
#   hub/test/z2m/converters.sh 2.13.0     # one version
#
# Each version is cloned once into ${ZIGDASH_Z2M_CACHE:-~/.cache/zigdash}/z2m-<tag>,
# the same clones run.sh uses (needs git, Node 22 or newer and the network the
# first time). Nothing of Zigbee2MQTT is kept in this repo.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/../../.." && pwd)"
cache="${ZIGDASH_Z2M_CACHE:-$HOME/.cache/zigdash}"
if [ "$#" -gt 0 ]; then tags=("$@"); else tags=(2.13.0 2.14.4); fi
# The commit each tag stood on when it was added here: this runs Zigbee2MQTT's
# code, in CI and in the factory's builder, so a moved tag must not pass.
commit_of() {
  case "$1" in
    2.13.0) echo fcbb7ff44bdc05a16e95d3472a81d110646cc17b ;;
    2.14.4) echo 11eb3b11ecf942e1668ffefa250dc039734e30c6 ;;
    *) echo "converters.sh: Zigbee2MQTT $1 is not listed here" >&2; exit 1 ;;
  esac
}
# pnpm in the version each Zigbee2MQTT asks for, whether or not it is installed.
if command -v pnpm >/dev/null; then pnpm=(pnpm); else pnpm=(corepack pnpm); fi
export COREPACK_ENABLE_DOWNLOAD_PROMPT=0

for tag in "${tags[@]}"; do
  dir="$cache/z2m-$tag"
  if [ ! -d "$dir/.git" ]; then
    mkdir -p "$cache"
    git clone --quiet --depth 1 --branch "$tag" https://github.com/Koenkk/zigbee2mqtt.git "$dir"
  fi
  want="$(commit_of "$tag")"
  have="$(git -C "$dir" rev-parse HEAD)"
  if [ "$have" != "$want" ]; then
    echo "converters.sh: Zigbee2MQTT $tag is at $have, expected $want" >&2
    exit 1
  fi
  (cd "$dir" && env -u NODE_OPTIONS "${pnpm[@]}" install --frozen-lockfile --silent)
  rm -rf "$dir/test/zigdash-converters"
  mkdir -p "$dir/test/zigdash-converters"
  cp "$here/converters.test.ts" "$dir/test/zigdash-converters/converters.test.ts"
  cp -R "$repo/hub/converters" "$dir/test/zigdash-converters/converters"
  echo "== Zigbee2MQTT $tag"
  (cd "$dir" && env -u NODE_OPTIONS -u ZIGBEE2MQTT_DATA "${pnpm[@]}" exec vitest run --config ./test/vitest.config.mts test/zigdash-converters/)
done
