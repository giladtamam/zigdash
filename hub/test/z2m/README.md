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

## What it shows (17 checks, both versions)

The converters publish exactly `single`, `double` and `long`. The button is added and removed with the app's `/mark`, and the Engine keeps it in its file in Zigbee2MQTT's data folder. Each click presses once, with the hub's OFF 2 s later, whether the gate is open, closed or has no sensor. Double and long presses do nothing. A repeated radio frame moves the gate once. Neither Zigbee2MQTT nor the converter drops a repeat, so the 3 s busy window refuses the second one and leaves a `busy` row ("Not pressed: pressed a moment ago"). On a real hub the radio chip usually drops the repeat first. The 21st click in an hour is refused as `too_many`, with one line in the hub log a minute, not one a click. A relay that never gets the command shows `no_answer` and still gets the safe OFF.

A restart presses nothing, even when `state.json` holds a click. Zigbee2MQTT never saves `action` itself, so the test writes it in to prove the replay guard. A button bound to the relay or to a group (through Zigbee2MQTT's own bind request), or one that Zigbee2MQTT debounces or throttles (its own option or `device_options`), can't be added ("Not saved"). Its clicks never press and get a `blocked` row ("Not pressed"), one per gate a minute. The reason is in the hub log. A low battery is told once a day.

Each guard was broken on purpose once (2026-12-12), and the matching check failed every time: the fresh-report guard, the late-click refusal, the bound check, the hour cap, single only, and the delaying option at add. On 2026-12-13 also the group check and the hour cap's log line.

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
