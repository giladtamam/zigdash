# The demo home answers taps

Status: plan, rev 2, 2026-12-15. Go for the build: 2026-12-15. Merging and releasing need their own go.
Rev 1 scored 7/10. What changed is at the end.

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

- `hasPretendHub`, and `takesCommands`: there is a pretend hub, or the broker is connected.
- `publishRaw` with a pretend hub: asks it at once (so two quick commands build on each other) and hands its
  answers out **in the next turn of the event loop**, as a socket would. An answer given inside the send would be
  missed by a screen that asks first and listens a moment later: the scene form does exactly that.
- Handing out means: the newest-value list and the matching subscribers. Nothing else (see below). Nothing after
  `dispose`: Add device sends its "stop pairing" while it closes, and a scene has pauses between its commands.
- `readyForTap`: where it returned `isConnected` for a manager never asked to connect, it returns `takesCommands`.

Without a pretend hub `takesCommands` is `isConnected`, and `publishRaw` and `readyForTap` run the code they run
today. The behaviour hangs on the hub being there, not on "never connected". Only `mqttManagerProvider` passes one,
only for the demo's address. Editing that address makes the app build a new manager, without one.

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
| Anything under `<base>/bridge/` or `zigdash/` | Nothing. Pairing and rename stay as they are, and nothing pretends to be the Engine: gates, alerts, history, People and Chat all live under `zigdash/` |
| Any other topic | The message itself, as a broker hands it to its listeners, so own MQTT tiles work |

- `<device>` is the device's topic ("Desk lamp") or the one that demo homes made before 2.0 use ("desk_lamp"), for
  commands too: their tiles send to `desk_lamp/set`. Every answer goes out on both.
- Every message carries `demoGeneration`, as the demo's first values do. Without it a tile would look stale
  (dimmed, with an age) after its first tap.

The rules for a new state. A device takes only what its kind can do; a sensor takes nothing:

- **Lamps and the plug:** `state` ON / OFF / TOGGLE. The plug reports 42 W on, 0 W off.
- **Lamps:** `brightness` 1–254 turns the lamp on; 0 turns it off and keeps the last brightness for the next ON.
  An OFF in the same command wins and the rest of it is ignored; next to an ON, brightness decides.
- **The colour lamp:** `color_temp` (142–500) sets white mode and drops the colour. `color` arrives as
  `{"hex": …}` from the app's buttons and is answered as hue and saturation (not rounded) with `color_mode: hs`:
  the hue slider reads only `color.hue`, and the chosen colour button lights up only on an exact match. Neither
  turns a lamp on that is off.
- **The blinds:** OPEN = 100 %, CLOSE = 0 %, `position` 0–100 with `state` `OPEN` above 0 and `CLOSE` at 0 (that
  spelling: the cover tile's buttons compare with it). STOP changes nothing and is never the state.
- Numbers outside a range go to its nearest end. Numbers as text count on `/set/<property>`. Anything it can't
  read changes nothing and is answered with the state as it is.

### The four places that ask

- `runControlAction`, its last check, and `requestDeviceStates` (the scene form): `takesCommands` where they asked
  `isConnected`.
- The tile's "controls need a connection" gate: `connectionStatus == connected || the manager has a pretend hub`.
  It keeps watching `connectionStatusProvider`, which redraws it on every change; the manager's own provider doesn't.
  This opens scene tiles and own tiles in the demo. A Schedule tile opens too, and says "Saved — not connected".
- The home's row in Settings: "Demo" in place of the address and the state, also when another home is the current
  one.

## Tests

1. `DemoHub`: each rule above, both topics in and out, every message fresh, `zigdash/` and `bridge/` silent,
   rubbish payloads, and two hubs that don't share state.
2. `MqttManager` with a pretend hub: an answer comes in the next turn and not inside the send, a late subscriber
   starts from it, `messages` and `commandsSent` stay silent, `isConnected` and the status stay as they are,
   sending after `dispose` does nothing. Without one: nothing sent, as today (`net_switch_test.dart` and
   `panel_tile_reliability_test.dart` unchanged).
3. Through the real path (a demo home made by `DemoService`, the real `mqttManagerProvider`):
   - a tap on the lamp's button: the state changes, the tile stays fresh, no error; the last-known store stays
     empty, and neither the rating request nor the usage count hears of it;
   - the plug off: its power tile reads 0 W, and the Devices tab shows it off;
   - Close all shutters, a scene tile, an own toggle tile, and the scene form (a real value in place of "Reading
     current state…");
   - a tile made before 2.0 (`desk_lamp`);
   - the demo's address edited to a real one: no pretend hub.
4. The tile gate: open in the demo, closed in a real home that is offline. Settings: "Demo" for the demo, address
   and state for a real home.
5. On the emulator, before and after, with screenshots: every row of the first table, Add device in the demo (it
   uses `readyForTap` when it closes), a demo home made by 3.16.2 and updated, and a real home against a test
   broker with the broker stopped (taps must still say "Not connected").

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
there, and only the demo home gets one. Going back means taking it away from the provider, one line.

## What changed in rev 2

From the review of rev 1: answers carry `demoGeneration`; they are handed out in the next turn, not inside the
send; `zigdash/` is silent too; nothing after `dispose`; the older topics are understood in commands, not only
used in answers; the tile's gate keeps watching the connection's state; `CLOSE` and not "closed"; copied states;
what each kind of device takes; and the tests for all of it. Scene runs in the demo stay counted as they are today
(the review asked to leave them out): they can be told apart, and they are the only measure of use there is.
