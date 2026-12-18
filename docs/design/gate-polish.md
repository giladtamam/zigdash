# Gate polish: the press you can see, a health row, opens today (plan rev 1)

Owner, 2026-12-18, after a tour of the Shelly app with the desk Shelly: "ui/ux looks amazing … I really like to take ideas and be top
notch in features and ui/ux"; asked which ideas, "go with your recommendation, also I like the animation". The animation is the
Shelly app's press: its rocker slides up, a green glow comes on behind it, a thin progress line runs along its top, and "Turning off
in 00:00:01" counts down beside it.

Three things, all on screens that exist; nothing new to set up, no new setting, no server change:

- **A. The press you can see.** After the relay confirms a press, the gate's button shows the press running for as long as the relay
  holds, then a tick.
- **B. A health row** on the gate's page: one short chip for the gate's devices (relay, sensor, buttons): "All good", or the worst
  thing wrong; a tap shows each device.
- **C. Opens today**: "5 today" on the gate page's History row.

Not in it: a picture per gate, search in settings, hours and days (parked by the owner on 2026-12-08), anything for the home-screen
widget, Quick Settings, NFC or the car, and anything for the gate with no hub (its own plan, after its trial).

Rules kept from the design docs: a tile has a one-word chip, one action and at most one line (`gate-press.md` §3.4); words are for
the family and never name the Engine, Zigbee2MQTT or the broker; one action per screen, status as a short chip, no explanations on
screen; Material 3 durations through `SignalMotion.of`, nothing loops, everything instant when the system turns animations off
(`signal-2.0.md` §6, `test/core/theme/motion_test.dart`).

Building waits for the owner's go after this plan scores 9. The owner put new gate *features* off until the first installs
(2026-12-08); these three change how existing ones look and read, and he asked for them on 2026-12-18.

## 1. What is there today (main a17fe764)

- One button for a gate's action, `GateActionButton` (`lib/features/gates/gate_tile.dart:143`), drawn by the dashboard tile
  (`gate_tile.dart:123`), the gate's page (`gate_page.dart:567`) and an invitee's People tile (`people/people_gate_tile.dart:172`).
- What it shows comes from `gateTileView()` (`gate_tile_view.dart:191–305`):
  - `sending` gives "Pressing…" (a disabled button);
  - an accepted press gives "Pressed" with the chip Opening (one tap, or a tap on an open-input gate) or Pressed (a hold), for the
    3 s in which the hub refuses another press (`gate_tile_view.dart:258–267`, `gate_press_client.dart:76`);
  - failures have their own chips and lines (no answer, not sent, too late, can't reach, may be open, pressed elsewhere).
- "Accepted" (`ok`) means the hub saw the relay report the press: its ON, or an OFF before the hub's own (`hub/src/gates.js:1317–1327`). The relay ends the press itself after
  `Gate.pressSeconds` (0.5–3 s, default 1; written to the relay as inching at setup, `gate_setup.dart:11–19`, `gate.dart:105–107`).
  Nothing tells the tile when the relay turned off.
- The only animation is the hold button's 1 s fill (`gate_tile.dart:356–365, 498–519`). No haptics on the gate path, no
  announcement for screen readers after a press.
- The gate's page (`gate_page.dart`): a hero card (fence, large chip, "Last seen 3 h ago" while the sensor is silent, the button), a
  card of rows (Gate alerts, Press with one tap, People), the History row with its newest entry (`_HistoryCard`, :651).
- Device health is known already: `DeviceHealth` (`devices/device_health.dart`: battery, low battery at 20 %, link quality, weak
  under 30, online when Zigbee2MQTT tracks availability, last heard) from `deviceHealthProvider`
  (`devices/devices_providers.dart:73`), drawn on the Devices tab with `deviceHealthLine()`
  (`devices/screens/devices_screen.dart:524`) and on a device's page.
- History is the hub's retained log `zigdash/gate/log`: the last 300 entries of all the Home's gates, hub times, newest last
  (`gates.js:66`, `gate_history.dart`). `gateRows()` (`gate_history.dart:235–305`) folds a press into the Opened row it caused.
  Nothing counts.

## 2. A. The press you can see

### What it looks like

The button stays where it is, 56 dp high, so no tile or row moves.

1. Tap (or the hold completes): "Pressing…" as today, a disabled button, still. No spinner: nothing loops.
2. The hub's `ok` arrives: the button turns the action colour (`roles.active`) with a soft glow around it (a shadow of the same
   colour), and a 3 dp line runs along its bottom edge from the start side to the end side in `pressSeconds`: the relay's own hold.
   The label is "Pressed", as today. A light haptic (`HapticFeedback.lightImpact`) when it starts: the moment the relay clicked.
   (The other controls tick on sending and buzz hard on a refusal, `panels/widgets/control_action.dart:43, 99`; a gate's tick
   waits for the relay, as only that says something happened.)
3. The line reaches the end: the glow fades (`SignalMotion.standard`) and a tick comes in before the label ("✓ Pressed")
   for the rest of the 3 s, then the button goes back to its normal self as today.

No countdown digits: a press is 0.5–3 s, and "00:00:01" for one second is noise; the line is the countdown (owner's decision D1).

### Where it is in the code

- `GateActionButton` becomes a stateful widget. It starts its line only when it sees `view.action` change from `pressing` to
  `pressed` (`didUpdateWidget`). Built already in `pressed` (the page opened during the 3 s, or a rebuild), it shows step 3 at once:
  the tile and the page never show two different runs.
- A new parameter `pressSeconds` (num, default 1). The tile and the page pass `controls.entry.gate?.pressSeconds ?? 1`; the People
  tile passes nothing, as an invitee's copy has no press length (`people_homes.dart:31–45`): one second, the default.
- The line's controller: `AnimationController(duration: SignalMotion.of(context, pressSeconds * 1000 ms))`. With animations off
  this is zero: no line, no glow, the tick at once (and the haptic still, as it is not motion). `signal-2.0.md` §6 gets one line:
  "A gate's press shows the relay's real hold as a one-shot line (gate-polish.md); it is a time, not a decoration."
- Screen readers: the label's change from "Pressing…" to "Pressed" is a live region (`Semantics(liveRegion: true)`, as setup does,
  `gate_setup_screen.dart:727`), so it is read once when `ok` arrives; the tick doesn't change the label, so nothing more is read.
- Failures: unchanged. No shake, no colour flash.

### Tests

- `test/features/gates/gate_tile_test.dart`:
  - pressing → pressed starts the line; it lasts `pressSeconds` (pump 1 s for 1 s, 3 s for 3 s); the tick shows after it; the
    button stays disabled for the 3 s;
  - built in `pressed`: the tick at once, no line;
  - animations off: no line, the tick at once;
  - the label is a live region while pressing and pressed, and the tick leaves the label as it is;
  - the tile's height doesn't change through the whole press (the existing IntrinsicHeight rows);
  - a haptic call per press (`SystemChannels.platform` mock), none on a rebuild.
- `test/features/people/people_gate_tile_test.dart`: an invitee's press runs for 1 s.
- A golden of the button mid-line and with the tick (`test/goldens/gate_tile_golden_test.dart`), rendered on Linux through the
  throwaway `ci/update-goldens` branch.
- `test/core/theme/motion_test.dart` passes unchanged (the duration goes through `SignalMotion.of`).

## 3. B. The health row

### What it looks like

A new row in the gate page's card of rows, after People: a heart-pulse icon, "Health", and on its end one short chip:

| Chip | When (worst first) |
|---|---|
| Offline | the relay is offline (Zigbee2MQTT tracks availability), or doesn't answer |
| Sensor offline | the sensor is offline or doesn't answer |
| Sensor silent | the gate's sensor is silent (3 h without a report, `gate_live.dart:252–255`) |
| Battery 12 % | the lowest battery of the sensor and the buttons, when one is low (20 % or less, or `battery_low`) |
| Weak signal | any of them under link quality 30 |
| All good | none of the above |

A tap opens a sheet with one line per device: its name, what it is to the gate (Relay, Sensor, Button), and
`deviceHealthLine()`'s line (battery, signal, offline, last heard). A tap on a line opens that device's page. That is the row's one
action.

### Where it is in the code

- A pure function `gateHealth(gate, Map<String, DeviceHealth>, GateSensorState?) → GateHealth {chip, devices}` in a new
  `lib/features/gates/gate_health.dart`, with its own unit tests for every row of the table and the order between them.
- The row reads `deviceHealthProvider` for the gate's relay (`gate.ieee`), sensor (`gate.sensor`) and buttons (`gate.buttons`).
- The row is there whenever the page is (owner at home or away through the relay: the hub forwards every Zigbee2MQTT report). An
  invitee has no gate page.
- A device the app has no health for yet (no report this session and none kept) is left out of the chip; the sheet says "No report
  yet" for it (the existing `deviceNoReport`).
- The hero's "Last seen 3 h ago" stays as it is.

### Tests

`gate_health_test.dart` (the table, a relay with no availability tracking, a gate with no sensor, a button with no battery report,
two low batteries: the lowest shown); `gate_page_test.dart` (the row and its chip, the sheet, a tap to the device page).

## 4. C. Opens today

### What it looks like

The History row on the gate's page gets a short chip before its chevron: "5 today". Nothing when there are none.

### What counts

- A gate with a sensor: the Opened rows of today (`gateRows()`), whoever or whatever opened it, the remote and the gate's own button
  included.
- A gate with no sensor: the Pressed rows of today. A press that wasn't confirmed (`notResponding`) or refused (`notPressed`) doesn't
  count. "5 today" says neither opened nor pressed, so the same words fit both.
- Today: from local midnight. An entry more than 10 minutes in the future is left out (a hub without NTP writes wrong times,
  `gate_history.dart:5–7`).
- The log keeps 300 entries for all the Home's gates. If its oldest entry is after midnight, today may be cut: the chip says
  "5+ today".
- It updates with the log, and at midnight with the page's minute timer (`gate_page.dart:69–79`).

### Where it is in the code

A pure function `gateOpensToday(GateLog, ieee, {hasSensor, now}) → ({int count, bool cut})` beside `gateRows()`, and the chip in
`_HistoryCard`. Tests in `gate_history_test.dart`: sensor and no sensor, midnight on both sides, a future entry, a cut log, two
gates in one log, zero (no chip).

## 5. Words

New strings in `app_en.arb` and the 12 other languages (AI translations; the owner accepts them): Health, All good, Offline (the
existing `devicesOffline`), Sensor offline, Sensor silent, Battery {percent} %, Weak signal, Relay, Sensor, Button,
"{count} today" and "{count}+ today" (ICU plurals). The test that checks every gate chip in every language
(`gate_tile_test.dart:297`) is extended to the new chips.

## 6. Order of work and size

1. A, with its tests and golden: about 1.5 evenings.
2. B: about 1.5 evenings.
3. C: about 1 evening.
4. Words in 13 languages, emulator screenshots of all three (light and dark, a phone and a tablet) before anything is uploaded.
5. The built work scored by an independent agent, 9 or more, then a release with the owner's go: Android first, iOS after. The next
   version code is 168 or more (`fix/demo-home` also waits for 168: whichever goes first takes it).

No new analytics event: these change how a press and a page read, not what anyone does.

## 7. Owner's decisions

- **D1.** Countdown digits beside the line, as in the Shelly app? Recommended: no; the press lasts one second.
- **D2.** The health row when nothing is wrong: "All good", or no row at all? Recommended: "All good"; it is the answer to "is my gate
  all right?".
- **D3.** A haptic when the relay clicks? Recommended: yes.
- **D4.** Opens today on the dashboard tile too? Recommended: no; the tile keeps one chip, one action, at most one line.
