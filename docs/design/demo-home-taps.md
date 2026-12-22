# The demo home answers taps

Status: plan, rev 4 (scored 9/10), 2026-12-15, and built on `fix/demo-home`. Go for the build: 2026-12-15. Merging
and releasing need their own go.
Rev 1 scored 7/10, rev 2 and rev 3 8/10. What changed is at the end.

## What is wrong

In the demo home every control ends in an error. Seen on an Android 16 emulator with 3.16.2 (the code is the
same on iPhone):

| What a person does | What happens today |
|---|---|
| Taps a lamp or a plug, moves brightness, picks a colour, moves the blinds | "Not connected — change not sent", nothing changes |
| Runs Close all shutters | "Not connected — can't activate the scene" |
| Makes a new scene | Every device says "Reading current state…" and never gets further |
| Puts a scene on the dashboard | The tile takes no taps |
| Opens Settings | "demo.local:1883 · Can't reach your broker" |

About 1 app start in 8 opens in the demo (355 of 2,905 sessions in 30 days, Google's test device left out), so
for many people this is how ZigDash behaves.

## What changes

The demo's devices answer. A lamp switches, dims and changes colour, the plug's power goes to 0 W when it is off,
the blinds open and close, scenes run and can be made. Settings says "Demo". No new screen and no new text: "Demo"
is already in the app in 13 languages.

Each app start begins with the same home again. No device state is saved. (A scene someone makes in the demo is
saved, as it is today.)

## How

The demo stays **not connected**. About 60 places ask `isConnected` before they talk to a hub (the Engine, alerts,
history, hub backup, gates, People); a demo that claimed to be connected would wake all of them. Only sending gets
an answer.

### The manager

`MqttManager` gets an optional **pretend hub**, a function from a command to the messages a hub would send back:

```dart
typedef PretendHub = Iterable<MqttRxMessage> Function(String topic, String payload, DateTime now);
```

- `hasPretendHub`, and `takesCommands`: not disposed, and there is a pretend hub or the broker is connected.
- `publishRaw` with a pretend hub: asks it at once and reads all its answers there (`toList`), so two quick commands
  build on each other, and hands them out **in the next turn of the event loop**, as a socket would. An answer given inside the send would be
  missed by a screen that asks first and listens a moment later: the scene form does exactly that.
- The answers wait in one list with one timer. No answer, no timer. `dispose` cancels it, and nothing is sent or
  answered afterwards: Add device sends its "stop pairing" while it closes, and a scene has pauses between its
  commands. If the pretend hub throws, the command is lost with a line in the log, as a failed publish is today.
- Handing out is the same `_fanOut` a broker's message goes through (the newest value, the saved value dropped, the
  matching subscribers), except that `messages` doesn't hear of it.
- `readyForTap` starts with: a pretend hub → `takesCommands`. The line after it ("never asked to connect") stays.

Without a pretend hub `takesCommands` is `isConnected`, and `publishRaw` and `readyForTap` run the code they run
today. The behaviour hangs on the hub being there, not on "never connected". Only `mqttManagerProvider` passes one,
only for the demo's address. Editing that address makes the app build a new manager, without one.

**One manager per home**, found in the review of the build. `mqttManagerProvider` reads the home in three steps and
then makes its manager. When the home was changed in between, Riverpod started over, but the older build went on and
made one too: it stayed registered, and connected, beside the new one. That was so for every home before this change,
but it takes a change within the few milliseconds of that reading. For the demo it would have meant a registry that
still says "pretends" after its address was edited. The older build now stops before it makes a manager.

**The answers stay off `messages` and `commandsSent`.** The demo sends nothing on either today, and these listeners
rely on it: the last-known store (would save demo values), the rating request (would count the demo as two days of
working use and ask for a Play rating), the battery watch (writes to the device registry), the usage count of
"control" (would mix demo taps with real ones), and the offer to put a device on the home screen. No screen the
demo shows reads either stream.

### The pretend home

**`DemoHub`** (`demo_home.dart`) keeps the demo devices' states in memory, copied from the list at the top of that
file, never the list itself, so a second manager or test starts clean.

| Command | Answer |
|---|---|
| `<device>/set` with JSON, `<device>/set/<property>`, or a plain word (`ON`, `OFF`, `TOGGLE`, `OPEN`, `CLOSE`, `STOP`, in any case) | The device's new state |
| `<device>/get` | Its state as it is (this is what the scene form waits for) |
| Anything with `/bridge/` in it, or under `zigdash/` | Nothing. Pairing and rename stay as they are, and nothing pretends to be the Engine: gates, alerts, history, People and Chat all live under `zigdash/`. (`/bridge/` anywhere, so it holds when someone changes the demo's base topic.) |
| Any other topic | The message itself, as a broker hands it to its listeners, so own MQTT tiles work |

- `<device>` is the device's topic ("Desk lamp") or the one that demo homes made before 2.0 use ("desk_lamp"), for
  commands too: their tiles send to `desk_lamp/set`. Every answer goes out on both.
- Every message carries `demoGeneration`, as the demo's first values do. Without it a tile would look stale
  (dimmed, with an age) after its first tap.

The rules for a new state. A device takes only what its kind can do; a sensor takes nothing:

- **Lamps and the plug:** `state` ON / OFF / TOGGLE. The plug reports 42 W on, 0 W off.
- **Lamps:** `brightness` 1–254 turns the lamp on; 0 turns it off and keeps the last brightness for the next ON.
  An OFF in the same command always wins: the lamp is off, and the other values wait for the next ON. Next to an ON
  or TOGGLE, brightness decides.
- **The colour lamp:** `color_temp` (142–500) sets white mode and drops the colour; `color` sets `color_mode: hs`
  and drops the white. `color` arrives as `{"hex": …}` from the app's buttons, or as the hue and saturation the lamp
  itself reports. It is answered as hue and saturation, not rounded: the hue slider reads only `color.hue`, and a
  colour button lights up only on an exact match. White and black are hue 0 and saturation 0. Neither turns a lamp on
  that is off.
- Hue and saturation hold no brightness, so a colour comes back at its brightest, as from a real lamp. Measured:
  exact for every colour with a channel at `FF`, which is all the hue slider sends and 7 of the 8 colour buttons.
  The green one (`80E890`) comes back as `8DFF9E`, so the lamp turns green and that button doesn't light up. The
  list of colours is the real homes' too and stays.
- **The blinds:** OPEN = 100 %, CLOSE = 0 %, `position` 0–100 with `state` `OPEN` above 0 and `CLOSE` at 0 (that
  spelling: the cover tile's buttons compare with it). With both in one command the position decides. STOP changes
  nothing and is never the state.
- **What a device reports, it takes back:** sent everything settable of an earlier state (as `captureSettableState`
  picks it), a device is in that state again, a lamp that was off too. The scene form itself sends less
  (`initialSceneEdits`): on/off and brightness for lamps, on/off for the plug, the position for the blinds.
- Numbers outside a range go to its nearest end, hue (0–360) and saturation (0–100) too. Numbers as text count on
  `/set/<property>`. With colour and white in one command the colour wins. Anything it can't read changes nothing and
  is answered with the state as it is.

### The four places that ask

- `runControlAction`, its last check, and `requestDeviceStates` (the scene form): `takesCommands` where they asked
  `isConnected`.
- The tile's "controls need a connection" gate: `connectionStatus == connected ||
  registry.hasPretendHub(connectionId)`, with `registry = ref.watch(mqttManagerRegistryProvider)` at the top of the
  tile's build, whatever the status. The registry is the list of live managers the app already keeps in memory. It tells nobody of a change, and doesn't have to: the tile watches
  `connectionStatusProvider`, which goes from "connecting" to "disconnected" when the demo's manager is there.
  **Tried:** watching the manager's own provider instead breaks 7 tests (it opens the database in tests that only
  fake the status); with the registry the tile, dashboard and onboarding tests pass unchanged.
  The gate opens scene tiles and own tiles in the demo. A Schedule tile opens too, and says "Saved — not connected".
- The home's row in Settings: "Demo" in place of the address and the state, also when another home is the current
  one.

## Tests

1. `DemoHub`: each rule above, both topics in and out, every message fresh, `zigdash/` and `bridge/` silent,
   rubbish payloads, and two hubs that don't share state. Colours: all 8 buttons (an exact match for those with a
   channel at `FF`), every step of the hue slider, white and black (hue 0, saturation 0, no NaN in the JSON). And for
   each device that takes commands, on and off, the lamp in white and in colour: take its state, change the device,
   send the state back, get the same state. Once with `captureSettableState` (everything), once with
   `initialSceneEdits` (what the scene form sends, for the values it holds).
2. `MqttManager` with a pretend hub: an answer comes in the next turn and not inside the send, two quick commands
   are answered in order, a late subscriber starts from the newest, `messages` and `commandsSent` stay silent,
   `isConnected` and the status stay as they are, a hub that throws breaks nothing. Still ready for a tap after
   `reconnectNow`, `networkChanged` and `checkConnection` (the app calls these on every manager). After `dispose`:
   `takesCommands` and `readyForTap` say no, an answer on its way is dropped, no timer is left. Without a hub:
   nothing sent, as today (`net_switch_test.dart` and `panel_tile_reliability_test.dart` unchanged).
3. Through the real path (a demo home made by `DemoService`, the real `mqttManagerProvider`):
   - a tap on the lamp's button: the state changes, the tile stays fresh, no error; the last-known store stays
     empty, and neither the rating request nor the usage count hears of it;
   - the plug off: its power tile reads 0 W, and the Devices tab shows it off;
   - Close all shutters, a scene tile, an own toggle tile, and the scene form (a real value in place of "Reading
     current state…");
   - a tile made before 2.0 (`desk_lamp`);
   - the demo's address edited to a real one: no pretend hub, and a scene tile closes; edited while the home was still
     being read: one manager, the new one.
4. The tile gate: open in the demo, closed in a real home that is offline. These go through the real
   `mqttManagerProvider`: a manager given by an override isn't in the registry. Settings: "Demo" for the demo, address
   and state for a real home.
5. On the emulator, before and after, with screenshots: every row of the first table, Add device in the demo (it
   uses `readyForTap` when it closes), taps after leaving the app and coming back and after Wi-Fi off and on, a demo
   home made by 3.16.2 and updated, and a real home against a test broker with the broker stopped (taps must still
   say "Not connected").

**Done 2026-12-15:**

- 1–4 are 44 tests; the whole suite passes (3,935). Seventeen deliberate breaks, such as answers that reach the
  counted streams, a wrong generation, a pretend hub for every home and tiles that don't hear of the home, each made at
  least one of them fail.
- 5 was walked on an Android 16 emulator, with a build of this branch (da439a39) installed over 3.16.2: all of it as
  described, no error message in the demo, and no tile says it isn't responding. A scene tile works after the app was
  closed and started again. A real home with its broker stopped says "Not connected — change not sent".
- A real address typed over the demo's, seen there only after leaving the app and opening it again: the tiles wait for
  a first report, and a tap says "Not connected". The demo's address typed back, without leaving: the tap works. The
  way from demo to real without leaving is held by the form's test alone.
- "One manager per home" came after that walk. Its tests use a small local broker: two live connections without it, one
  with it.
- **To see on the release build, before it goes out:** the demo's address edited to a real one and a tap, without
  leaving the app; and a real home that connects.
- The iPhone has the same code and wasn't tried.

## Left out

- **Rename** in the demo still ends in "Zigbee2MQTT didn't answer" after 5 seconds, and **Add device** still finds
  nothing (opened in 40 of the 355 demo sessions). Both need more of a pretend Zigbee2MQTT; worth a look if the demo
  keeps its share.
- Widgets, Quick Settings and NFC tags for demo devices (they have their own manager, without a pretend hub),
  alerts, History and hub backup.
- Counting taps in the demo. It would need a new field and a line in the privacy policy.

## How we will know

With today's numbers only. A session's first event says whether it opened in the demo, so these can be read for
demo sessions alone, now and 30 days after the release (355 sessions today):

- went on to setup in the same session: 136 (38 %); finished it: 1;
- ran a scene: 4; saved a new scene: 1. Opened the Scenes tab: 44.

People in the demo mostly have no hub yet, so the goal is that the app doesn't look broken, not more finished
setups.

## Risk

The change touches the path of every tap in the app. What limits it: the new code runs only when a pretend hub is
there, and only the demo home gets one. Going back means taking it away from the provider, one line. "One manager per
home" is the one part that runs for every home, and it acts only when a home changes while it is being read.

## What changed in rev 2

From the review of rev 1: answers carry `demoGeneration`; they are handed out in the next turn, not inside the
send; `zigdash/` is silent too; nothing after `dispose`; the older topics are understood in commands, not only
used in answers; the tile's gate keeps watching the connection's state; `CLOSE` and not "closed"; copied states;
what each kind of device takes; and the tests for all of it. Scene runs in the demo stay counted as they are today
(the review asked to leave them out): they can be told apart, and they are the only measure of use there is.

## What changed in rev 3

From the review of rev 2: no command is taken after `dispose`, and its waiting answers are cancelled; what happens to
the green colour button, with numbers; and the tile's gate asks the list of live managers, because watching the
manager itself broke 7 tests when tried. Also: the pretend hub decides first in `readyForTap`, a pretend hub that
throws breaks nothing, colour and white replace each other, and a captured state can be sent back (scenes).

## What changed in rev 4

From the review of rev 3: next to an OFF the other values are kept, not ignored, so a captured state really comes
back; the tests say which of the two captures they mean, because the scene form sends less than a device can take;
white and black have hue 0; the registry is read in every build of a tile; the pretend hub's answers are read inside
the `try`; and how the gate's tests get their manager.
