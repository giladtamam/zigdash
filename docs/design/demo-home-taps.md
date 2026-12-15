# The demo home answers taps

Status: plan, rev 1, 2026-12-15. Go for the build: 2026-12-15. Merging and releasing need their own go.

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

Each app start begins with the same home again. Nothing the demo does is saved.

## How

The demo stays **not connected**. About 60 places ask `isConnected` before they talk to a hub (the Engine, alerts,
history, hub backup, gates, People); a demo that claimed to be connected would wake all of them. Only sending gets
an answer.

**`MqttManager` gets an optional pretend hub**, a function from a command to the messages a hub would send back:

```dart
typedef PretendHub = Iterable<MqttRxMessage> Function(String topic, String payload);
```

- `takesCommands`: there is a pretend hub, or the broker is connected.
- `publishRaw`: with a pretend hub, its answers go to the subscribers and to the newest-value list, and that is all.
- `readyForTap`: where it returned `isConnected` for a manager never asked to connect, it returns `takesCommands`.

A real home has no pretend hub, so for it all three behave exactly as before. The behaviour hangs on the hub being
there, not on "never connected".

**The answers stay off `messages` and `commandsSent`.** The demo sends nothing on either today, and these listeners
rely on it: the last-known store (would save demo values), the rating request (would count the demo as two days of
working use and ask for a Play rating), the usage count of "control" (would mix demo taps with real ones), and the
offer to put a device on the home screen.

**`DemoHub`** (`demo_home.dart`) keeps the demo devices' states in memory and answers:

| Command | Answer |
|---|---|
| `<device>/set` with JSON, `<device>/set/<property>`, or plain `ON` / `OFF` / `TOGGLE` | The device's new state |
| `<device>/get` | Its state as it is (this is what the scene form waits for) |
| Any other topic | The message itself, as a broker hands it to its listeners, so own MQTT tiles work |
| Anything under `<base>/bridge/` | Nothing (pairing and rename stay as they are) |

The rules for a new state:

- `state` ON / OFF / TOGGLE. For the blinds OPEN = 100 %, CLOSE = 0 %, STOP changes nothing and never becomes the
  state.
- `brightness` above 0 turns the lamp on, 0 turns it off; turning it on again brings back the last brightness. An
  OFF in the same command wins.
- `color_temp` sets white mode. `color` arrives as `{"hex": …}` from the app's colour buttons, and is answered as
  hue and saturation with the colour mode, because the app draws a colour only from those.
- `position` 0 to 100, with the matching open or closed state.
- The plug reports 42 W when on, 0 W when off.
- Anything it can't read changes nothing.

Answers go out on the device's topic and on the older one ("desk_lamp") that demo homes made before 2.0 still use.

**Four places ask the new question:** `runControlAction` (its last check), `requestDeviceStates` (the scene form),
the tile's "controls need a connection" gate (scene tiles and own tiles), and the home's row in Settings, which says
"Demo" in place of the address and the error.

## Tests

1. `DemoHub`, each rule in the table above, both topics, and rubbish payloads.
2. `MqttManager` with a pretend hub: subscribers get the answer, a late subscriber starts from it, `messages` and
   `commandsSent` stay silent, `isConnected` and the status stay as they are. Without one: nothing sent, as today
   (`net_switch_test.dart` unchanged).
3. One widget test through the real path: a demo home made by `DemoService`, the real `mqttManagerProvider`, a tap
   on the lamp's button. The state changes, no error appears, the last-known store stays empty, and neither the
   rating request nor the usage count hears of it. The same for Close all shutters and for the scene form.
4. On the emulator, before and after, with screenshots: every row of the first table, Add device in the demo (it
   uses `readyForTap` when it closes), a demo home made by 3.1.8 and updated, and a real home against a test broker
   with the broker stopped (taps must still say "Not connected").

## Left out

- **Rename** in the demo still ends in "Zigbee2MQTT didn't answer" after 5 seconds, and **Add device** still finds
  nothing (opened in 40 of the 355 demo sessions). Both need more of a pretend Zigbee2MQTT; worth a look if the demo
  keeps its share.
- Widgets, Quick Settings and NFC tags for demo devices, alerts, History and hub backup.
- Counting taps in the demo. It would need a new field and a line in the privacy policy.

## How we will know

With today's numbers only: of the 355 sessions that opened in the demo, 136 (38 %) went to setup in the same session
and 1 finished it. I'll read the 38 % again 30 days after the release. People in the demo mostly have no hub yet, so
the goal is that the app doesn't look broken, not more finished setups.

## Risk

The change touches the path of every tap in the app. What limits it: the new code runs only when a pretend hub is
there, and only the demo home gets one. Going back means taking it away from the provider, one line.
