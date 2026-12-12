# Gate press: open a gate from ZigDash, at home, from away and from the car

Name (owner, 2026-11-29): **ZigGate**, the gate feature inside ZigDash and
the install service's name. Not a separate store app (see §8).

Status: plan v2.11 (9/10), 2026-11-29 (v1 7, v2 8, v2.1 9, v2.2 9, v2.3 6, v2.4 8,
v2.5 8, v2.6 8, v2.7 8, v2.8 8, v2.9 8, v2.10 8). v2.7 simplified (v2.8–v2.11 close its gaps): gates are owned by the Engine, gate mode
needs the Engine, no automatic retry.
Since v2.4 the app is built first (owner's call) and ships together with
the hub part; see §4. **Built 2026-12 on feat/gate-press-app** (C1–C8, gate
history H1–H2): §3.4 describes the UI as built, in its simplified words;
where other sections quote older words, §3.4 wins.
Why now: it is the hard prerequisite of the gate-opener install business
(docs/growth/gate-opener-business.md, waiting list live since 2026-11-27; first installs after the release and G0) and of
the later building plan (docs/growth/gate-buildings-plan.md, gate B0).
Market order: private houses first (owner's decision, 2026-11-29).

## 1. The problem in one paragraph

A gate opener is a dry contact on the gate controller's input. The controller
wants a short press (about 1 s), not "on". ZigDash today only has a switch:
a tap toggles the relay, scenes only switch ON, shortcuts, NFC tags and
Device Controls toggle. If the relay stays closed, many controllers ignore
the next press or hold the gate open; on a one-input "step-by-step" gate
(the owner's gate, and most cheap Israeli house gates) every press means the
next step in open → stop → close → stop, so a double tap, a late remote
command or two family members pressing together can stop or close the gate
on a car. A gate also needs to work from a car, fast, with the app closed.

## 2. What exists (origin/main a22a9dac)

- Device tiles send `{state: ON|OFF|TOGGLE}` to `<base>/<device>/set`
  (`DeviceCommand.toggle`, lib/features/devices/device_state.dart:114).
- Quick Settings tiles (4 slots), home widgets, Device Controls and NFC tags
  run commands through one headless FlutterEngine
  (android/.../ShortcutEngine.kt → lib/shortcuts/shortcut_engine.dart). All
  of them toggle; none can press.
- Remote: away phones seal `{topic, payload, at}` with the one Home key and
  send it through the relay; ZigDash Engine on the hub unseals, accepts it if
  `|now − at| ≤ 5 min` and the topic is a device `/set|/get` or a rule
  (hub/src/engine.js:245, 824). There is no replay check: the same sealed
  bytes can be sent again for up to 10 minutes (±5). There is no answer back
  to the phone other than the device's new state.
- Connecting: with a relay login and no remote address, the app tries the
  LAN address for 5 s, then the relay with 10 s; with a remote address, LAN
  3 s, then the remote address, then the relay (lib/mqtt/endpoint.dart:39–84).
  In a car on mobile data the LAN attempt usually hangs to its timeout, so
  the first press waits ≥ 5 s plus the relay connect, and a shortcut gives up
  after 8 s (lib/shortcuts/shortcut_commander.dart:95).
- The Engine's relay session is `clean: true` (engine.js:710), so the relay
  does not queue commands for an offline hub; a press can still arrive late
  when a phone's mobile link stalls and TCP delivers it tens of seconds later.
- Engine rules and app scenes can switch any device on (engine.js:848–870,
  scene capture), so today a rule or a "Leaving" scene could include a gate
  relay.
- Lead relay for installs: SONOFF MINI-ZBD (12–48 V DC). Zigbee2MQTT exposes
  `inching_control_set {inching_control, inching_time 0.5–3599.5 s,
  inching_mode}`, `power_on_behavior` and On-with-timed-off (`on_time`,
  firmware-dependent). Fallback relay Shelly 1 Gen4 (check what it exposes
  on the bench).
- iOS: ZigDash is live on the App Store (3.8.x); no widgets, shortcuts or
  intents on iOS yet (iOS work lives on the local ios/prep branch).

## 2b. Existing Zigbee gate solutions (checked 2026-11-29)

- **Tuya-made garage/gate controllers** (one box: a pulse relay plus a wired
  reed sensor): TS0601 garage door opener, Moes ZM-102-M and PJ-ZGD01 expose
  `trigger` (the device makes the pulse itself) and `garage_door_contact`,
  some also `countdown`, `run_time`, `open_alarm_time`; TS0603 exposes a
  settable `state` as the trigger plus `garage_door_contact`; LoraTap
  GDC311ZBQ1 has the contact inverted. Forum reports: the bundled contact is
  sometimes unreliable (users add a separate contact sensor) and some
  fingerprints need quirks. Supply voltage differs by model; check it
  before an install, since installs are low-voltage only.
- **ZigDash today can't drive them well**: `trigger` and
  `garage_door_contact` are not recognised (lib/features/devices/
  device_profile.dart:300 classes `trigger` devices as generic, with no
  control, and only `contact` as a contact), and TS0603 shows as a switch
  whose tap toggles.
- **Home Assistant users** build the same thing by hand: a dry-contact relay
  (often SONOFF MINI-ZBD, which SONOFF documents for garage doors) with an
  on/off script or inching, plus a contact sensor, wrapped in a template
  cover. It works, but it is YAML for each home; nothing packages it for a
  non-technical owner, and nothing comes with an installer. That is the gap
  the business sells into. PalGate and similar products use a SIM in the
  gate box, not Zigbee.

- **Gate-motor makers' own modules** are Wi-Fi or Z-Wave, not Zigbee:
  Nice's Wi-Fi control units and BiDi-WiFi / BiDi-ZWave modules (MyNice,
  Yubii apps), BFT through Somfy TaHoma with an EasyAXS module. They work
  only on that brand's boards and use the maker's cloud.
- **Zigbee gate modules from other makers**: BTicino/Legrand BT-3586C
  (Living Now, Zigbee, 100–240 V AC, so outside the low-voltage rule);
  MakeDIY MD-GATE-ZB1 in Zigbee2MQTT (ESP32-H2, relay outputs plus
  open/closed limit inputs, but made for Sommer and Proteco operators and
  powered by a separate 5 V supply). Neither is a general answer for mixed
  Israeli boards; both confirm the shape: a pulse output plus a position
  input.
- **Shelly** documents the same gate setup on Wi-Fi (relay plus reed
  switch), which is the business plan's fallback kit.

What this plan takes from them: (1) support these controllers as gates: the
press is their own `trigger` (or TS0603's `state: ON`), layer 1 of §3.2 is
the device itself, and their `garage_door_contact` is the gate's sensor
(with an "inverted" switch for LoraTap); (2) allow a separate contact sensor
instead of the bundled one; (3) keep the SONOFF MINI-ZBD as the lead
install relay because it runs on the gate's 12–48 V and does inching, and
bench one Tuya controller in H0 as the all-in-one option.

## 3. Design

### 3.1 A gate is a setting of a relay, kept on the hub

"This relay opens a gate" is set once per device (by the installer, or a DIY
user from the tile's settings). **The Engine owns the gates; gate mode needs
the Engine** (a hub with external JS off gets no gate mode, only today's
switch). A phone changes a gate only by asking the Engine, at home:
`zigdash/gate/<ieee>/mark {id, gate | removed: true, pin?}` (`pin` only
when the Home has one; v1 sets none, §3.4c). The app offers
marking only while its active endpoint is the local one, and the Engine
refuses a `/mark` that arrives sealed through the relay (it can't tell a
LAN client from one on the remote address, so that is the app's rule). The Engine checks it (the PIN when one is set, §3.4c; a new gate is always stored as
`input: "step"`, and `pressSeconds` is clamped to 0.5–3 s; a change from step-by-step to OPEN input
only if it handled the §3.2 guided-check press pair, two presses tagged
`check: true`, on that gate in the
last 10 min), writes its file `zigdash-gates.json` in its data folder (next
to `zigdash-remote.json`; written only on a mark, so rare, as a temp file,
fsynced, then renamed, so a power cut mid-write leaves the old file; an unreadable
file is treated as no file, with a log line) and then
publishes the retained read-only copy `zigdash/gates/<ieee>` = `{v: 1, rev,
ieee, endpoint, name, input: "open" | "step", kind: "relay" | "trigger",
sensor: {ieee, property, closedValue} | null, pressSeconds: 1, by, at}`, or
(`endpoint` is the expose suffix of the gate's switch, as in `state_l2`,
never a numeric id or `default`; absent when the gate is the whole device;
**one gate per device**: a device with a gate is a gate on every gang, its
other gangs lose shortcuts and scenes, and the Engine refuses a `/mark` for
a second endpoint of the same device),
or `{v: 1, rev, removed: true}` for an unmarked gate (a tombstone, so a phone
that was away during the unmark learns it). The file is the truth: the
Engine never takes a gate from a retained message written by anyone else,
and when a retained copy differs from the file in any field but `rev`
(stale, or written by another LAN client) it republishes its own with
`rev = max(seen) + 1`, kept in memory and in the file, so its own echo
matches and nothing loops. It also republishes every gate, every tombstone
(kept in the file) and the `pinhash` on its 30 s state timer
(STATE_EVERY_MS), always before the state message itself (so a phone that
hears a live state knows the gates have just been sent; a phone with an
unreadable cache treats every relay as a gate until then), because a broker that restarts and loses its retained
messages sends the Engine nothing; on that pass it refreshes each gate's
`name` from `resolveEntity` (a Zigbee2MQTT rename), and forwards to the
relay only what changed. Phones always take the latest retained copy and use
`rev` only to spot a change, never to keep an older or higher one. One topic
per gate, so a phone with a stale cache can't affect another gate; an
unknown `v` is read as "a gate, presses off, update ZigDash". A phone whose
cache has a gate the broker no longer shows says "Gate settings missing on
the hub" and never falls back to a plain toggle; behind the cached gate
PIN it offers "Forget on this phone".
**No file at start** (the first gate-capable Engine, or a reinstall that
wiped the data folder): the Engine waits a 5 s settle, dropping **every**
sealed `/set`, every rule command and every Chat write meanwhile (dropped,
not held: a late delivery is worse than a lost one), then adopts the retained
gates it saw, but distrusts them (any broker client can write a `rev`):
each adopted gate is forced to `input: "step"` (OPEN needs the guided
check again), keeps its sensor, and the PIN hash is never adopted (so
deleting the file is also the PIN reset, §3.4c); it also publishes
`zigdash/gate/pinhash` = `{v: 1, none: true}` (not an empty message, which
would just delete it), so phones drop the old PIN; with no PIN set,
marking needs none.
`kind: trigger` is a garage/gate controller (§2b) that makes its own pulse.
Every phone of the home, the Engine, shortcuts, NFC and the car read the
gates; the app caches them per Home, so a gate tile never draws as a plain
switch while the broker reconnects. The Engine adds `zigdash/gates/#` and
`zigdash/gate/#` to its subscriptions (engine.js:418) and mirrors
the gates to away phones with the same `onMqtt` handling rules have
(engine.js:458–482), not only by adding it to `remoteMirrored`.

**Answers to `/mark` and `/pin`** (fixed in C5e, the app's setup port;
the Engine implements them in C6): the Engine answers a `/mark` on the
gate's `zigdash/gate/<ieee>/result` and a `/pin` on
`zigdash/gate/pin/result`, `{id, ok: true}` or `{id, why}`, on the same
non-retained up path as press results. `why` is one of `wrong_pin`,
`not_home` (arrived sealed), `stopped` (self-stopped), `check_expired`
(OPEN without the guided pair in the last 10 min), `pin_exists` (a
`/mark` without a pin, or a `/pin` without `old`, while the Home has a
PIN; never a strike toward the lockout), `not_ready` (the no-file settle; the app asks again),
`blocked` (a rule, auto-close, schedule or group uses the relay, or a
second gang of a gate's device); the app reads any other `why` as
`blocked` and stops setup, never as no answer. The retained copies are the
durable answer: a `/mark` counts as stored once `zigdash/gates/<ieee>`
shows the asked input and sensor, a `/pin` once `pinhash` verifies the new
PIN, so a lost answer is not sent again (only a copy that changed after
the request, or one already showing it when no answer comes in 5 s). The
app knows the Engine handles gates from `gates: 1` in its retained state
(§4); without it setup stops at "Update the ZigDash Engine". Before its
direct relay commands (the settings and the layer-1 test press) the app
waits for this connection's copy of the relay (SUBACK and the quiet time)
and for an Engine state on this connection, so the Engine must publish its
gates before its state also right after every broker (re)connect, not only
on the 30 s pass. A `/mark` back to `input: "step"` never needs the guided
check (it only takes one-tap away), so a setup left with OPEN unconfirmed
can be fixed from any phone. Every stored `/mark` publishes its copy with
a new `rev` (the app confirms a mark, and ends a phone's unconfirmed-OPEN
hold, by a changed `rev`).

### 3.2 Three layers, so a press can never stick

0. **The input type is confirmed, not guessed.** Marking starts as
   step-by-step (also for `kind: trigger`, garage controllers). "OPEN input"
   is offered only after a guided check with the gate closed and clear:
   press, and while it moves press again; if it stops or reverses, it is
   step-by-step and stays so. If it kept opening, one more press once it is
   fully open: if it stays open, the input is OPEN; if it closes, it is
   step-by-step (some boards ignore presses while opening, condominium
   logic). Only that sequence marks an input OPEN. The door sensor's closed value is learnt,
   not assumed: after the check the installer closes the gate fully and taps
   "It's fully closed", then "Now open it and close it again with its own
   remote" and "It's closed again" (`GateSensorLearner`; a reading that
   doesn't match says "The sensor didn't match. Close the gate fully and
   start again."); the value read with the gate fully closed, before and
   after that cycle, is the closed value, and setup finishes only once it has
   seen the change and the return
   (`GateSensor.closedValue` is the value it reports then; some reeds are
   inverted). It runs **after** the layer-1 test press
   (which comes first, with the input wire off), through the normal press
   path (the hub press with `expect: "any"`); the second press waits 4 s, so the 3 s gap doesn't drop it. Installs also note the board's terminal name
   (from the photo) in the lead log, and wire to a free OPEN input first,
   else the previous opener's terminals, else step-by-step (business plan
   §3 item 1, v3.5); the label guides, this check decides.
   **Bench, then resume (installs, business plan v3.5 §3 item 6 step 0):**
   once the test press works, Next marks the relay a step-by-step gate
   (`_markStep`), so the setup can stop there: Back on "Press twice" leaves
   it a gate with no sensor (`GateSetupResult.leftAsGate`; every press is a
   1 s hold). On site, the gate tile's header › the gate's page › the gear
   ("Gate setup") starts at "Press twice" (`GateSetupStart.input`) and never
   repeats the direct test press.
1. **The relay times itself (required for `kind: relay`).** On "This relay
   opens a gate" the app sets `inching_control_set {inching_control:
   ENABLE, inching_time: pressSeconds, inching_mode: OFF}` (`inching_mode`
   is the state the relay **returns to** when the time is up: H0 bench,
   2026-11-29, MINI-ZBD firmware 1.0.0 on Zigbee2MQTT 2.13.0: mode OFF gave
   20/20 presses ending by themselves after 0.98–1.08 s; mode ON made the
   relay switch itself back ON after an OFF), `power_on_behavior: off` and
   `delayed_power_on_state: false`, and
   reads back the two that can be read (inching is set-only in Zigbee2MQTT).
   One button on the test step ("Disconnect the relay's wire from the gate
   board first." / "Wire is off: Test") writes the settings, reads them back
   ("The relay didn't keep its power settings" when they don't match) and
   then makes the test press. Inching is **verified by that test press**, made **before** the relay is
   marked, as a direct LAN `/set {state: ON}` with no `on_time` and no hub
   OFF (the relay is not a gate yet; if it doesn't end the press itself the
   app switches it off, which is safe only because of the wiring rule here) (on a step-by-step gate: with the board's input wire disconnected,
   or after the installer confirms the gate is closed and nobody is in its
   way; the app asks): the relay must report OFF within `pressSeconds + 1 s`. The installer
   sees "Works: off by itself after {seconds} s" or "The relay didn't end the press by itself".
   A relay that fails **can't be marked as a gate** (setup stops there, with
   "Test again"): no gate without a working pulse, even though layer 3 would
   end its presses. The power settings matter as
   much as inching: after a power cut the relay must not come back closed.
2. **The press asks for a timed on**: `{state: "ON", on_time: pressSeconds}`;
   firmware that ignores `on_time` still gets a plain ON that layer 1 or 3
   ends. `kind: trigger` devices get their own trigger instead.
3. **The hub ends it, by time and by state (`kind: relay` only;** a
   `trigger` controller makes and ends its own pulse, and its `state` may not
   mean "contact closed", so H0 checks each approved trigger model instead).
   After every press it makes, the
   Engine sends OFF at `pressSeconds + 1 s` (harmless when the relay already
   ended it, and it doesn't depend on a state report arriving). It also
   watches each gate relay's state, so an ON that came from elsewhere (a LAN
   toggle from an old app, Home Assistant) lasting over `pressSeconds + 2 s`
   gets an OFF and the log line "press stuck, ended by the hub".

No layer is ever the phone sending OFF later.

### 3.3 The hub decides, and refuses the dangerous presses

The app never sends the gate's `/set` itself (and when the capability
check, §4, fails, gate presses are off). It sends
`zigdash/gate/<ieee>/press {id, at, expect, dir: "c"}`, locally or sealed
through the relay (topic added to `remoteCommandAllowed`). The Engine:

- **checks what the gate is doing, itself.** `expect: "closed"` (every
  one-tap surface, §3.5) is pressed only if the sensor reads closed **and**
  the sensor is fresh: the hub's own last-seen time for it
  (`resolveEntity(ieee).zh.lastSeen` in the extension, which counts every
  message the hub receives from it, including ones Zigbee2MQTT doesn't
  publish, but not a sleeping sensor's radio-level polls to its parent; a
  model whose only keep-alive is that poll gets no window and is not
  approved) is within the sensor's window.
  After an Engine restart the sensor's last value is seeded from
  Zigbee2MQTT's state cache, as `seedLastValues` (engine.js:510) does for
  rules, so one-tap presses work at once if the sensor's last-seen is fresh.
  The window is 2× the check-in interval measured in H0 for each approved
  sensor model (install kits use approved models only); DIY sensors get 3 h.
  The approved-model table lives in the Engine code (shipped with it), keyed
  by Zigbee2MQTT model id.
  Otherwise the answer is "gate may be open" and nothing happens. On a
  step-by-step gate without a sensor, `expect: "closed"` is always refused.
  Only the in-app hold (§3.4), the car's confirm screen (§3.7, §3.8) and
  the §3.2 guided check (tagged `check: true`) may send `expect: "any"`. A
  press that arrives during the no-file 5 s settle is refused ("Not ready,
  press again"). On an OPEN-input gate a press can only open (or
  reopen a closing gate), so `expect` is not checked there.
- **drops late presses.** On connect, the phone sends
  `zigdash/gate/ping {id}` and the Engine answers at once with its clock
  on `zigdash/gate/pong {id, hub}` (which it ignores itself)
  (the ping is exempt from `remoteDown`'s outer 5-minute age check,
  engine.js:824, because it changes nothing; at most one answer per second per phone `from` and 10 per second in all),
  non-retained (a new non-retained up path; the relay mirror today publishes
  retained, engine.js:817). The phone keeps `offset = hub − midpoint` (error
  ≤ half the round trip) and from then on seals the outer `at` of **every**
  remote command in hub time once an answer has come (until then, and with
  an Engine that doesn't answer pings, other commands keep the phone's
  clock and never wait) (today `RelayMqttClient.publishMessage` stamps
  the phone's clock, relay_mqtt_client.dart:136), so a phone whose clock is
  10 min wrong still gets past the outer check and into the press checks. The press's own `at`
  (inside the payload, on the LAN and through the relay) is always in hub
  time, so the phone pings on the LAN too; the Engine refuses a press whose
  payload `at` is more than 10 s old in its clock. If no answer has come
  yet, a gate press (only a gate press) waits for it, up to 2 s, on both
  paths (it was sent first on the same connection). With no answer in
  2 s the press is not sent ("Not responding"); it never falls back to the
  phone's clock. A payload `at` more than 2 s in the future is refused too.
  Every result carries the hub's clock; on `late` the phone shows "Too
  late, press again" and re-pings in the background (a hub without a clock
  chip can jump when NTP sets it after boot), so the next tap is on time.
  The phone also re-pings when the app comes back to the foreground and
  when its offset is more than 10 min old (keeping the old one meanwhile);
  a ping with no pong in 1.5 s counts as lost and is sent again (3 at
  most, then no offset), never two within 1.1 s (the Engine answers one a
  second per `from`); every new connection starts over. The offset is kept
  on a monotonic stopwatch; when it and the phone's clock part by over 1 s
  since the pong (Android's stopwatch stands still while the phone sleeps,
  or the clock was set) the offset is dropped and asked again, so a press
  right after the screen comes on waits for the new pong. A round with no
  pong waits 10 min before the next (a press with no offset still asks
  at once).
  There is no automatic retry. The retained state's `at` (engine.js:386) is not used: it can
  be 30 s old. The phone also never sends a press more than 3 s after the
  press starts, and from a widget, tile, NFC tag or shortcut never more
  than 8 s after the tap (a cold start fits the ≤ 6 s bar in §6; no queue;
  `autoReconnect` is already off, mqtt_manager.dart:732).
- **drops replays.** A sealed press is decided inside `remoteDown` and never
  republished to the local broker (today `remoteDown` republishes non-device
  topics with `publishFull`), so the IV and `dir` checks run on the one
  copy that is pressed. Accepted sealed commands' IVs are kept in memory for
  10 min, at most 5,000 (oldest out first; all remote commands, not only
  gates), and a repeated IV is ignored. Phones drop a hub seal that carries
  `dir: "c"`.
  After a restart, a gate press with `at` before the Engine's start time is
  refused, which closes the restart window without writing to the hub's
  flash. Phones' seals gain `dir: "c"` and the hub's `dir: "s"`. A sealed gate
  press without `dir: "c"` is refused (LAN presses aren't sealed; for them,
  and for all presses, accepted press `id`s are kept 60 s and a repeated
  `id` is ignored, which absorbs a QoS 1 redelivery); a press with no
  `expect` counts as `expect: "closed"`; for other commands a seal with `dir: "s"` is
  refused (closing today's hole where a hub-sealed rule copy can be fed back
  in), and one with no `dir` is still accepted until versions before the gate
  release are under 2% of app_started in analytics, then refused by the next
  Engine release (old phones get "Update ZigDash to control from away").
- **drops a second press within 3 s** for the same gate, from any phone:
  two people tapping together on a step-by-step gate would open, then stop.
- **answers** `zigdash/gate/<ieee>/result {id, ok | why}` on the same
  non-retained up path as the ping answer: never retained, never put in
  the relay mirror's `mirrored` or `pending` (engine.js:741–745, 803–818),
  so nothing is replayed on reconnect; the phone drops a result whose `id`
  it didn't send. Answers: "Pressed", "Gate may be open, hold to press
  anyway", "Too late, press again", "Pressed a moment ago by another phone".

**Closing the side doors:**

- **Engine start.** The gates come from the Engine's own file first (§3.1),
  before `remoteDown` or any rule runs, so nothing reaches a gate before
  the Engine knows it is one (no file: the §3.1 settle, which drops them).

- **Engine self-stop.** When the crash limit trips (CRASH_LIMIT,
  engine.js:62), rules stop but `remoteDown` runs on; the gate guards stay
  on too: the layer-3 watchdog (placed before the `stoppedSelf` return in
  `onDevice`, engine.js:533) and the `/set` refusal keep running, presses
  are refused, and the state says `gates_stopped: true`, so phones say
  "Can't reach the gate" on the tile, and "Hub is off" with Turn on on the
  gate page (§3.4).
- **Engine off or removed** (external JS turned off later): the retained
  gates stay, presses are off and the tile says "Can't reach the gate"
  ("Hub needs setting up" on the gate page, not "Hub needs an update"). Behind the gate PIN (checked against the retained
  `pinhash`) the app offers "Forget gate settings", which publishes tombstones
  (`{v: 1, removed: true}`) over the retained gate copies and `{none: true}`
  over `pinhash` at home, so every phone's cache learns it; the relay is
  then a plain switch again. Turning the Engine on again brings the gates
  back from its file.
- `remoteDown` refuses a sealed `/set` to any device in the Engine's gate set, so
  an away phone (including an old app version) can reach a gate only through
  the press checks.
- **Existing rules.** When a relay is marked, the app reads the retained
  `zigdash/automations/rules/*`, the Node-RED auto-close configs
  (`zigdash/automation/autoclose/+/config`) and schedule configs
  (`zigdash/automation/schedule/+/config`), and lists any rule whose target
  passes the gate matcher, or that targets it by ieee
  or by `<base>/<name>/set`; marking waits until they are removed (the app
  offers to remove them). The rule picker hides gates.
- `validateRule` (today a shape check, engine.js:167–176) refuses rules whose
  commands target a gate, and the Engine's `send()` drops rule commands to a
  gate as a second guard; both resolve the target by `ieee` **and** by
  `topic` (friendly-name `/set`), since `send()` accepts both
  (engine.js:390–397), including the endpoint form
  `<base>/<device>/<endpoint>/set` (through Zigbee2MQTT's entity and
  endpoint resolver); a Zigbee group that contains a gate is refused, in
  rules and in sealed `/set`. One test for each form.
  Zigbee2MQTT 2.x's raw `bridge/request/action` (a ZCL command by ieee,
  e.g. `genOnOff` `on`) is refused the same way when it names a gate, in
  sealed commands and rules; the app's matcher refuses every
  `<base>/bridge/*` topic (any case, anywhere in the topic: 2.x requests
  such as `extension/save` run code on the hub, and 1.x's legacy
  `bridge/bind`, `bridge/group/<g>/add` and `bridge/config/rename` re-route
  a gate) whenever the Home has gates. The Engine's guards cover the same
  topics for sealed commands and rules.
- Scenes live in each phone's own database, so cleaning them when a device is
  marked would fix one phone only. Instead gates are **skipped when a scene
  runs**: the in-app scene runner and `ShortcutEngine.scene` (widgets, NFC)
  drop any device in the gates, on every phone with the new version. A
  scene action is only `{setTopic, payload}` (scene.dart), so both runners
  match by topic: a gate's current `name` (refreshed by the Engine), its
  endpoint form, and any group in the retained `bridge/groups` that
  contains a gate. `ShortcutEngine.scene` first subscribes to
  `zigdash/gates/#` and waits for the §3.3 burst (300 ms quiet, at most
  3 s) before it publishes anything, so a widget on a phone whose cache is
  stale still skips a gate marked elsewhere. Marking also lists the groups
  that contain the relay, as it lists rules, and waits until it is taken
  out of them. The pickers also hide gates. Old versions on other phones are the
  "What stays open" case below. Home Assistant automations
  are outside ZigDash: the install checklist says to keep gates out of them.
- **Shared phones.** "Share this home" goes through the home broker (on the
  LAN or the remote address, never the relay; share_home_screen.dart), so a
  new phone reads the retained `zigdash/gates/#` before its first press.
  Nothing about gates goes in the `zigdash/share/<code>` payload (the
  ZigGate view flag `zg` is dropped with the view, §3.4b; an old invite
  carrying it still joins, the flag ignored).
  On every Home (with or without the Engine), a relay tap from a phone
  that has just connected waits until the retained `zigdash/gates/#` burst
  has arrived (300 ms with no new message after the subscribe, at most 3 s);
  after that a device is a gate only if it is listed, and every other relay
  toggles as today. A warm app is already subscribed and doesn't wait.
- What stays open: a phone **on the home network** with an old ZigDash or
  any MQTT tool can still publish the relay's `/set` with the broker login.
  Layers 1 and 3 still end it within 1–3 s, but the step-by-step check does
  not apply. Installs put the current ZigDash on every phone at handover.
- A lost phone: remove it on the Phones screen (its relay login ends) and, if
  it ever joined the home Wi-Fi, change the broker password and share the
  home again. Every press's `from` is the phone's word, so the log is a
  record of presses, not proof of who.

The Engine handles only `zigdash/gate/ping`, `zigdash/gate/pin` and each gate's `/press` and `/mark` under `zigdash/gate/#`
and ignores its own `/result` messages. Group membership is checked when a
rule runs (in `send()`), not only when it is saved, since a gate can be
added to a group later.

### 3.4 What the gate shows (as built)

A gate is a dashboard device (added with the ⊕ menu's Add device, Gate
chip). Its **tile** has a one-word chip, one action and at most one line:

- **Chip**: the sensor's word, Closed / Open / Opening / No sensor /
  Unknown (sensor silent or no reading yet); after a press Pressed, Not
  pressed (nothing went out: may be open, too late, pressed on another
  phone just now) or Not responding (the ON went out, the relay never
  confirmed); else Checking… (waiting for the Engine's first word after
  connecting), **Can't reach the gate** (the hub, its Engine or the
  connection keeps it from pressing; one word for all of them), At home
  only (out of reach and this phone has no way in from away), Update
  ZigDash (a gate copy this app can't read).
- **Action**: **Open gate** (one tap: OPEN input, or step-by-step with a
  fresh closed sensor, sent as `expect: closed` so the hub checks again);
  **Hold to press** (1 s) everywhere else, with the one line "May stop or
  close the gate" (sent as `expect: any`); Pressing… while the answer is on
  its way; Pressed for the 3 s gap; Try again after a press that didn't
  arrive, on a gate where one tap is safe.

A tap on the tile's header opens the **gate page** (the family's page):
- the same chip and action, and under them, when the gate can't be
  reached for a reason someone can fix, the **cause**: Hub is off, Hub
  needs an update, Hub needs setting up, or Gate settings missing on the
  hub (a lost connection or a silent Engine has none: the chip says it
  all); else, while the sensor is silent, "Last seen 3 h ago" (the last
  live report this app heard in this session);
- **Gate alerts**: a switch for this phone (Android; hidden on iPhone),
  or "Set up alerts" (opens Alerts) when this phone has no Alerts on the
  Home; changed at home only (ziggate-history.md §2.2);
- **History**: a preview of the newest row ("Closed · 18:21"); it opens
  the history screen, newest first under day headers. Rows: Opened, Closed,
  Left open (5 min), Pressed, Not responding, Not pressed (Gate may be
  open). The second line says **who** only ("Dana", "Dana · away", "a
  phone", or "Remote or gate button" for an opening no ZigDash press
  explains); the hub's log also keeps how (app, widget, Quick tile, NFC,
  shortcut, Device Controls), which the app doesn't show. Hidden on an
  Engine that keeps no log (the gear then says Hub needs an update).
- **The gear** (Gate settings) opens a small sheet: the cause again with
  its fix (Turn on, Update, Set up; Update and the Engine's install go
  through Automations, never in a kiosk), then **Gate setup** (runs setup
  again from "Press twice") and **Door sensor** (its name, or No sensor).

The words are for the family: nothing on the tile names the Engine,
Zigbee2MQTT or the broker. This phone's name for the history and alerts is
one row in Settings ("This phone's name"; the phone's own name until one
is typed).

No automatic opening (geofence, the car's Bluetooth, arriving home). Not in
this plan.

### 3.4b ZigGate view (installed customers): dropped

**Dropped 2026-12-01 (owner): one app; gates are dashboard devices.** The
view, its per-phone setting (`ziggate_view`, removed at app start where an
earlier build left it), its route, the Home settings switch and the share
chip are gone from the app. The gate PIN it used is now §3.4c. What the
view was, for the record: a per-Home setting (by the installer or owner,
at home) that replaced the Home's dashboard with one screen, each gate as
a big button with the §3.4 states and its sensor, the hub's online state
and nothing else; a variant of kiosk mode, kept per phone and handed to
family phones with "Share this home" (`zg: 1`); leaving it asked for the
gate PIN, or a plain confirm with none. It used the tile's press path.

### 3.4c Gate PIN

**v1 sets no gate PIN** (owner decision 2026-11-30, simpler): setup never
creates one, and marking and unmarking need none.
A gate PIN set earlier (a bench hub), or later by a future option, is still
honoured everywhere: setup asks for it, and the Engine refuses a `/mark`
without it (`pin_exists`) or with a wrong one (`wrong_pin`, with the
lockout). The rest of this section describes that PIN. Risk accepted for
v1: with no PIN, any client on the
home broker can unmark a gate, which lifts the away, rules and Chat guard
for that relay (at home, broker access could already switch it). The gate PIN
is the Home's, not the phone's: the Engine keeps its salted hash with the
gates (file and a retained copy), so every phone of the Home, however it
joined, asks for the same PIN, and a change reaches them all. The Engine
checks it on every `/mark` and `/pin` while one is set; a phone checks it
locally before gate settings.
**Lifecycle:** `zigdash/gate/pin {id, old?, new}` sets it, at home only
(same rules as `/mark`); nothing in the v1 app sends it. Changing it needs
`old`. With no hash, a first PIN is refused (`blocked`: v1 has no way to
set one, and any client on the home broker could otherwise set one and
lock the owner out), and `/mark` takes no PIN.
The hash is PBKDF2-HMAC-SHA256 of the PIN's digits with a random 16-byte
salt, 20,000 iterations, 32 bytes (Node `crypto.pbkdf2`, async, as `hub/src/gates.js` does), sent as
`{v: 1, salt, iter, hash}` (base64).
The hash is kept in the Engine's file and published retained at
`zigdash/gate/pinhash` (mirrored to away phones). A forgotten PIN is reset
on the hub: delete `zigdash-gates.json`
from the Engine's data folder and restart Zigbee2MQTT (a documented
installer step); the gates come back as step-by-step with no PIN (and `pinhash` = `{none: true}` makes phones forget the old one). The Engine ignores its own `pinhash` copy
and republishes it if someone overwrites it, as it does for gates.
The kiosk's own per-phone PIN (kiosk.dart, plaintext `kiosk_pin`) stays as
it is for wall tablets and is not used for gates. A 4–6 digit PIN guards
against accidents (a family member unmarking a gate or switching it to
OPEN input), not attacks: anyone with the broker login could try every
PIN against the hash. Switching a gate to OPEN input always re-runs the
§3.2 guided check.

### 3.5 The other ways to press

Quick Settings tile, home-screen shortcut, home widget, Device Controls and
NFC tags all run through the headless ShortcutEngine and
lib/shortcuts/shortcut_engine.dart, but with different calls: widgets use
`toggle` and `cover`, Device Controls `set` and `level`
(ZigDashControlsService.kt:107–108), NFC `toggle` or `scene`
(NfcTagActivity.kt:180); `watch`
only reads state and is unchanged. For a device marked as a gate, the Dart side turns
`toggle` and `set on` into a press with `expect: "closed"`, refuses `set off`,
`level`, `cover` and `position`, and skips it inside `scene`; one unit test
per method. On a one-gang gate only the gate's own `state_<endpoint>`
presses; the device's other gangs are refused, never plain switches (a
garden-light widget on the same relay must not open the gate). So every native surface is covered in one file, and none of them
can close a step-by-step gate. When the hub refuses ("gate may be open"), the
surface says "Open ZigDash to press". A plain toggle presses only when it is
the gate's own switch, or when the shortcut was picked as the gate (its
picker writes `pickedAsGate`; the gate's current key is pressed, and once the
device is unmarked the flag is ignored). A step-by-step gate with no sensor
can never pass `expect: "closed"`: every surface refuses it and the pickers
show it "App only" (C8). NFC tags: the NFC screen gets the line
the website's gate page already has (OPEN-input gates, not where the phone
rests).

**A Zigbee button (B1, feat/gate-button).** Up to 3 approved buttons per
gate (SONOFF SNZB-01P), set at home with the gate's `/mark` (`buttons`:
their addresses). It is the one surface outside the app that can stop
or close a step-by-step gate: the owner decided (2026-12-11) that a
button works on its own, like the gate's remote, with or without a
sensor. Its `single` presses through `gatesPress` with `expect: "any"`;
`double` and `long` do nothing. What keeps it apart from the phone's
surfaces: it reaches the hub only from inside the mesh's range; only a
fresh report counts as a click (never Zigbee2MQTT's replayed cache or a
delayed publish); a button with a `debounce` or `throttle` option (its
own or `device_options`) can't be added, and its clicks never press but
get a `blocked` row ("Not pressed", one per gate a minute; the reason is
in the hub log); a button bound to a group or a device is refused the
same way (a Remove keeps the gate's other buttons as they are; their
clicks are checked every time); the 3 s busy window (a click repeated on
the radio leaves a "pressed a moment ago" row); at most
20 button presses a gate an hour (`too_many` in the history). The app's
range test ("press it 3 times from where you'll use it") runs before
the button is saved, and the picker leaves out the buttons of the
Home's other gates, so its presses move no gate. History names the
button; a low battery is told once a day. `hub/test/z2m/` runs the hub's side
of this on a virtual SNZB-01P inside the real Zigbee2MQTT (2.13.0 and
2.14.4): the radio, the broker, the clock, `sleep` and the logger are
fake.

### 3.6 Fast from a closed app

For every Home and every start (the app, a shortcut, the car), the
connection races the broker's own addresses against the relay (the
network-switch fix, 3.8.10): the relay starts at once on mobile data, else
1.5 s after the LAN connect if the broker's address hasn't taken a TCP
connect by then (1.5 s, not 1 s, keeps a slow hub broker winning at home:
once its TCP is up it keeps its full budget), and at the latest when the
broker's addresses all failed. The first to connect wins; a later one is
closed when its connect ends, before anything is wired to it. This is what
makes the cold-start bar (§6) reachable inside the shortcut's 8 s limit. A
shortcut panel, the Android Auto screen or the app opening also warms the
connection and sends the ping. mqtt_manager.dart runs each candidate on its
own throwaway client and hands the winner over (`_adopt`); one hub clock is
kept per manager and each relay candidate is sealed with it before it
connects. test/mqtt/net_switch_test.dart covers LAN wins, the relay wins,
both fail, the LAN answering late, network changes, and (C8) a press over
the race: the relay wins, the press is sealed in hub time, the ping goes on
the winner, and the late LAN loser changes neither status nor generation.
A shortcut's press itself (ShortcutGates) subscribes to the gate list and
the press answers while the race runs, and goes out within min(3 s, 8 s
since the tap) or not at all.

### 3.7 Android Auto

Android for Cars names garage doors in its **IoT** category
(`androidx.car.app.category.IOT`, reviewed against the Car App Quality
Guidelines for IoT). Build:

- a Kotlin `CarAppService` with one `GridTemplate`: one item per gate,
  loading until the hub's state is known;
- a tap presses through ShortcutEngine (`expect: closed`); "gate may be
  open" opens a second screen with one "Press anyway" button (`expect:
  any`), since car templates have no hold;
- only gates in the car, no other devices.

Play: the Android Auto opt-in in Play Console and its own review. Check the
minimum Car App API level for IoT on the Desktop Head Unit.

### 3.8 iPhone and CarPlay

CarPlay has no IoT category. The nearest is **driving task** (Apple's WWDC22
session lists tasks at the start or end of a drive), granted by Apple on
request; whether a home gate qualifies is Apple's call, and no garage
precedent was found. So:

1. **Week 1, free:** request the CarPlay driving-task entitlement with the
   gate use case.
2. **First iPhone release: an "Open the gate" App Intent** (App Shortcut):
   Siri by voice, also while CarPlay is connected, plus the Shortcuts app and
   the Action button. It runs the same press through a new headless Flutter
   engine on iOS (no native base exists yet). Decisions: it sends `expect:
   closed`; when the hub says "gate may be open" it asks with
   `requestConfirmation` ("The gate is open. Press anyway?") and then sends
   `expect: any`. `authenticationPolicy`: "Siri can open while the iPhone is
   locked" is a setting, **off** by default; the installer turns it on when
   the customer wants hands-free in the car and says what it means (anyone
   speaking to the locked phone near the gate can open it). Check on the
   bench that Siri runs it in CarPlay with the setting on. No Lock Screen
   control in this step (an iOS 18 widget extension, later).
3. **CarPlay app only if Apple grants the entitlement**: one `CPGridTemplate`
   with the gates, the same rules as Android Auto.

Alternative not taken: CarPlay shows **HomeKit** garage doors natively. That
would need a HomeKit or Matter bridge on each hub and Apple Home set up per
customer; it is the fallback to study if Apple refuses the entitlement.

### 3.9 Pro

Unchanged rules: pressing at home is free, from away is the remote feature
(Pro). Installed customers get Pro with the install (business plan §3).
The car and Siri follow the same rule.

## 4. Build order and size (evenings)

**Order (owner's call, 2026-11-29): the app part is built first, but it ships
in the same release as the hub part.** v2.3 shipped P2a alone; its review
(6/10) showed why that is unsafe: before P1, rules already on the hub can
still press a gate, away phones never receive the gates, and nothing on the
hub ends a stuck press or drops a late or replayed one. So P2a is built and
unit-tested first against a fake Engine (the §3.3 contract is fixed), then
P1, then P2b, and **P2a + P1 + P2b + P3 go out as one Android release**.

| Step | What | Size |
|---|---|---|
| H0 hardware bench (no code) | Owner's gate: measure the 24 V (AC → a DC adapter, as the business plan §3.4 says). Wire a MINI-ZBD; set inching 1 s, `power_on_behavior: off`, `delayed_power_on_state: false`; check `external_trigger_mode` and `detach_relay_mode` so a wired button can't latch the relay (installs: nothing on S1/S2). Press with today's tile; cut power 5 times; try `on_time`. Then one Tuya controller (TS0601/ZM-102-M) with its reed, and one Shelly 1 Gen4. Pass: 20 presses each, 0 stuck, 0 opens after power cuts. | 1–2 |
| P2a app, built first | "This relay opens a gate" setting with the §3.2 input check (step-by-step by default), layer-1 writes and the test press (§3.2 wiring rule on step-by-step gates), `/mark` requests at home and the read-only `zigdash/gates/<ieee>` cached per Home (also for the headless engine, in shared preferences), the existing-rules check (§3.3), the view flag in the share (dropped 2026-12-01), `trigger`/`garage_door_contact` recognition, gate tile with the §3.4 states, shortcut_engine.dart mapping for all native surfaces (one test per method and gate kind), scenes skip gates, scene and rule pickers hide them, the §3.4b ZigGate view (dropped 2026-12-01), 13 languages | 10–13 |
| P1 hub | Engine: approved-sensor window table, gates owned by the Engine (`/mark`, `zigdash-gates.json`, retained read-only copies with `rev` and tombstones, the gate PIN hash) and their mirror to away phones, press topic, `expect` check with sensor freshness, ping, late/replay/`dir`/3-s gap, `/set` refusal for gates, rule guard, timed + state watchdog, result topic and the non-retained up path, the no-file start (5 s settle dropping every sealed `/set`, rule command and Chat write, adopted gates forced to step-by-step, no PIN adopted), the gate PIN (`zigdash/gate/pin`, `pinhash`), self-stop behaviour (`gates_stopped`), `gates: 1` (capability) in the retained state; unit tests with a fake clock and a fake `zh.lastSeen` | 7–9 |
| P2b app, hub press | Capability check (below); every gate press through `zigdash/gate/<ieee>/press` (OPEN-input too), ping/offset and the hub-time seal for every remote command, results on the tile, step-by-step one-tap/hold per §3.4 and on the native surfaces per §3.5, `gate_press` event and policy line | 4–6 |
| P3 connect | §3.6 race, gate Homes and shortcut/car paths only, with its tests | 3–4 |
| P4 Android Auto | CarAppService, grid, confirm screen, DHU, Play opt-in | 4–5 + review |
| P5 iPhone | iOS headless engine, App Intent (same ping, hub-time seal and `dir` as Android, via the shared Dart relay client; check it), settings, Siri-in-CarPlay check; CarPlay grid if granted | 8–12 (+2–3) |

**Capability check.** The app uses the hub press only when the Engine's
retained state says `gates >= 1` **and** the Engine was heard recently: the phone received its state
within 90 s (`lastHeardAt`, the phone's receive time), or a pong to its
own ping on this connection (its arrival counts toward the same 90 s, so a
tile is ready about a second after connecting instead of waiting for the
30 s state pass; after that the live states keep it ready), never the hub's `at`
against the phone's clock, so a phone whose clock is wrong still passes
(`EngineHealth.phase` compares `now − report.at` with 10 min and would
fail it; `EngineReport.decode` gains the field). A hub whose Engine has no
`gates` shows "Can't reach the gate" on the tile and "Hub needs an update"
on the gate page. Retained copies of the state don't count as "heard" (messages with the
retain flag are ignored for `lastHeardAt`; `MqttRxMessage` and
`RelayMqttClient._onRelay` gain that flag, which they drop today), so a
dead Engine fails at once: "Not responding" once its kept state is over
90 s old with no pong (as built, both read "Can't reach the gate", §3.4),
"Can't reach the gate" when the phone's connection is
lost or, away, the hub is off the relay; "Checking…" (nothing to press)
only while the tile waits for the Engine's first word after connecting. The headless engine keeps the last verdict the app
saw, in shared preferences, and does not subscribe to the state on a cold
press (the §6 cold bar). It does subscribe to `zigdash/gates/<ieee>` next
to the device topic it already subscribes to for every
`toggle`/`set` (shortcut_engine.dart; `scene` waits for all of
`zigdash/gates/#`, §3.3), and treats the device as a
gate if a retained copy arrives in that wait (the §3.3 300 ms rule), so a
widget or tile on a relay that another phone marked as a gate since this
phone's app last opened can't toggle it; its time counts in the cold bar. When the verdict is "supports gates" and no answer comes, the
surface says "Not responding" and never falls back to a direct press (no
double press). A stale state after an Engine crash or a downgrade fails safe:
a downgraded Engine rewrites its state without `gates` within 30 s, and
gate presses go off. With no Engine (external JS off) there is no gate
mode.

Together P2a–P3 are 24–32 evenings, 6–11 weeks at 3–4 evenings a week plus
one evening in three for ZigDash releases: mid-February to late March 2027
(docs/design/ziggate-tasks.md). H0 must pass before the release. **No paid installs before the release
and G0** (owner's decision, 2026-11-29; the business plan's hard rule), so the
first installs follow the release. P4 is the
release after; P5 rides the next iOS release; the CarPlay request goes out
in week 1.

**Build notes from the 9/10 review (settle while building):**
- `ShortcutEngine.scene` also reads `<base>/bridge/groups` (as
  `_shutterActions` reads `bridge/devices`); without it in 3 s and with
  gates in the Home, it skips every group action.
- The gate matcher also knows `<base>/<ieee>/set` and a group's numeric id
  (or looks each topic up in `bridge/devices` and compares ieee).
- Own tiles (3.8.7) whose `publishTopic` is a gate's `/set` go through the
  same matcher: they press or refuse.
- The in-app `activateScene` waits for the gates burst on a just-connected
  app (300 ms quiet, 3 s), like relay taps.
- "All shutters" (`shutterActions`) skips gates, one test.
- Scenes and own tiles never publish under `zigdash/` (the matcher refuses
  it in gate Homes); the own-tile editor also refuses `zigdash/` and
  `<base>/bridge/` topics when saving.

**H0 results so far (2026-11-29, owner's desk, MINI-ZBD firmware 1.0.0,
Zigbee2MQTT 2.13.0 on the SMHUB Nano):** inching ENABLE / 1 s / mode OFF:
20/20 presses ended by themselves after 0.98–1.08 s, the relay answered
in ~0.1 s; `power_on_behavior: off` + `delayed_power_on_state: false`:
5/5 real power cuts came back OFF, settings kept; link quality 184–208, the
relay is a router. Still to do: the same at the gate (24 V AC/DC measured,
wired to the board's input), `on_time`, the Tuya controller and the Shelly.

## 5. Tests before each release

- P2a unit: per-gate topic round-trip and an unknown `v`, the input check, the existing-rules check, `/mark` requests and the cached read-only gates, step-by-step press off without the capability, every shortcut_engine method on both gate kinds, scene skip, picker hide, test-press verdicts with a fake relay.
- Capability: stale retained state, downgraded Engine, no answer with the verdict cached ("Not responding", no direct fallback).
- v2.5: capability with the phone's clock 10 min fast (still on), an old Engine (non-gate commands don't wait, gate tile says "Update the ZigDash Engine"), a result or ping answer never replayed after a reconnect and a foreign `id` dropped, Engine start with rules and a sealed `/set` arriving before the gates are read (dropped), the input check after the test press with a 4 s second press, gate settings behind the gate PIN (same PIN on a phone that joined by hand), a sealed `/mark` refused, a wrong PIN refused, step→OPEN without the tagged press pair refused, a no-file start with a forged retained `rev` and `input: "open"` (adopted as step-by-step, no PIN adopted, every `/set` dropped for 5 s), the PIN reset by deleting the file and then a new PIN set (marking refused until then), a cold relay tap on a Home with no gates and no Engine (toggles after the 300 ms quiet), "Forget gate settings" with the Engine off, a power cut while the gates file is written, a broker restart without a Zigbee2MQTT restart (gates back within 30 s), a widget tap on a relay another phone marked since this phone's app last opened (treated as a gate), "Forget gate settings" seen by a second phone (tombstone), a first mark sent as OPEN (stored as step-by-step), a scene widget with a stale cache on a relay marked elsewhere, by name, endpoint form and group (skipped), a scene after a Zigbee2MQTT rename of the gate (skipped), a QoS 1 redelivered LAN press (ignored), an Engine restart with a fresh closed sensor (one-tap works at once), a tombstone after a broker restart (phone drops the gate), the Engine self-stopped (presses refused, watchdog on, "Engine stopped"), a `trigger` device with no layer 3.
- Unit: press command, gates list, §3.4 states, Engine `expect` + sensor
  freshness, ping offset, late/replay/`dir`/gap, `/set` refusal, rule guard,
  both watchdogs (fake clock), connect race.
- Bench (owner's gate, or a relay and contact sensor on the desk): press at
  home and through the relay; cut the phone's data mid-press (contact still
  ends); two phones within 1 s (one "a moment ago"); replay a captured sealed
  press, and again after an Engine restart (both refused); a sealed direct
  `/set` to the gate (refused);
  sensor battery removed for 3 h (one-tap surfaces refuse); unplug and plug
  the relay (stays off); phone clock set 10 min wrong, on the LAN and through the relay (ping
  answered, press works); hub clock jumped after boot ("Too late", the next tap works); retained messages wiped and the Engine restarted (sealed `/set`
  and a rule both refused, gates republished from the file); a LAN client
  publishing `input: "open"` over a gate's retained copy (Engine republishes
  its own); an unmark while a phone is away (tombstone seen); a rule and a
  sealed `/set` through the endpoint form and through a group with the gate
  (refused); a scene saved before the device was marked as a gate, or on another
  phone, run from a widget and from the app (gate skipped); saving a new
  scene with the gate (picker doesn't offer it); Device Controls on/off and slider on the gate (press or
  refused); each candidate sensor left alone for 24 h to measure its
  check-in interval (sets its window; the SNZB-04P is the install kit's
  candidate, and `GATE_SENSOR_WINDOWS` stays empty until it is measured);
  **inching on its own**: once a relay is a gate every app press is a plain
  ON that the Engine ends at `pressSeconds + 1 s`, so app presses don't show
  that the relay ends a press itself; 10 direct `ON`s from the Zigbee2MQTT
  frontend (the hub's watchdog acts only after `pressSeconds + 2 s`) must
  each report OFF within ~1.5 s (H0: 0.98–1.08 s), and one power cut during
  such an ON must bring the relay back OFF; the split setup (test press at
  home, Back on "Press twice", "Gate setup" from the gate's page on the gate),
  timed.
- Emulator screenshots of the gate tile states before asking for an upload
  (house rule); Android Auto on the Desktop Head Unit.

## 6. Bars (one set, shared with the business plan)

Measured as **"gate moved"**: the sensor leaves closed within 5 s of the tap
(OPEN-input bench without a sensor: stopwatch, tap to motion).

- **To ship the P2a–P3 release** (bench on the owner's gate, mobile data through the
  relay): **warm app** (connected, or a shortcut/car screen already open)
  tap-to-motion ≤ 3 s in ≥ 98 of 100 presses (the business plan's G0 bar);
  **cold start** from a Quick Settings tile ≤ 6 s in ≥ 95 of 100; 0 stuck
  presses; 0 wrong-direction presses.
- **Pilot** (business plan G1, first 3 installs, 2 and 8 weeks): ≥ 99% of
  presses answered "Pressed" or a correct refusal when the home internet is
  up (from the event's `hub_online`: the relay's `homes/<id>/hub` presence at
  the time of the press); any gate that moved by itself, or closed when a one-tap surface was
  used, stops new installs until fixed.

Event `gate_press {from: tile|qs|shortcut|widget|controls|nfc|car|siri,
path: local|remote|relay, cold: bool, hub_online: bool, ms (tap to hub answer), moved_ms,
result: ok|may_be_open|late|replay|gap|off|unreachable|no_answer}`; privacy
policy updated before the release, as for every new event. **As built**
(C8): only the shortcut surfaces send it (`from: qs|widget|controls|nfc`),
kept on the phone and sent at the next app start, with `cold`, `ms` in
ranges (<1s, 1-2s, 2-3s, 3-6s, 6-8s, >8s) and `result:
ok|may_be_open|late|no_answer|unreachable|gap|off`; no `path`,
`hub_online` or `moved_ms`, and no event for presses in the app. The bench
(U15) supplies what the event doesn't; store/PRIVACY.md has the row
(draft, owner approves). The business
plan's G0 line is updated to say "warm app" and to point at this §6. To avoid
two "G0"s, this plan's bench is H0.

## 7. Risks

- **Closing on a car or person.** One-tap surfaces can't close a step-by-step
  gate (hub check, §3.3); hold or a confirm screen only in the app and the
  car; installs only on gates with working photocells (checklist); never
  automatic opening. The exception is a gate's own Zigbee button (§3.5,
  the owner's decision): it acts like the gate's remote, from inside the
  mesh's range only, capped at 20 presses an hour.
- **A stale or dead sensor.** The freshness window refuses one-tap presses
  once the hub stops hearing from it; the app shows "Gate sensor silent" on
  the tile and in the hub status. Left over: a sensor that dies reading
  "closed" stays inside its window for a while; if an RF remote opens the
  gate meanwhile, a one-tap press would close it. Photocells stay a hard
  install requirement for this reason, and the window is kept short (2× the
  measured check-in).
- **MINI-ZBD batches without working inching**: the test press tells the
  installer before leaving; layer 3 ends presses anyway.
- **Car review rejection** (Google) or **no CarPlay entitlement** (Apple):
  phone shortcuts and Siri still cover the car; the gate page promises only
  what has shipped.
- **Connect race regressions**: limited to gate Homes and shortcut/car paths
  first; connect-order tests; a week of analytics (setup success, `path`
  share) before widening.
- **Weak Wi-Fi at the driveway** stalls a phone that just joined it.
  Installer checklist: Wi-Fi at the gate approach, or turn on the phone's
  switch-to-mobile-data option.
- **Old app versions on the home network** bypass the step-by-step check
  (§3.3 "What stays open"); handled at handover, not in code.

- **Forged states on the home network.** Anyone with the broker login can
  publish a fake device state (a door contact); the alert flows would
  notify on it, and an auto-close rule could act on it, which is why
  marking a gate clears rules that target it and why the app's matcher
  refuses state topics from scenes and tiles in gate Homes.

## 8. Not in this plan

Per-person keys, guests, admins, per-resident logs (the building plan).
Automatic opening. Other devices in the car. A separate gate app (a
ZigGate store app built from the same code is decided later: when the
install business passes G2 or the building plan goes ahead; Apple's
duplicate-app rule 4.3 is the risk to check then). A Lock
Screen control on iPhone.
