# Gate polish: the press you can see, the door sensor's battery, opens today (plan rev 2)

Owner, 2026-12-18, after a tour of the Shelly app with the desk Shelly: "ui/ux looks amazing … I really like to take ideas and be top
notch in features and ui/ux"; asked which ideas, "go with your recommendation, also I like the animation". The animation is the
Shelly app's press: its rocker slides up, a green glow comes on behind it, a thin progress line runs along it, and "Turning off in
00:00:01" counts down beside it.

Three things, all on screens that exist; nothing new to set up, no new setting, no hub, relay or server change:

- **A. The press you can see.** When the hub confirms a press, the gate's button lights up in the action colour with a tick before
  "Pressed", and a thin line runs along it for as long as the relay holds.
- **B. The door sensor's battery.** A row on the gate's page, only while the gate's door sensor reports a low battery.
- **C. Opens today.** "5 today" on the gate page's History row.

Not in it, and why:

- A health row for every device of the gate (rev 1). "All good" can't be proven: away, and wherever Zigbee2MQTT doesn't track
  availability, the app doesn't know a device is offline. The relay's and the sensor's silence are on the page already (the hero's
  chip and "Last seen 3 h ago"). Weak signal comes and goes (`device_health.dart:8–10`).
- The buttons' batteries. The app hears a button only on the Devices tab or while pairing one, so a row would go stale. The hub
  already tells the owner about a button under 20 %, once a day (`hub/src/gates.js:1479–1492`).
- A picture per gate, search in settings, hours and days (parked by the owner on 2026-12-08), the home-screen widget, Quick
  Settings, NFC, the car, and the gate with no hub (its own plan, after its trial).

Rules kept from the design docs:

- A tile has a one-word chip, one action and at most one line (`gate-press.md` §3.4).
- Words are for the family and never name the Engine, Zigbee2MQTT or the broker.
- One action per screen, status as a short chip, no explanations on screen.
- Material 3 durations go through `SignalMotion.of`, nothing loops, and everything is instant when the system turns animations off
  (`signal-2.0.md` §6, `test/core/theme/motion_test.dart`).

Building waits for the owner's go after this plan scores 9. The owner put new gate *features* off until the first installs
(2026-12-08). These three change how existing screens look and read, and the owner asked for them on 2026-12-18.

**Rev 2** answers the review of rev 1 (6/10); §8 lists each point and where it went. In short:

- The tick comes with "Pressed" from the hub's answer, so every press length gets one.
- The line runs from the press client's record, not from the widget's rebuilds.
- The haptic fires once, from the press itself.
- Screen readers hear the outcome from the chip.
- B shrank to the door sensor's battery.
- C shows a count only when the log provably holds all of today.

## 1. What is there today (main a17fe764)

### The press

- One button for a gate's action, `GateActionButton` (`lib/features/gates/gate_tile.dart:143`). Three surfaces draw it, and nothing
  else draws a gate's button or chip:
  - the dashboard tile (`gate_tile.dart:123`, built in `panels/widgets/device_tile_panel.dart:140` from `GateControls`);
  - the gate's page (`gate_page.dart:567`);
  - an invitee's People tile (`people/people_gate_tile.dart:172`).
- `gateTileView()` (`gate_tile_view.dart:191–305`) decides what the button shows:
  - a press on its way gives "Pressing…": a disabled grey button, and the state chip unchanged;
  - an accepted press gives "Pressed", disabled grey, with the chip Opening (a tap) or Pressed (a hold or one tap) (`:264–267`);
  - failures change the chip (Not pressed, Not responding, Can't reach the gate) and the button (Try again, the hold, or Press)
    (`:268–293`).
- The Home's `GatePressClient` keeps each gate's last press as a `GatePressRecord(result, at)`, `at` on its own monotonic clock
  (`gate_press_client.dart:48–61`, `_record` at `:329–353`):
  - Pressed shows for `pressedFor`, 3 s from that moment (`:76`, `:342`);
  - an answer that comes after the 7 s wait replaces "no answer" with a new record at its arrival (`_onResult`, `:299–327`).
- `gateTileLive()` (`gates_providers.dart:259–294`) gives the surfaces only the shown result and the press function; `gateControls()`
  wraps them in its closures (`gate_controls.dart:74–89`). Both are built only there.
- What `ok` means: the hub saw the relay report the press. That is its ON, or an OFF before the hub's own OFF went out (`gates.js:1319–1326`).
- The relay then ends the press itself after `Gate.pressSeconds` (0.5–3 s, default 1, `gate.dart:103–107, 171`; the setup writes it
  as inching, `gate_setup.dart:11–19`, and always passes 1, `gate_setup_entry.dart:115, 375`).
- A controller (`GateKind.trigger`, `gate.dart:48`) has no inching: `pressSeconds` means nothing there.
- The People tile has no press record. It keeps its own `_pressing` and `_answer` and a 3 s timer after `ok`
  (`people_gate_tile.dart:23, 94–117`). An invitee's copy of a gate has no press length (`people_homes.dart:31–45`). Its answer line
  is empty on `ok` and says why on every failure (`:31–43`).
- Motion and feedback today:
  - the only animation is the hold button's 1 s fill. Its controller has no duration until `didChangeDependencies` sets
    `SignalMotion.of(context, …)` (`gate_tile.dart:350–366`);
  - no haptics on the gate path (the other controls: `panels/widgets/control_action.dart:43, 99`);
  - no live region on a gate (the app uses `Semantics(liveRegion: true)` elsewhere, e.g. `gate_setup_screen.dart:727`).
- No golden shows a pressed gate: `test/goldens/gate_tile_golden_test.dart` draws Press and the hold only.

### The page

- `gate_page.dart` draws, in order:
  - a hero card (`:512–579`): the fence, the large chip (`:554`), "Last seen 3 h ago" while the sensor is silent, and the button;
  - a card of rows (Gate alerts, Press with one tap, People);
  - the History card (`_HistoryCard`, `:651–706`) with its newest row.
- A minute timer rebuilds the page (`:69–85`); times come from `gateNowProvider`.
- The page is a route of its own (`core/router/app_router.dart:403`), pushed over the dashboard
  (`device_tile_panel.dart:150`). The home shell stays under it.

### The door sensor's battery

- `batteryLowIn()` (`devices/device_health.dart:16–21`): `battery_low`, or 20 % or less.
- `batteryWatchProvider` (`devices/devices_providers.dart:186–220`) records each device's low state per Home in the database
  (`DeviceRegistryDao.observeBattery`, `data/database/daos/device_registry_dao.dart:148–167`):
  - it runs while the Home's shell is up (`home/home_shell.dart:78`);
  - it reads only messages the app already receives, so it adds no subscription.
- The record keeps `batteryLow` and `acknowledged`:
  - a device's first reading is stored as seen, low or not (`nextBatteryFlag`);
  - a device page opened marks it seen (`acknowledgeBattery`, `devices/screens/device_page.dart:183`).
- The only query today is `watchBatteryAlerts` (`:177–186`): low *and* not seen, for the Devices dot.
- Who listens to which device:
  - a gate's sensor topic is followed while its tile or page is built (`gateSensorProvider`, `gates_providers.dart:216–245`);
  - a button's topic only on the Devices tab (`base/#`) and while pairing it (`gate_buttons_screen.dart:79–92`).

### History

- The hub's retained log `zigdash/gate/log`, `{v, at, e}`:
  - at most 300 entries for all the Home's gates (`gates.js:66, 1770–1775`), in the order written, newest last, in hub ms;
  - its copy also drops its oldest entries while too big to seal for the relay (`gateLogCopy`, `gates.js:1781–1790`);
  - nothing in it says it was cut, and `GateLog.decode` keeps only the entries (`gate_history.dart:94–112`);
  - what arrives is always the newest part of the hub's log, unbroken.
- `gateRows()` (`gate_history.dart:239–305`) folds a press into the Opened row it caused. Nothing counts.
- The History card's provider (`gate_page_rows.dart:180–199`) gives only the newest row (`GateHistoryRow`, `:108–129`).

## 2. A. The press you can see

### What it looks like

The button keeps its place and its 56 dp, so no tile or row moves.

1. **Tap** (or the hold completes): "Pressing…", as today. A disabled grey button, still. No spinner: nothing loops.
2. **The hub's `ok` arrives.** At that moment:
   - the button cross-fades (`SignalMotion.stateChange`, 200 ms) into the action colour (`roles.active`), text and icon in
     `roles.onActive`, with a tick before the label: "✓ Pressed";
   - a soft glow in the action colour comes on behind it. It is a shadow at 40 % with a 10 dp blur, so it stays inside both cards'
     14 dp edge and nothing clips it. It shows little in light mode: it is an accent, and the colour and the line carry the meaning;
   - a 3 dp line in `roles.onActive` at 60 % runs along the button's bottom edge, inside its rounded corners. It goes from the start
     side to the end side (right to left in Hebrew) in `pressSeconds`: as long as the relay holds;
   - a light haptic (`HapticFeedback.lightImpact`). A gate's haptic waits for the hub's answer, as only that says the relay clicked.
3. **The line reaches the end.** The line and the glow fade out (`SignalMotion.standard`). The button stays "✓ Pressed" for the rest
   of the 3 s.
4. **After 3 s**, as today, the button goes back to its normal self.

There are no countdown digits: a press is one second, and "00:00:01" for one second is noise. The line is the countdown (D1).

The line shows the press's length counted from the hub's answer. It is not a measurement of the relay:

- an answer from away comes a little after the relay clicked;
- the hub can answer on the relay's OFF when it missed the ON (`gates.js:1326`);
- an invitee's line is always 1 s.

`signal-2.0.md` §6 gets one line: "A gate's press shows its length as a one-shot line on its button (gate-polish.md): the press's
time, not a Material duration; with animations off it isn't drawn."

### The run: one input, filled by each surface

`GateActionButton` gets two new parameters:

- `run`: the press being shown, `({Object key, Duration ago, bool late})`, or null;
- `pressSeconds`: the line's length, or null for no line.

The button reads them as follows:

- **A run with a new key** starts the line at `ago / pressSeconds` and runs the rest. At 1 or beyond, there is no line.
- **The same key on a rebuild** changes nothing.
- **A late run** has no line, glow or haptic, only "✓ Pressed": the relay let go long ago.
- **No run** means no line.

The glow follows the line.

How each surface fills it:

| Surface | `run` | `pressSeconds` |
|---|---|---|
| Dashboard tile and gate page | From the press client, through `gateTileLive` and `GateControls`. While the record shows Pressed: key = the record's `at`, ago = the client's clock now minus `at`, late = a new `late` flag on the record, set only by `_onResult`'s late answer. | `gate.pressSeconds` for a relay, null for a controller (`GateKind.trigger`) |
| People tile | Its own. Key = a counter it raises on each `ok`, ago = 0, late = false. It is one widget with no page over it, so nothing can open mid-press. | 1 (no press length in an invitee's copy) |

The tile and the page read one record on one clock. A page opened during the 3 s therefore picks the line up where the tile has it,
and the two never run two lines.

### The cases

| Case | Line and glow | Tick | Haptic |
|---|---|---|---|
| A tap's or a hold's `ok` | yes, `pressSeconds` | with "Pressed", for the 3 s | once |
| The gate's page opened 0.4 s after `ok` | from 40 % on, the rest of the second | yes | no (it fired at `ok`) |
| A slow frame skips "Pressing…" (tap → Pressed) | yes: the run is new, whatever the frame before | yes | once (from the press, not the frame) |
| A late `ok` after "no answer" | no | yes | no |
| A controller gate's `ok` | no | yes | once |
| Any failure | no | no | no |
| A tap that is ignored (`press` returns null: one already on its way) | no | no | no |
| Animations off | no: its duration is zero | yes, at once | once (not motion) |
| An invitee's `ok` | yes, 1 s | yes | once |

### The haptic: once, from the press

The haptic fires from the press path, not the widget:

- the tile and the page: in `gateControls()`'s two closures (`gate_controls.dart:74–89`), after `press()` returns `pressed` or
  `pressedHold`;
- the People tile: in `_press` (`people_gate_tile.dart:94`), on `PeoplePress.ok`.

Only the surface that was touched runs its closure, so the tile under a pushed page never adds a second one.

### Screen readers

The outcome word is in the chip, so the node that shows the chip carries the live region:

- `GateTileView` gets an `outcome` flag, true when the view comes from a press's result (Pressed, and every failure).
- While `outcome` is true:
  - on the tile, the flag goes on the header's `Semantics` (`gate_tile.dart:108`). The name and the chip are one node there: the
    chip has no semantics of its own;
  - on the page, the large chip gets a node of its own, `Semantics(container: true, liveRegion: …)`, so its word is read
    alone, not with the rest of the hero card.

What is read:

| Moment | Dashboard tile | Gate page |
|---|---|---|
| The tap | nothing new: the chip doesn't change while pressing | the same |
| `ok` | "Gate, Opening" (tap) or "Gate, Pressed" (hold or one tap): the name comes with it, which tells two gates apart | "Opening" or "Pressed" |
| A failure | "Gate, Not pressed", "Gate, Not responding" or "Gate, Can't reach the gate" | the chip's word alone |
| Back to normal after 3 s or 10 s | not read: the flag goes with the outcome | the same |

- **People tile:** its chip gets a node of its own, as on the page, and is a live region while it shows `ok` (Pressed). Its answer
  line, which comes with every failure, is a live region too.
- **One reader at a time:** with the page pushed over the dashboard, the tile is off the screen-reader tree (the page covers it), so
  only one live region is there. A test checks this.
- The button keeps its labels as today. The haptic and the visual tick need no words.

Whether the device actually speaks is checked by hand before release (§6 step 4).

### Where it is in the code

- `GatePressRecord` gets `late` (default false). `GatePressClient` gets `GatePressRun? run(String ieee)`: the record while it shows
  Pressed and its timer hasn't fired, else null.
- `GateTileLive` gets `run` (`gates_providers.dart`); `GateControls` gets `run` (`gate_controls.dart`); `GateTile` gets `run` and
  `pressSeconds` and hands them to its button (`device_tile_panel.dart:140` passes them from `GateControls`). The gate page's hero
  does the same.
- `GateActionButton` becomes a `StatefulWidget` with one `AnimationController`, built as the hold button's is:
  - no duration at first;
  - `duration = SignalMotion.of(context, pressSeconds)` in `didChangeDependencies` and `didUpdateWidget`;
  - the line is drawn only while its value is above 0 and below 1.
  The "Pressed" case draws the colour, the tick, the glow and the line. Its label is one line (`maxLines: 1`, ellipsis). Every
  other case is unchanged.
- `GateTileView.outcome` is set in `gateTileView()`'s `switch (last)` (`gate_tile_view.dart:257–295`). The tile's header
  `Semantics` and the page's chip read it.
- In `people_gate_tile.dart`: the run counter, the haptic in `_press`, and the live regions on the chip and the answer line.

### Tests

- `gate_press_client_test.dart`:
  - `run()` is there for the 3 s of Pressed, after a tap's or a hold's `ok`, and its `ago` grows with the fake clock;
  - none after its timer, and none for a failure;
  - a late answer's run says `late`.
- `gate_tile_test.dart` (the button):
  - a run with ago 0 and 1 s: the line goes 0 → 1 over a 1 s pump and is gone after; "✓ Pressed" and the action colour all
    through;
  - ago 0.4 s: the line starts at 40 %;
  - the same key on a rebuild doesn't restart it; a new key does;
  - late: no line, the tick;
  - `pressSeconds` null (a controller): no line, the tick;
  - animations off: no line, the tick at once;
  - Hebrew: the line grows from the right;
  - "Pressing…" unchanged.
- `gate_page_test.dart`:
  - one `lightImpact` per accepted press, tap and hold (a `SystemChannels.platform` mock), with the page pushed over a mounted
    dashboard tile;
  - none for a failure, a late `ok`, or an ignored tap;
  - the chip's node is a live region on each outcome and not on a plain state; on the tile, the same for its header node;
  - with the page over the tile, there is exactly one live region in the semantics tree.
- `people_gate_tile_test.dart`:
  - `ok` gives the tick, a 1 s line and one haptic;
  - a failure gives no haptic, and its answer line is a live region.
- Height per language: in the half-width dashboard tile (the width `gridColumns()` gives on a 360 dp phone), for all 13 languages at
  text scale 1.0 and 1.3, the tile is as high pressed as not and nothing overflows.
- Goldens: a new `gate_tile_pressed_phone`, the button with the line half way (run 0.5 s ago, pumped once) and with the line done.
  It is rendered on Linux through the throwaway `ci/update-goldens` branch. No existing golden changes (none shows Pressed).
- `motion_test.dart` passes unchanged (the duration goes through `SignalMotion.of`).

## 3. B. The door sensor's battery

### What it looks like

When the gate's door sensor last reported a low battery, the card of rows on the gate's page gets a row at its top (a problem goes
first):

- a battery icon (`Icons.battery_alert`) in the attention colour;
- "Door sensor";
- on its end, the chip "Battery low", and a chevron.

A tap opens the sensor's own device page, which shows its battery. That is the row's one action. Nothing shows otherwise: no
"All good", no row for a gate without a sensor.

### Where its data comes from

- A new query, `DeviceRegistryDao.watchBatteryLow(connectionId)`: the devices whose stored `batteryLow` is true, seen or not.
  `watchBatteryAlerts` won't do, for two reasons:
  - a battery already low at the first reading never shows there;
  - it empties when the sensor's page opens, while the battery is still low.
- The row shows while the gate's `sensor.ieee` is in that set (both sides through `normalizeIeee`). The tap opens the device page
  with the ieee as stored, so that page marks the same record seen and the Devices dot goes. The row stays until a reading above
  20 % clears it.
- No new subscription, no request to any device:
  - the battery watch already records what the app receives;
  - the sensor's topic is followed whenever the gate's tile or page is on screen.
- **How stale it can be:** the flag is the last reading the app heard. After a battery change it clears at the sensor's next report
  that reaches the app. A door sensor reports at every open and close, so that is the next time the gate moves while the dashboard or
  the gate's page is open. Away it is the same, through the relay.
- An invitee has no gate page.

### Tests

- `device_registry_dao_test.dart`: `watchBatteryLow` has a low device whether seen or not; a reading above 20 % takes it out; a first
  reading that is low puts it in.
- `gate_page_test.dart`:
  - the row with the sensor low, seen or not; none when it isn't low, and none on a gate with no sensor;
  - a tap opens the sensor's device page;
  - the row is first in the card.

## 4. C. Opens today

### What it looks like

The History row on the gate's page gets a short chip before its chevron: "5 today". There is no chip when there are none, or when the
app can't be sure of the number.

### What counts

- **A gate with a sensor:** today's openings (`o` entries), whoever or whatever opened it, the remote and the gate's own button
  included.
- **A gate with no sensor:** today's presses that the relay confirmed (`p` with no `w`). A press with no answer or a refused one
  (`x`) doesn't count.
- "5 today" names neither opens nor presses, so the same words fit both. A sensorless step-by-step gate's presses include closes and
  stops, which is only honest because there is no noun. It stays without one in all 13 languages.
- **Today** is from local midnight to now. An entry more than 10 minutes in the future is left out (a hub without NTP writes wrong
  times, `gate_history.dart:5–7`).
- A sensor added or removed during the day switches the rule for that day. That is accepted.

### When it shows: only when the log holds all of today

The hub cuts its log without saying so, by count and, away, by size (§1). Rev 1's "the oldest entry is after midnight, so add '+'"
would wrongly show "3+ today" on a gate's first day.

The only proof that nothing of today was cut is this: **the oldest entry the app has (any gate's) is from before local midnight.**
What arrives is the newest part of the hub's log, unbroken, so everything after that entry is there.

- If the oldest entry is before midnight, the count shows (when it is above 0).
- If not, there is no chip. That covers both a young log and a cut one, and the app can't tell them apart.

The cost: no count on the first day a Home's log exists, and none on a day with more than about 300 entries for the Home's gates.

### Where it is in the code

- A pure function in `gate_history.dart`, beside `gateRows()`:
  `int? gateOpensToday(GateLog log, String ieee, {required bool hasSensor, required DateTime now})`. It returns null when the log
  doesn't reach back to midnight.
- The gate page computes it in its build: `ref.watch(gateLogProvider(connectionId))` and `ref.watch(gateNowProvider)()`. The minute
  timer rebuilds it, so the chip goes within a minute of midnight. `GateHistoryRow` and its provider stay as they are.
- `_HistoryCard` gets `today` (`int?`) and draws the chip before its chevron when it is above 0.

### Tests

- `gate_history_test.dart`:
  - sensor and no sensor;
  - entries just before and just after midnight;
  - a future entry;
  - **a young log** (first entry today): null;
  - **a cut log** (first entry today, a full day of entries cut before it): null;
  - a log that starts yesterday: the count;
  - two gates in one log;
  - a no-answer press and a refusal: not counted;
  - zero.
- `gate_page_test.dart`:
  - the chip "3 today";
  - none for 0 or null;
  - gone after the fake clock passes midnight and the minute timer fires.

## 5. Words

- One new string, `gateHistoryToday`: "{count} today". It has no noun and no ICU plural: there is nothing for the number to agree
  with. The translation note asks for a number and the word for today only.
- B reuses "Door sensor" (`gateSetupSensorTitle`) and "Battery low" (`deviceBatteryLow`); A reuses "Pressed" and "Pressing…".
- The 12 other languages are AI translations; the owner accepts them.

## 6. Order of work and size

1. A, with its tests and golden: about 1.5 evenings.
2. B: about 1 evening.
3. C: about 1 evening.
4. Words in 13 languages. Then emulator screenshots of all three, light and dark, on a phone and a tablet. Then a TalkBack run on the
   emulator: one reading per outcome, none for "Pressing…" or the return. All of this before anything is uploaded.
5. The built work is scored by an independent agent, 9 or more. Then a release with the owner's go: Android first, iOS after
   (VoiceOver checked with the simulator's Accessibility Inspector). The next version code is 168 or more; `fix/demo-home` also
   waits for 168, and whichever goes first takes it.

About 4 evenings in all. There is no new analytics event: these change how a press and a page read, not what anyone does.

## 7. Owner's decisions

The owner said "go with your recommendation", so the recommended answers stand unless the owner says otherwise.

- **D1. Countdown digits beside the line, as in the Shelly app?** Recommended: no. The press lasts one second.
- **D2. The glow:** kept, inside the card's edge (recommended), or none. (Rev 1's D2, "All good" or no row, was settled by the
  review: the row shows only when something is wrong.)
- **D3. A haptic when the relay clicks?** Recommended: yes, once per press, from the press.
- **D4. Opens today on the dashboard tile too?** Recommended: no. The tile keeps one chip, one action and at most one line.

## 8. The review of rev 1 (6/10) and where each point went

| Point | Where |
|---|---|
| A1 the tick never shows on a 3 s press | §2: the tick comes with "Pressed" at `ok`; the line alone runs `pressSeconds` |
| A2 trigger and haptic in the widget, twice with the page over the tile | §2 "The run" (from the record, one clock) and "The haptic" (in the press path); test with the page over a mounted tile |
| A3 late `ok`, skipped "Pressing…" frame | §2 "The cases": late gives the tick only; a skipped frame still gets the line (new key) |
| B1 "All good" can be false | Dropped, with the whole health row (top, "Not in it") |
| B2 "doesn't answer" never fires | Dropped |
| B3 `deviceHealthLine()` is the state line | Dropped; no sheet |
| B4 `deviceHealthProvider` subscribes to `base/#` | Not used: B reads the stored flag, and adds no subscription and no request (§3) |
| C1 false "+" on day one; size trim | §4 "When it shows": a count only when the oldest entry is before midnight; no "+" at all |
| Weak signal as a chip | Dropped |
| `battery_low` with no percent | The chip says "Battery low", no number (`batteryLowIn()` covers both) |
| Reuse `deviceBattery`, `deviceBatteryLow`, "Door sensor" | §5 |
| A dead button | Buttons are out (top, "Not in it"): the hub's daily notice |
| Controller gates | §2: no line (`pressSeconds` null), tick and haptic as usual |
| The line isn't always the real hold | §2: said so; the `signal-2.0.md` sentence softened |
| The relay's line opens the plain device page | Gone with the sheet; B opens the sensor's page, which is meant |
| Overlap with the hero and the gear | Gone: B shows only what no screen of the gate says |
| The count's plumbing | §4: computed in the page's build with `now`; `GateHistoryRow` unchanged |
| Controller built before its context | §2 "Where it is": the hold button's pattern |
| Screen readers | §2 "Screen readers": the chip is the live region, with a table of what is read |
| Tick and tile height per language | §2 tests: 13 languages × 2 text scales |
| Goldens | §2 tests: one new; none existing shows Pressed |
| Effort | §6: about 4 evenings |
| Nit: the glow clips and hides in light mode | §2: 10 dp blur inside the 14 dp edge; an accent only; D2 |
| Nit: the line clipped to the corners, RTL | §2 and its Hebrew test |
| Nit: a sensor changed mid-day | §4: accepted |
| Nit: "5 today" stays without a noun | §4, §5 |
