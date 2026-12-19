# Gate polish: the press you can see, the door sensor's battery, opens today (plan rev 2.3)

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
- The buttons' batteries. The app hears a button only where it takes the whole tree (the Devices tab, a device's page and a few
  others, §1), on a button placed as a tile, or while pairing one. None of these is open as a rule, so a row would go stale. The
  hub already tells the owner about a button under 20 %, once a day (`hub/src/gates.js:1479–1492`).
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

**Rev 2.1** answers the review of rev 2 (8/10); §9 lists its points. The main one: the line now follows the press client's clock, so
the dashboard's tile, whose animations stop under the gate's page, never plays it late after Back.

**Rev 2.2** folds in the small points of the review of rev 2.1, which scored 9/10 with no must-fix (§10).

**Rev 2.3** is the build, after the owner's go on 2026-12-18: §11 lists what changed on the way, and why. The build scored 9/10
with no must-fix; §12 lists its review's points and where they went.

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
  (`gate_press_client.dart:48–61`, `_record` at `:329–357`):
  - Pressed shows for `pressedFor`, 3 s from that moment (`:76`, `:342`);
  - an answer that comes after the 7 s wait replaces "no answer" with a new record at its arrival (`_onResult`, `:299–327`).
- `gateTileLive()` (`gates_providers.dart:259–294`) gives the surfaces only the shown result and the press function; `gateControls()`
  wraps them in its closures (`gate_controls.dart:74–89`). Both are built only there.
- What `ok` means: the hub saw the relay report the press. That is its ON, or an OFF before the hub's own OFF went out (`gates.js:1319–1326`).
- The relay then ends the press itself after `Gate.pressSeconds` (0.5–3 s, default 1, `gate.dart:103–107, 171`; the setup writes it
  as inching, `gate_setup.dart:11–19`, from `existing?.pressSeconds ?? 1`, `gate_setup_entry.dart:115, 375`; nothing in the app
  sets another value).
- A controller (`GateKind.trigger`, `gate.dart:48`) has no inching: `pressSeconds` means nothing there.
- The People tile has no press record. It keeps its own `_pressing` and `_answer` and a 3 s timer after `ok`
  (`people_gate_tile.dart:23, 94–117`). An invitee's copy of a gate has no press length (`people_homes.dart:31–45`). Its answer line
  is empty on `ok` and on `offline`, where only the chip changes, to Can't reach the gate (`:42, 123`). It says why on every other
  failure (`:31–43`).
- Motion and feedback today:
  - the only animation is the hold button's 1 s fill. Its controller has no duration until `didChangeDependencies` sets
    `SignalMotion.of(context, …)` (`gate_tile.dart:350–366`);
  - no haptics on the gate path (the other controls: `panels/widgets/control_action.dart:43, 99`);
  - no live region on a gate (the app uses `Semantics(liveRegion: true)` elsewhere, e.g. `gate_setup_screen.dart:727`).
- A press from a shortcut (Quick Settings, the home-screen widget) goes through a press client of its own
  (`shortcuts/shortcut_gates.dart:123`). The app's tile shows nothing of it, today or after this plan.
- No golden shows a pressed gate: `test/goldens/gate_tile_golden_test.dart` draws Press and the hold only.

### The page

- `gate_page.dart` draws, in order:
  - a hero card (`:512–579`): the fence, the large chip (`:554`), "Last seen 3 h ago" while the sensor is silent, and the button;
  - a card of rows (Gate alerts, Press with one tap, People);
  - the History card (`_HistoryCard`, `:651–700`) with its newest row.
- A minute timer rebuilds the page (`:69–85`); times come from `gateNowProvider`.
- The page is a route of its own (`core/router/app_router.dart:403`):
  - a tile pushes it over the dashboard (`device_tile_panel.dart:150`), with the home shell under it;
  - a gate notice's tap pushes it too (`shortcuts/shortcut_app_bridge.dart:38–47`), where the shell may not be under it.
- Under a pushed page the dashboard's tickers are muted (Flutter turns `TickerMode` off for covered routes). An animation started
  there doesn't move until the page goes, and then starts from where it was.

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
  - a button's topic only where the app takes the whole tree, `base/#`, and while pairing it (`gate_buttons_screen.dart:79–92`).
    The whole tree is taken by the Devices tab, a device's page (`devices/screens/device_page.dart:196`), the help bubble
    (`support/help_bubble.dart:313`), scene capture (`devices_providers.dart:239`) and the wall display
    (`dashboards/wall_sensors.dart:21`). A button placed as a dashboard tile is followed through its tile
    (`panels/providers/panel_value_provider.dart:107`). None of these is open as a rule.

### History

- The hub's retained log `zigdash/gate/log`, `{v, at, e}`:
  - at most 300 entries for all the Home's gates (`gates.js:66, 1770–1775`), in the order written, newest last, in hub ms;
  - its copy also drops its oldest entries while too big to seal for the relay (`gateLogCopy`, `gates.js:1781–1790`);
  - nothing in it says it was cut, and `GateLog.decode` keeps only the entries (`gate_history.dart:94–112`);
  - what arrives is always the newest part of the hub's log, in the order written. There is one gap it can have: after a power
    cut the hub's file can be up to a minute behind, and the hub takes back from the broker's copy what it can
    (`gates.js:1836–1844`).
- `gateRows()` (`gate_history.dart:239–305`) folds a press into the Opened row it caused. Nothing counts.
- The History card's provider (`gate_page_rows.dart:156–174`) gives only the newest row (`GateHistoryRow`, `:108–129`).

## 2. A. The press you can see

### What it looks like

The button keeps its place and its 56 dp, so no tile or row moves.

1. **Tap** (or the hold completes): "Pressing…", as today. A disabled grey button, still. No spinner: nothing loops.
2. **The hub's `ok` arrives.** At that moment:
   - the button turns the action colour (`roles.active`) at once, with a tick before the label: "✓ Pressed". The button stays
     disabled; the colours are its disabled colours (`disabledBackgroundColor`, `disabledForegroundColor: roles.onActive`). A
     disabled button doesn't fade its fill, and a fill that changes with the click is the point. Only the label's colour follows,
     in the style's `animationDuration`, set to `SignalMotion.of(context, SignalMotion.stateChange)` (200 ms; none with animations
     off);
   - a soft glow in the action colour comes on behind it. It is a shadow at 40 % with a 10 dp blur, so it stays inside both cards'
     14 dp edge and nothing clips it. It shows little in light mode: it is an accent, and the colour and the line carry the meaning;
   - a 3 dp line in `roles.onActive` at 60 % runs along the button's bottom edge, inside its rounded corners. It goes from the start
     side to the end side (right to left in Hebrew) in `pressSeconds`: as long as the relay holds;
   - a light haptic (`HapticFeedback.lightImpact`). A gate's haptic waits for the hub's answer, as only that says the relay clicked.
3. **The line reaches the end.** The line and the glow fade out in `SignalMotion.of(context, SignalMotion.standard)`: the line
   with an `AnimatedOpacity`, the glow by its shadow's own colour (§11). The button stays "✓ Pressed" for the rest of the 3 s. A
   line set from the clock at or past its end (Back after the hold is over) isn't drawn and doesn't fade: nothing of it shows.
4. **After 3 s**, as today, the button goes back to its normal self.

There are no countdown digits: a press is one second, and "00:00:01" for one second is noise. The line is the countdown (D1). The
Shelly rocker's slide has no place on a button that stays a button: the change of colour stands in for it.

The line shows the press's length counted from the hub's answer. It is not a measurement of the relay:

- an answer from away comes a little after the relay clicked;
- the hub can answer on the relay's OFF when it missed the ON (`gates.js:1326`);
- an invitee's line is always 1 s.

`signal-2.0.md` §6 gets one line: "A gate's press shows its length as a one-shot line on its button (gate-polish.md): the press's
time, not a Material duration; with animations off it isn't drawn."

### The run: one input, filled by each surface

`GateActionButton` gets two new parameters:

- `run`: the press being shown, or null. It is `({Duration at, Duration Function() now, bool late})`: when the hub's answer was
  recorded, the clock it was recorded on, and whether it came late;
- `pressSeconds`: the line's length, or null for no line.

The button reads them as follows:

- **A run with a new `at`** sets the line to `(now() − at) / pressSeconds` and runs the rest. At 1 or beyond, there is no line. The
  division is by the press's length (`pressSeconds` as a `Duration`, at least 0.5 s), never by the controller's duration, which is
  zero with animations off.
- **Whenever its tickers come back** (`TickerMode.of(context)` turning on, as when the page over the dashboard goes), the button
  sets the line from the clock again. So the line is always where the clock says, never behind it.
- **The same `at` on a rebuild** changes nothing.
- **A late run** has no line, glow or haptic, only "✓ Pressed": the relay let go long ago.
- **No run** means no line.

The glow follows the line.

How each surface fills it:

| Surface | `run` | `pressSeconds` |
|---|---|---|
| Dashboard tile and gate page | From the press client, through `gateTileLive` and `GateControls`, while the record shows Pressed. at = the record's `at`; now = the client's clock (a new getter); late = a new `late` flag on the record, set only by `_onResult`'s late answer. | `gate.pressSeconds` for a relay, null for a controller (`GateKind.trigger`) |
| People tile | Its own. at = its own stopwatch's time at `ok`; now = that stopwatch; late = false. It is one widget with no page over it. | 1 (no press length in an invitee's copy) |

The tile and the page read one record on one clock:

- a page opened during the 3 s picks the line up where the tile has it;
- back from the page, the tile's line is where the clock says, or gone.

So the two never run two lines, and neither runs late.

### The cases

| Case | Line and glow | Tick | Haptic |
|---|---|---|---|
| A tap's or a hold's `ok` | yes, `pressSeconds` | with "Pressed", for the 3 s | once |
| The gate's page opened 0.4 s after `ok` | from 40 % on, the rest of the second | yes | no (it fired at `ok`) |
| Back to the dashboard 0.4 s after a press on the page | the tile's line from where the clock is then, never from the start | yes | no (it fired on the page) |
| Back to the dashboard 1.5 s after a press on the page | no: the hold is over | yes, for the rest of the 3 s | no |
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

- `GateTileView` gets an `outcome` flag. It is true when the view comes from a press's result that goes by itself: Pressed (3 s) and
  the failures shown for 10 s. These are Not pressed, Not responding, and Can't reach the gate after a lost connection.
  - "Engine stopped" and "settings missing" stay until the hub changes, so they don't carry it: a live region there would be read
    again each time it came back on screen. Their chip says Can't reach the gate and the button goes (`_cantReach`,
    `gate_tile_view.dart:179–180`).
  - `outcome` is part of `GateTileView`'s `==` and `hashCode` (`:163–172`).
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

- **People tile:** its chip gets a node of its own, as on the page. It is a live region while it shows `ok` (Pressed) or `offline`
  (Can't reach the gate). Its answer line, which comes with every other failure, is a live region too. Both last 10 s after the
  answer: a failure's line stays until the next press, and a live region left on would be read again each time it came back on
  screen.
- **Coming back on screen:** a live node that comes back into the tree within its 3 s or 10 s may be read again (Back from the page,
  a scroll). That is accepted: it is the gate's state at that moment.
  - On the emulator, Back 1 s after a press on the page read the tile's "Front gate, Opening" again, then "Home". Then TalkBack put
    its focus back on the tile's button and read it twice, "Pressed, Button, disabled": once for the app's focus and once for the
    window. That is TalkBack's own return to where the user was. There was no reading from the live version to compare.
- **One reader at a time:** with the page pushed over the dashboard, the tile is off the screen-reader tree (the page covers it), so
  only one live region is there. A test checks this.
- The button keeps its labels as today. The haptic and the visual tick need no words.
- **The button keeps one node through a press.** `GateActionButton` puts a `MergeSemantics` around its button in every state that
  has one. A press swaps the widgets under it: the tap's button, Pressing… and Pressed with their line, the hold's button, and
  back. The screen reader still gets the same node, so its focus stays on the button.
  - Without the `MergeSemantics`, TalkBack lost the node at the press and moved its focus to the gate's name, then read the outcome
    a second time. Its double tap then opened the gate's page instead of pressing. This was found on the emulator on 2026-12-19.
  - The live version keeps the focus on a tap ("Open gate" stays one button there). Its one tap and its hold lose the focus too,
    and the fix covers them as well.
  - On the gate's page the button is also keyed. The "Last seen" line above it and the warning under it come and go with the
    sensor, and an unkeyed button between them was built anew.
  - The People tile's button was keyed before this work. Nothing above it comes and goes (its answer line comes under it), so no
    test can fail without that key: it stays as a guard.

Whether the device actually speaks was checked by hand before release (§6 step 4). The readings are in §11.

### Where it is in the code

- `GatePressRecord` gets `late` (default false). `GatePressClient` gets two things:
  - `GatePressRun? run(String ieee)`: the record while it shows Pressed and its timer hasn't fired, else null;
  - its clock as a getter, `Duration now()`.
- The clock comes from a new `gateClockProvider` (`Duration Function()`, a `Stopwatch` by default):
  - `gatePressClientProvider` passes it as the client's `elapsed` (today it passes none, `gates_providers.dart:126–130`);
  - the People tile reads the same provider for its run;
  - tests override it with one that follows the test binding's clock, so `pump` moves it.
- `gateControls()`'s tap closure starts awaiting `press()`, as the hold's does, for the haptic. Today it is
  `unawaited(press(hold: false))` (`gate_controls.dart:78`).
- `GateTileLive` gets `run` (`gates_providers.dart`); `GateControls` gets `run` (`gate_controls.dart`); `GateTile` gets `run` and
  `pressSeconds` and hands them to its button (`device_tile_panel.dart:140` passes them from `GateControls`). The gate page's hero
  does the same.
- `GateActionButton` becomes a `StatefulWidget` with one `AnimationController`, built as the hold button's is:
  - no duration at first;
  - `duration = SignalMotion.of(context, pressSeconds)` in `didChangeDependencies` and `didUpdateWidget`;
  - `TickerMode.of(context)` read in `didChangeDependencies`: when it turns on, the line is set again from the clock;
  - the line is drawn only while its value is above 0 and below 1.
  The "Pressed" case is a disabled `FilledButton` with `disabledBackgroundColor: roles.active`,
  `disabledForegroundColor: roles.onActive` and the `animationDuration` above. It draws the tick, the glow and the line. Its label is
  one line, drawn a little smaller where a language's word doesn't fit (§11). Every other case is unchanged. Every case with a
  button is built inside one `MergeSemantics` (Screen readers, above).
- `GateTileView.outcome` is set in `gateTileView()`'s `switch (last)` (`gate_tile_view.dart:257–295`). The tile's header
  `Semantics` and the page's chip read it.
- In `people_gate_tile.dart`: the run from `gateClockProvider`, the haptic in `_press`, and the live regions on the chip and the
  answer line. These last 10 s after each answer: a timer beside `_pressedTimer`, as on the tile. The answer line itself stays as
  today.

### Tests

- `gate_press_client_test.dart`:
  - `run()` is there for the 3 s of Pressed, after a tap's or a hold's `ok`, and `now() − at` grows with the fake clock;
  - none after its timer, and none for a failure;
  - a late answer's run says `late`.
- `gate_tile_view_test.dart`: its equality expectations take `outcome` (e.g. `:232`, `:239`); `outcome` is true for each timed
  result and false for the rest, Engine stopped and settings missing included.
- `gate_tile_test.dart` (the button):
  - a run just recorded, 1 s: the line goes 0 → 1 over a 1 s pump and is gone after; "✓ Pressed" and the action colour all
    through;
  - a run 0.4 s old: the line starts at 40 %;
  - the same `at` on a rebuild doesn't restart it; a new `at` does;
  - tickers off and on again (a `TickerMode` around it): the line jumps to where the clock is; off for longer than the press, no
    line;
  - late: no line, the tick;
  - `pressSeconds` null (a controller): no line, the tick;
  - animations off: no line, the tick at once;
  - Hebrew: the line grows from the right;
  - "Pressing…" unchanged.
- `gate_page_test.dart`:
  - one `lightImpact` per accepted press, tap and hold (a `SystemChannels.platform` mock), with the page pushed over a mounted
    dashboard tile;
  - a press on the page over a mounted tile, then Back: at 1.5 s, no line and no glow on the tile, nor a fade of them; at 0.4 s, the
    tile's line is past 40 % and gone 1 s after `ok`. These need a harness with a real pushed route and `gateClockProvider`
    overridden. Today's harness puts the tile and the page side by side in a `Column` (`gate_page_test.dart:270–287`);
  - none for a failure, a late `ok`, or an ignored tap;
  - the chip's node is a live region on each outcome and not on a plain state; on the tile, the same for its header node;
  - with the page over the tile, there is exactly one live region in the semantics tree.
- `people_gate_tile_test.dart`:
  - `ok` gives the tick, a 1 s line and one haptic;
  - a failure gives no haptic, and its answer line is a live region;
  - `offline`: the chip is a live region;
  - the live flags go 10 s after an answer, while a failure's line stays.
- Height per language: in the half-width dashboard tile (the width `gridColumns()` gives on a 360 dp phone), for all 13 languages at
  text scale 1.0 and 1.3, the button is 56 dp high in every state and nothing overflows.
- Goldens: a new `gate_tile_pressed_phone`, the button with the line half way (run 0.5 s ago, pumped once) and with the line done.
  It is rendered on Linux through the throwaway `ci/update-goldens` branch. No existing golden changes (none shows Pressed).
- `motion_test.dart` passes unchanged (the duration goes through `SignalMotion.of`).

## 3. B. The door sensor's battery

### What it looks like

When the gate's door sensor last reported a low battery, the card of rows on the gate's page gets a row at its top (a problem goes
first):

- a battery icon (`Icons.battery_alert`) in the attention role's text colour, `roles.onAttention` (§11);
- "Door sensor";
- the chip "Battery low" at the end of the title's line, or under the title when the two don't fit (§11), and a chevron.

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
- The gate page also watches `batteryWatchProvider` itself (with `homeBaseTopicProvider` for its base). A page opened from a gate
  notice, with no home shell under it, still keeps the flag. It is the same provider, so there is one instance when the shell has it
  too.
- **How stale it can be:** the flag is the last reading the app heard. After a battery change it clears at the sensor's next battery
  report that reaches the app.
  - Zigbee2MQTT repeats the battery value it last had in every message, until the sensor reports a new one. For a door sensor that
    can take hours, so the row may stay that long after a new battery.
  - It goes the first time the app hears the new value: while the dashboard or the gate's page is open, at home or away (through the
    relay).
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

The History row on the gate's page gets a short chip on its title's line: "5 today" (§11). There is no chip when there are none, or
when the app can't be sure of the number.

### What counts

- **A gate with a sensor:** today's openings (`o` entries), whoever or whatever opened it, the remote and the gate's own button
  included.
- **A gate with no sensor:** today's presses that the relay confirmed (`p` with no `w`). A press with no answer or a refused one
  (`x`) doesn't count.
- "5 today" names neither opens nor presses, so the same words fit both. A sensorless step-by-step gate's presses include closes and
  stops, which is only honest because there is no noun. It stays without one in all 13 languages.
- **Today** is from local midnight to now. An entry more than 10 minutes in the future is left out (a hub without NTP writes wrong
  times, `gate_history.dart:5–7`). A hub that had no clock for part of the day wrote those entries with impossible times. They don't
  count, so that day counts less.
- A sensor added or removed during the day switches the rule for that day. That is accepted.

### When it shows: only when the log holds all of today

The hub cuts its log without saying so, by count and, away, by size (§1). Rev 1's "the oldest entry is after midnight, so add '+'"
would wrongly show "3+ today" on a gate's first day.

The only proof that nothing of today was cut is this: **the log's first entry as written (any gate's, not the one with the smallest
time) is from before local midnight.** The hub trims only from the front (`gates.js:1770–1775, 1785–1786`), so what arrives is the
newest part of its log in the order written, and everything written after that entry is there.

- If the first entry is before midnight, the count shows (when it is above 0).
- If not, there is no chip. That covers both a young log and a cut one, and the app can't tell them apart.
- A first entry with an impossible time proves nothing either: before 2026 (the year gates came in), or more than 10 minutes in the
  future. That is a hub that had no clock yet. There is no chip then either.
- One gap no rule can see: a power cut can lose up to the last minute before it, when the broker's copy went with it (§1). The count
  then misses what was in that minute.

The cost: no count on the first day a Home's log exists, and none on a day with more than about 300 entries for the Home's gates.

### Where it is in the code

- A pure function in `gate_history.dart`, beside `gateRows()`:
  `int? gateOpensToday(GateLog log, String ieee, {required bool hasSensor, required DateTime now})`. It returns null when the log
  doesn't reach back to midnight.
- The gate page computes it in its build: `ref.watch(gateLogProvider(connectionId))` and `ref.watch(gateNowProvider)()`. The minute
  timer rebuilds it, so the chip goes within a minute of midnight. `GateHistoryRow` and its provider stay as they are.
- `_HistoryCard` (now `GateHistoryCard`) gets `today` (`int?`) and draws the chip when it is above 0.

### Tests

- `gate_history_test.dart`:
  - sensor and no sensor;
  - entries just before and just after midnight;
  - a future entry;
  - **a young log** (first entry today): null;
  - **a cut log** (first entry today, a full day of entries cut before it): null;
  - **a first entry with an impossible time** (1970, or tomorrow): null;
  - entries out of order in time but in the order written: the first as written decides;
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

1. A, with its tests and golden: about 3 evenings. It covers:
   - the run through the client, `GateTileLive`, `GateControls` and `GateTile`, and `gateClockProvider`;
   - the stateful button with the resync from the clock;
   - the haptic on three surfaces, and live regions with their timers;
   - a new test harness with a pushed route, the 13-language height test and a golden on Linux.
2. B: about 1 evening.
3. C: about 1 evening.
4. Words in 13 languages. Then emulator screenshots of all three, light and dark, on a phone and a tablet. Then a TalkBack run on the
   emulator: one reading per outcome, none for "Pressing…" or the return, and what is read on Back from the page and on a scroll
   within the 3 s. All of this before anything is uploaded. Two parts didn't run, for the reasons in §11: the scroll, and the
   People tile on a device. §2 accepts either reading of the scroll, and tests cover the People tile's node. The owner hears of
   both before saying yes to the release.
5. The built work is scored by an independent agent, 9 or more. Then a release with the owner's go: Android first, iOS after
   (VoiceOver checked with the simulator's Accessibility Inspector). This release takes version code 168 (3.18.0): the owner's
   go was for the next Android release, and the owner parked `fix/demo-home`, which moves to 169 or more.

About 5.5 evenings in all. There is no new analytics event: these change how a press and a page read, not what anyone does.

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
| Effort | §6: about 5.5 evenings (A grew to about 3 in rev 2.1–2.2) |
| Nit: the glow clips and hides in light mode | §2: 10 dp blur inside the 14 dp edge; an accent only; D2 |
| Nit: the line clipped to the corners, RTL | §2 and its Hebrew test |
| Nit: a sensor changed mid-day | §4: accepted |
| Nit: "5 today" stays without a noun | §4, §5 |

## 9. The review of rev 2 (8/10) and where each point went

| Point | Where |
|---|---|
| Must-fix: the tile, muted under the page, plays the line late after Back | §1 (tickers under a pushed page); §2 "The run": the run carries `at` and the clock, and the button sets the line again when its tickers come back; two rows in "The cases"; tests for Back at 0.4 s and 1.5 s and for tickers off and on |
| People tile, `offline` has no answer line | §1; §2 "Screen readers": the chip is live on `offline` too; a test |
| `outcome` on results that never expire | §2 "Screen readers": only the results that go by themselves; Engine stopped and settings missing don't carry it |
| `outcome` in `==` and `hashCode` | §2 "Screen readers" |
| §4: "oldest" as written, impossible times, the power-cut gap | §4 "When it shows" and "What counts"; two tests |
| §3: "clears at the next open or close" | §3 "How stale it can be": at the sensor's next battery report, which can take hours |
| §3: the watch runs only under the shell; a notice opens the page too | §1; §3: the page watches `batteryWatchProvider` itself |
| Height test compares different chips | §2 tests: the button is 56 dp in every state |
| The slide-up dropped without a word | §2 "What it looks like": one sentence |
| Nit: wrong line numbers (`gate_page_rows.dart`, `_HistoryCard`, `_record`) | §1, corrected |
| Nit: "always passes 1" | §1: `existing?.pressSeconds ?? 1`, and nothing sets another |
| Nit: who takes `base/#` | §1: the full list; buttons stay out |
| Nit: disabled colours and the button's own fade | §2: `disabledBackgroundColor`, `disabledForegroundColor`, `animationDuration` through `SignalMotion.of` |
| Nit: a press from a shortcut | §1: its own press client; the tile shows nothing of it |
| D2: keep the glow, following the corrected line | §2: "The glow follows the line"; §7 D2 |

## 10. The review of rev 2.1 (9/10, no must-fix) and where each point went

| Point | Where |
|---|---|
| A disabled button doesn't fade its fill | §2 step 2: the fill changes at once; only the label's colour follows |
| The page tests can't move the press client's clock | §2 "Where it is": `gateClockProvider`; §2 tests: the harness with a pushed route |
| People tile: live regions that never go | §2 "Screen readers" and "Where it is": 10 s after each answer; a test |
| Back at 1.5 s must not fade a glow | §2 step 3; the 1.5 s test asserts no glow and no fade |
| `outcome` changes `gate_tile_view_test.dart` | §2 tests |
| Nit: the tap closure must await the press | §2 "Where it is" |
| Nit: the fade's own mechanism | §2 step 3: an `AnimatedOpacity` through `SignalMotion.of` |
| Nit: `pressSeconds` as a `Duration`, no division by zero | §2 "The run" |
| Nit: a button as a dashboard tile is followed | §1 |
| Nit: `unreachable` rarely reaches the chip as an outcome | No change: harmless |

## 11. Built (rev 2.3): what changed on the way

| Plan | Built, and why |
|---|---|
| §2: the Pressed label on one line, `maxLines: 1` with an ellipsis | With the app's own fonts, "✓ Pressed" was cut in 8 of the 13 languages in a half-width tile at text size 1.0. German "Wird gedrückt…" at text size 1.3 already made the button 78 dp high before this work. Both labels now sit in a `FittedBox` that only scales down, with 12 dp at the sides instead of 24. `gate_press_fit_test.dart` loads the app's fonts and checks all 13 languages at 1.0, 1.3 and 2.0: 56 dp in every state, one line, nothing cut. A label is never drawn below 95 % of its size at normal text: at 1.3, French "Appui en cours…" is drawn at 76 % of its larger size, about as large as at 1.0. At 2.0 the dashboard has one column, and every label is drawn at its full size. |
| §2 step 3: the glow fades with an `AnimatedOpacity` | The line does. The glow fades by its shadow's own alpha, 0.4 → 0, in the same 300 ms. On the emulator (Impeller) the fade logged a validation error about once a press: "Contents::SetInheritedOpacity should never be called when Contents::CanAcceptOpacity returns false". Impeller's code shows why: its blurred-shadow contents take no inherited opacity, so the glow would keep its full strength through the fade and then vanish. None in 14 presses after the change. `signal-2.0.md` §6 gets the rule. |
| D2: the glow at 40 % with a 10 dp blur | As planned. On the emulator it shows little in light mode and clearly in dark mode, as §2 expected. Widget tests can't show it: their renderer draws no blur. |
| §3: the battery icon "in the attention colour" | `roles.onAttention`, the attention role's text colour: `roles.attention` is a pale fill and would hardly show as an icon. The "Battery low" chip is that fill with that text colour. |
| §3, §4: "Battery low" and "5 today" at the end of their rows, before the chevron | Beside the title when the two fit, else under it (a `Wrap`). At the row's end the chips squeezed the title, and words broke in the middle: Dutch "Deursensor" even at text size 1.0, eight of the 13 languages at 1.3, and all of them at 2.0. `gate_page_rows_fit_test.dart` checks all 13 languages at 1.0, 1.3 and 2.0 on a 360 dp phone, with "12 today": no word broken. For it, the two rows are public, `GateBatteryRow` and `GateHistoryCard`, marked `@visibleForTesting`. Left as it was: at 2.0 a long refusal in Portuguese ("pressionamentos") breaks in the History preview, chip or not. |
| §2: the People tile's live regions for 10 s after an answer | Also off while a new press is on its way, so "Pressing…" never brings the last answer back to be read. |
| Tests | The gate page now watches the battery watch, which writes to the database. The page tests run on an in-memory database with the Home's connection row (foreign keys are on). |
| §6 step 4: screenshots and TalkBack | Done on 2026-12-19 on new phone and tablet emulators (Android 16), against a stand-in hub: the real Zigbee2MQTT 2.13.0 test harness and this branch's Engine, with a made-up relay and door sensor. Screenshots of all three, light and dark, on both. TalkBack 16, driven by raw touches, with its speech log: each outcome is read once, nothing for Pressing… or the return, and the focus stays on the button. That held on the tile for Open gate (ok, busy, not pressed, hub silent), one tap (ok, not pressed) and the hold, and on the page for Open gate (ok, not pressed), one tap and the hold. Back after a press: §2 "Coming back on screen". Not run: a scroll within the 3 s, since the stand-in's dashboard has two tiles and doesn't scroll, and the People tile, which needs an invite (a test covers its node). |
| §2 Screen readers: the button's node | Added after the first TalkBack run. A press swapped the button's screen-reader node, so TalkBack moved its focus to the gate's name, read the outcome a second time, and its double tap opened the page. The live version (3.17.0) loses the focus the same way on one tap and the hold, but not on Open gate. `GateActionButton` now has one `MergeSemantics` around every state with a button, and the page's button has a key (§13). |
| §2: the golden `gate_tile_pressed_phone` | Both images are made. CI rendered the Linux one on a throwaway `ci/update-goldens` branch, which was deleted after. |

## 12. The review of the build (9/10, no must-fix) and where each point went

| Point | Where |
|---|---|
| A hold's click is untested | `gate_page_test.dart`: "a hold press: one click, the tick and the line" |
| `pressSeconds` through `gateControls` is untested | "a gate or garage controller: one click and the tick, no line and no glow" and "the line runs the gate's own press length (2 s)" |
| The page's chip as a live region is tested only for an ok | "the page's chip is a live region for a refusal, and not while nothing happened" |
| The People tile's "not while pressing" (§11) is untested | `people_gate_tile_test.dart`: "a new press after a failure: while it is on its way, the last answer's line stays but isn't read again" |
| B with the flag seen, and C on a gate with no sensor, only below the page | "seen on the sensor's page while still low: the row stays"; "a gate with no sensor: the presses the relay confirmed, not one with no answer nor a refusal" |
| (Would they fail if the code were wrong?) | Each of the seven checks fails when the code it covers is broken on purpose |
| Nit: the button's label at text size 2.0 | `gate_press_fit_test.dart` runs 2.0 too, and checks that the label is drawn at its full size in all 13 languages (one column there) |
| Nit: a 3 s press length ends its line as Pressed ends, so it doesn't fade | Left: nothing sets more than 1 s |
| Nit: the page's chip is a node of its own, one more stop for a screen reader | As §2 "Screen readers" meant; part of the TalkBack run |
| Nit: the click comes even when the user left before the answer | Left: it answers the press that was touched |
| Nit: back from the background during a line, it jumps to its end and fades | Left: harmless |
| Nit: Portuguese at 2.0 in the History preview | §11: as it was before this work |

## 13. The review of the screen-reader fix (9/10, no must-fix) and where each point went

| Point | Where |
|---|---|
| The page's button was built anew when "Last seen" and the warning came or went with the sensor, and TalkBack lost its focus | The button is keyed, `gate-page-press`. `gate_page_test.dart`: "a sensor that goes silent and is heard again…", which fails without the key |
| No node test on the page or on the People tile | `gate_page_test.dart`: the hold and one tap through a press. `people_gate_tile_test.dart`: "the button keeps one screen-reader node…". Each fails without the `MergeSemantics` |
| The fix's commit named one tap and the hold on the page, which the readings didn't have | Run on the emulator with the key: "Pressed" read once for each, the focus stays (§11) |
| Back after a press on the page had no reading to compare | §2 "Coming back on screen" says what is read and why |
| The plan still said the run was to come, "every state" counted none, and the scroll wasn't recorded | §2, "Where it is in the code" and §11 corrected; the scroll is recorded as not run |
| The enabled states' role and actions were untested | `gate_tile_test.dart`: "the one node still presses…" checks the role, the enabled state and the action of every state |

## 14. The second review (9/10 at `cab93fbe`, no must-fix) and where each point went

After it, only two tests, a comment and plan text changed, so it was not scored again.

| Point | Where |
|---|---|
| In §2, "Without it" read as the page's key | §2 says "Without the `MergeSemantics`", and the key's bullets come after it |
| Step 4 still asked for a scroll within the 3 s, and the People tile didn't run on a device | Step 4 says what ran and what didn't, §11 says why, and the owner is told with the release question |
| No test fails without the People tile's `people-press` key | §2: nothing above that button comes and goes, so the key stays as a guard, with no test |
| The button's comment said "every state", and `none` has no button | `gate_tile.dart`: "every state with a button" |
| No page test for Open gate through a press | `gate_page_test.dart`: "a sensor: Open gate, Pressing…, Pressed and Open gate". It fails without the `MergeSemantics` |
| The tile's node tests pump `GateTile` alone, not through the dashboard's panel | `gate_page_test.dart`: "the dashboard's tile, through its panel…", with the real `PanelTile`. It fails without the `MergeSemantics` |
| Version code 168 for this release and 169 or more for `fix/demo-home`: the owner's choice? | §6 step 5: the owner's go was for the next Android release, and the owner parked `fix/demo-home` |
