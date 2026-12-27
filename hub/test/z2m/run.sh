#!/usr/bin/env bash
# Runs zigdash-button.test.ts (a virtual SONOFF SNZB-01P), the page proof and
# the page door inside the real Zigbee2MQTT, on its own test mocks, and the
# door's History get against a real local Mosquitto. See README.md.
#
#   hub/test/z2m/run.sh                 # Zigbee2MQTT 2.13.0 (the hubs) and 2.14.4
#   hub/test/z2m/run.sh 2.13.0          # one version
#   ZIGDASH_FIXTURES=test/fixtures/z2m hub/test/z2m/run.sh 2.13.0   # also rewrites the app's fixtures (first version only)
#
# Each version is cloned once into ${ZIGDASH_Z2M_CACHE:-~/.cache/zigdash}/z2m-<tag>
# (needs git, pnpm and the network the first time). Nothing of Zigbee2MQTT is
# kept in this repo.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/../../.." && pwd)"
cache="${ZIGDASH_Z2M_CACHE:-$HOME/.cache/zigdash}"
fixtures="${ZIGDASH_FIXTURES:-}"
if [ -n "$fixtures" ]; then
  mkdir -p "$fixtures"
  fixtures="$(cd "$fixtures" && pwd)"
fi
if [ "$#" -gt 0 ]; then tags=("$@"); else tags=(2.13.0 2.14.4); fi

(cd "$repo" && env -u NODE_OPTIONS node hub/build.mjs)

for tag in "${tags[@]}"; do
  dir="$cache/z2m-$tag"
  if [ ! -d "$dir/.git" ]; then
    mkdir -p "$cache"
    git clone --quiet --depth 1 --branch "$tag" https://github.com/Koenkk/zigbee2mqtt.git "$dir"
  fi
  (cd "$dir" && env -u NODE_OPTIONS pnpm install --frozen-lockfile --silent)
  mkdir -p "$dir/test/zigdash"
  cp "$here/zigdash-button.test.ts" "$dir/test/zigdash/zigdash-button.test.ts"
  cp "$here/zigdash-names.test.ts" "$dir/test/zigdash/zigdash-names.test.ts"
  # The page proof and the page door (docs/design/plus-all-z2m.md, stages 0 and 1) run on
  # this version's own frontend test setup: its mocks differ between versions.
  n="$(grep -n 'it("Start/stop with defaults"' "$dir/test/extensions/frontend.test.ts" | cut -d: -f1)"
  { head -n "$((n - 1))" "$dir/test/extensions/frontend.test.ts"; cat "$here/zigdash-page.body.ts"; } > "$dir/test/zigdash/zigdash-page.test.ts"
  { echo 'import zdFs from "node:fs";'; head -n "$((n - 1))" "$dir/test/extensions/frontend.test.ts"; cat "$here/zigdash-door.body.ts"; } > "$dir/test/zigdash/zigdash-door.test.ts"
  echo "== Zigbee2MQTT $tag"
  # Without ZIGBEE2MQTT_DATA: the Engine would keep its files there instead of the mocks' folder.
  (cd "$dir" && ZIGDASH_ENGINE="$repo/hub/zigdash-engine.js" ZIGDASH_FIXTURES="$fixtures" \
    env -u NODE_OPTIONS -u ZIGBEE2MQTT_DATA pnpm exec vitest run --config ./test/vitest.config.mts test/zigdash/)
  fixtures="" # the first version's capture is the app's
  # The door's History get against a real broker (two Mosquittos on 127.0.0.1), with the
  # mqtt.js this Zigbee2MQTT ships. Skipped where Mosquitto is not installed.
  if command -v mosquitto >/dev/null && command -v mosquitto_passwd >/dev/null; then
    (cd "$repo" && ZIGDASH_ENGINE="$repo/hub/zigdash-engine.js" ZIGDASH_MQTT="$dir/node_modules/mqtt" \
      env -u NODE_OPTIONS -u ZIGBEE2MQTT_DATA node --test --test-timeout=30000 hub/test/z2m/door-get.broker.js)
  else
    echo "-- no mosquitto on the PATH: door-get.broker.js skipped"
  fi
done
