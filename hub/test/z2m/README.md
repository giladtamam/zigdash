# A virtual gate button in the real Zigbee2MQTT (B1)

`zigdash-button.test.ts` runs the built Engine inside Zigbee2MQTT on Zigbee2MQTT's own test mocks. The radio (zigbee-herdsman) and the broker are fake, and so are the clock (fake timers), `sleep` and the logger. The controller, every extension, the device definitions and converters (zigbee-herdsman-converters), and the Engine, loaded from `external_extensions/` as on a hub, are the real ones.

```bash
hub/test/z2m/run.sh                 # Zigbee2MQTT 2.13.0 (the hubs) and 2.14.4
hub/test/z2m/run.sh 2.13.0          # one version
ZIGDASH_FIXTURES=test/fixtures/z2m hub/test/z2m/run.sh 2.13.0   # also rewrites the app's fixtures
```

`run.sh` builds `hub/zigdash-engine.js`, clones each Zigbee2MQTT tag once into `${ZIGDASH_Z2M_CACHE:-~/.cache/zigdash}/z2m-<tag>`, runs `pnpm install`, copies the test into the clone's `test/zigdash/` and runs it with vitest. The first run needs git, pnpm and the network. Nothing of Zigbee2MQTT is kept in this repo.

## The virtual devices

- **Button:** a paired SONOFF SNZB-01P (model ID `SNZB-01P`, SONOFF, battery, endpoint 1), with genOnOff and genPowerCfg bound to the coordinator only. A gesture is the ZCL command the button sends, mapped by the converter's `ewelinkAction`: Toggle → `single`, On → `double`, Off → `long`. Battery is a genPowerCfg report, `batteryPercentageRemaining` in half percent.
- **Relay:** a SONOFF MINI-ZBD, like the bench relay. It records every genOnOff command and reports its new state 80 ms later; it can also fail every command ("Delivery failed").
- **Sensor:** a SONOFF SNZB-04 (IAS zone status: bit 0 = open).

"Pressed" always means what reached the relay: its genOnOff commands.

## What it shows (20 checks, both versions)

The converters publish exactly `single`, `double` and `long`. The button is added and removed with the app's `/mark`, and the Engine keeps it in its file in Zigbee2MQTT's data folder. Each click presses once, with the hub's OFF 2 s later, whether the gate is open, closed or has no sensor. Double and long presses do nothing. A repeated radio frame moves the gate once. Neither Zigbee2MQTT nor the converter drops a repeat, so the 3 s busy window refuses the second one and leaves a `busy` row ("Not pressed: pressed a moment ago"). On a real hub the radio chip usually drops the repeat first. The 21st click in an hour is refused as `too_many`, with one line in the hub log a minute, not one a click. A relay that never gets the command shows `no_answer` and still gets the safe OFF.

A restart presses nothing, even when `state.json` holds a click. Zigbee2MQTT never saves `action` itself, so the test writes it in to prove the replay guard. A button bound to the relay or to a group (through Zigbee2MQTT's own bind request), or one that Zigbee2MQTT debounces or throttles (its own option or `device_options`), can't be added ("Not saved"). Its clicks never press and get a `blocked` row ("Not pressed"), one per gate a minute. The reason is in the hub log. A low battery is told once a day.

Each guard was broken on purpose once (2026-12-12), and the matching check failed every time: the fresh-report guard, the late-click refusal, the bound check, the hour cap, single only, and the delaying option at add. On 2026-12-13 also the group check and the hour cap's log line.

What a gate that tells says is wrong (`peopleWrong`), by Zigbee2MQTT's own availability: a relay that was dead before the Engine loaded is known from the start and over a restart, until it answers; a sensor on a battery counts as gone between 24 and 26 hours of silence; with availability off, as Zigbee2MQTT comes, a dead relay isn't known.

## The app's fixtures

`test/fixtures/z2m/snzb01p_bridge_device.json` is the button's `bridge/devices` entry. `snzb01p_messages.json` is what Zigbee2MQTT publishes on the button's topic for a click, a double click, a long press, a battery report and a click. `test/features/gates/gate_buttons_screen_test.dart` runs the add flow on them. The entry's cluster lists come from the mock and name only the clusters it knows.

## What only the real button can show

The mock sends one frame per gesture, nothing while the button is held, on release or on rejoin, and no duplicates beyond the one test. Its binds are set by hand to what pairing should leave. The bench test with a real button and the bench relay checks:

- the first pairing (the real bind table);
- a held button;
- double-click timing;
- a real restart;
- range from the car.

# The page and the page door (docs/design/plus-all-z2m.md, stages 0 and 1)

`run.sh` also builds two tests from Zigbee2MQTT's own `test/extensions/frontend.test.ts` setup (that version's mocks of the web socket and the broker; the `frontend` extension, `mqtt.ts` and the event bus are the real ones):

- `zigdash-page.body.ts` (6 cases, no Engine): what the page's socket carries. A frame on `zigdash/in` reaches extensions and is not published; a frame announced on the event bus under `bridge/` reaches the page and never the broker, the log or the replay.
- `zigdash-door.body.ts` (7 cases, the built Engine in `external_extensions/`): hello, its cache and the ack; a removed rule and a retained `recent` from before a restart; an out frame causes no relay upload, no flow input and no second frame; `remote/set` never reaches `mqtt.publish` or a line above debug; a broker row is published once with `skipReceive` off and `skipLog` on, answered on its echo, and a later broker write is still heard; a stopped broker answers `err`; unknown topics and 64 KB. The mock broker is taught to hand back what Zigbee2MQTT is subscribed to, as a broker does.

`door-get.broker.js` (8 cases) is the door's History get against a **real broker**: it starts two Mosquittos on 127.0.0.1 (ports 18931 open, 18932 with a login) in a temp folder and uses the `mqtt` module of the Zigbee2MQTT clone. Real time, about 7 s. It is skipped when `mosquitto` is not installed, and it is not part of CI's `hub/test/*.test.js`. The same door on a fake Zigbee2MQTT, which CI does run: `hub/test/door.test.js`.

# The app against the real page (stages 1 and 2 together)

`zigdash-serve.test.ts` is not run by `run.sh`. It starts the real Zigbee2MQTT with its real `frontend` extension on a 127.0.0.1 port (a real web socket, real timers, real mqtt.js to a real Mosquitto) and the built Engine in `external_extensions/`, and serves until it is told to stop. Only the radio, the data folder and the logger are Zigbee2MQTT's test mocks. The app's own page client talks to it:

```bash
hub/test/z2m/run.sh    # once: the clones and their node_modules
env -u NODE_OPTIONS node hub/build.mjs
env -u NODE_OPTIONS tool/flutter test --no-pub test/mqtt/page_door_real_z2m_test.dart
```

The Dart test starts Mosquitto and Zigbee2MQTT itself (free ports, a temp folder), on 2.13.0 and on 2.14.4, about 8 s each, and stops them. 9 cases a version: connect, hello and snapshot (with a rule a phone on the broker wrote); a first automation saved (a retained row on the broker, `ok` after its live frame); delete; `remote/set` (never on the broker; one the Engine cannot read ends at once); an oversized frame and the Engine's other refusals; two clients at once; someone else's extension saved and removed (the door comes back by itself); the Engine removed and installed again (`noDoor` → rehello → `open`, the rules back); the Engine of ZigDash 3.19.0 (no door: "Update", nothing else breaks, the update opens the door). It is part of the plain `flutter test`, and skips every case where a clone, `node` or `mosquitto` is missing (CI), or with `ZIGDASH_NO_Z2M_E2E=1`. A run that is killed leaves its Mosquitto behind (`pkill -f zigdash-e2e`); its Zigbee2MQTT ends by itself after 4 minutes.

What it found is pinned for CI on the fake page (`test/mqtt/fake_z2m_page.dart`, kept equal to `hub/src/door.js`) in `test/mqtt/page_door_test.dart`, "the two halves agree".
