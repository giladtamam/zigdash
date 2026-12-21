# Devices whose name has a "/" (3.18.1)

Plan, revision 3.1, 2026-12-19. Rev 1 scored 7/10, rev 2 8/10, rev 3 8/10; §6–§8 list what changed.

## 1. The problem

A support report on 3.18.0 (168) says that commands work, but 12 of 31 devices read "Not responding" (the help bubble's count) and the sensors show no values. The same Zigbee2MQTT (2.14.4) works in other MQTT clients.

Zigbee2MQTT allows a "/" in a friendly name, to make a tree of topics. Its own docs use `kitchen/floor_light` as the example, and the state then comes on `zigbee2mqtt/kitchen/floor_light`. Three listeners on `$base/#` skip every topic whose part after the base has a "/" in it. The rule was meant to skip `/availability` and the `/set` echoes, and it also skips these devices:

| Where | What the user sees |
|---|---|
| `deviceHealthProvider`, `take()` in `devices_providers.dart` | The Devices list, the health chip on a device's page and the help bubble's counts never get such a device's state. Switches and covers are asked with `/get`, so after 15 s they read "Not responding" (this follows from the code). Sensors show nothing: `DeviceCommand.refresh` doesn't ask them. |
| `deviceStatesProvider`, same file | A new scene can't take such a device's state. |
| `wallStateEventsProvider` in `wall_sensors.dart` | The wall display doesn't wake for such a motion or door sensor. Its alarm takeover misses such a leak or smoke sensor. |

A throwaway test on the 3.18.0 code proved the first row. The states of `kitchen/relay` and `kitchen/sensor` never reached the list, while `Desk relay` and `Hall sensor` did. The rule dates from 2026-05-23 (`5bb18326`, the first Devices screen), so it is not a 3.18.0 regression.

These already handle such names, so they don't change:
- The dashboard tiles and a device page's values subscribe to their exact topic.
- The last-known store keeps by topic.
- The device registry and the battery flags use exact topics, the 3.18.0 battery row of a gate's page included.
- `commandTarget` and `isDeviceReport` already handle them.
- The Engine reads gate topics this way too. One loose end there stays out of this fix: `gatesUsedBy` (`hub/src/gates.js:913`) lets one part sit between a name and `/set`. So a rule that sends to `kitchen/relay/set` counts as using a gate named `kitchen`, which only stops the marking and errs on the safe side.
- `connect_diagnostics` takes the names from `bridge/devices`. The state topics it sees add names to its list too, and adding sub-topics there would be wrong.

**This customer's cause isn't proven.** Zigbee2MQTT's "MQTT output type" set to `attribute` gives the same picture: there is no JSON anywhere, and the 12 would simply be the devices that get asked. The reply asks about both, and also whether the dashboard tiles show values. Tiles use exact topics, so they show "/" names and don't show `attribute` output. The bug is real either way. Neither the reply nor the changelog promises that this fix answers the ticket.

## 2. The fix

One function in a new `lib/features/devices/device_topics.dart`:

```dart
/// The device or group a message under [base] reports for: the part after
/// `$base/`. Null for the bridge, availability and requests.
String? reportName(String topic, String base)
```

The rest is what comes after `$base/`, and its parts are what lies between its slashes. The function returns null when:
1. the topic isn't under `$base/`, or nothing comes after it;
2. the first part is `bridge`: the bridge's own topics (`bridge`, `bridge/devices`, `bridge/response/x`). This is close to Zigbee2MQTT's own command pattern, which refuses only a leading `bridge` (`gates.js:2258`). That pattern is a prefix check (`(?!bridge)`), so it also refuses `bridge_lamp/set`; a display rule has no need to.
   - The match is exact and on purpose, because Zigbee2MQTT writes `bridge` in lower case. So `bridge_lamp`, `Bridge/lamp`, `garden/bridge` and `hue/bridge/lamp` are reports.
   - `isDeviceReport` and the Engine's `gateTopic` refuse `bridge` in any part; the Engine does so to fail closed. A display rule has no reason to hide those devices.
   - A second Zigbee2MQTT whose base sits under this one has `x/bridge/...` topics, which get in as reports. That is harmless: nobody reads those keys, `bridge/devices` is an array (the wall takes only objects), and no bridge payload has an alarm's property. That Zigbee2MQTT's devices (`x/leak`) are reports, and they alarm the wall as any device does;
3. the rest has more than one part and its last part is `availability`. A one-part `availability` stays a report, as all three listeners take it today;
4. a part after the first is `set` or `get`. That covers `…/set`, `…/get`, `…/set/<x>` and `…/get/<x>`, and also `a/set/b`, which Zigbee2MQTT reads as device `a`, attribute `b` (its pattern is non-greedy, quoted at `gates.js:2258`). A device named `set/lamp` is a report.

Otherwise it returns the rest. A "/" alone no longer makes a sub-topic.

The three listeners use it:
- **Health** keeps its order. The `bridge/` return comes first, then its own availability branch, then `reportName`, so the availability check runs twice; that is harmless. It keeps its `m.payload.isNotEmpty` guard too. Its starting replay from `mgr.latestUnder('$base/')` goes through the same `take()`.
- **Scenes and the wall** used `startsWith('bridge')`, which also dropped a device named `bridge_lamp`. Now they don't.
- The doc comments on both providers (`devices_providers.dart:235–237`, `wall_sensors.dart:15–17`) say the new rule.

With `attribute_and_json`, the per-attribute topics (`lamp/state`, `lamp/color`) now get into these maps. Nothing shows them:
- **Health and the scene form** look up each device by its name. Nothing iterates the maps' keys: `deviceHealthFrom` goes through the devices, and `silent()`, `ask()` and the scene form look up by name.
- **The wall** takes only JSON objects. A bare value (`ON`, `true`, `21.5`) gives no event. Nothing in an attribute's object (`{"x":…,"y":…}`) wakes the wall or raises an alarm.
  - The alarm takeover reacts to any name, not only known devices (`wall_display.dart:410`). So any JSON object under the base with `water_leak: true` or `smoke: true` raises an alarm, at any depth. At depth 1 that is already so today.
- **`deviceStatesProvider`** now yields once per attribute topic, where it skipped them before, so the scene form rebuilds more often. That is harmless.
- **One gap is accepted:** `latestUnder` leaves out last-known topics with `/bridge/` in them (`mqtt_manager.dart:375`). So a device named `garden/bridge/lamp` has no starting value after a restart until it reports.
- **One name clash is accepted.** A device `living` and a device `living/temperature` share a topic under `attribute_and_json`: the bare `21.5` and the second device's JSON alternate there, so that device's state flickers to null in the list.

The rule doesn't use the device list. A message can come before the list, and a rule of "known names" would need a second pass when the list arrives; this rule needs none. Multi-level bases work, because only the `$base/` prefix is cut.

`reportName` is a third copy of the same idea, beside `isDeviceReport` (no base parameter) and `commandTarget`. Moving those onto it is for later, not this hotfix.

## 3. Tests

1. **`reportName`, as a table:**
   - These are reports: `Desk lamp`, `kitchen/relay`, `a/b/c`, `set/lamp`, `bridge_lamp`, `garden/bridge`, `x/bridge/info`.
   - These are not:
     - requests: `a/set`, `a/get`, `a/set/state`, `a/get/state`, `a/set/b`;
     - availability: `kitchen/relay/availability` (a one-part `availability` is a report);
     - the bridge: `bridge`, `bridge/devices`, `bridge/response/x`;
     - outside: `$base/` with nothing after it, the base itself, another base.
   - A base with a "/" in it (`home/z2m`) works.
2. **`deviceHealthProvider`.** The harness is `FakeHub` (`test/features/gates/fake_hub.dart`). A subclass in the test overrides `latestUnder`, which `FakeHub` doesn't have, to hand back stored messages. `deviceStateRefresherProvider` is overridden with a `DeviceStateRefresher` built with `spacing: Duration.zero`. Its `askedAt` returns `super.askedAt(t)?.subtract(20 s)`, so it answers only for the topics really asked. The real `request()` asks only the two relays: `DeviceCommand.refresh` is null for a sensor. `silent()` then counts the 15 s as passed without a clock that moves. The devices come through the real `bridgeDevicesStreamProvider`, from a retained `bridge/devices` on `FakeHub`, which is delivered after the subscription's ack. That gives an `emit()` after both the devices and the refresher are in. There are four devices: a relay and a sensor, each with and without a "/".
   - **The symptom.** The "/" relay's row reads "Not responding" before its state arrives, and not after. Neither sensor's row reads "Not responding" before its state, because sensors aren't asked. The "/" sensor's row gets its state. Both are red on 3.18.0 and green with the fix. The same holds for the two names without a "/", which pass both before and after.
   - **Availability.** With `bridge/info` turning availability on, `kitchen/relay/availability` = `{"state":"offline"}` makes the "/" relay read offline.
   - **The starting replay.** A stored state of a "/" name with generation −1 (`FakeHub`'s value saved from an earlier session) is taken and marked stale. A live one with the current generation then clears that.
   - The list has one row per device, looked up by name (`device_health.dart:126–141`). So echoes, availability and attribute topics can't show in it under any rule, and the list tests don't assert that. The table (item 1) and the keys of `deviceStatesProvider` (item 3) guard it, because there the keys are visible.
3. **`deviceStatesProvider`**, whose keys are visible:
   - These are in: `kitchen/relay`, `bridge_lamp`.
   - These are not: the `/set`, `/get` and `/set/state` echoes, `kitchen/relay/availability` and `bridge/info`.
   - Under `attribute_and_json`, `lamp`'s entry stays its JSON. `lamp/state` = `ON` comes under its own key.
4. **`wallStateEventsProvider`:**
   - A "/" motion sensor's report comes with its full name.
   - None of these comes at all: its `/set` echo, its availability (`{"state":"online"}`, a JSON object), a bare `true` on `leak/water_leak`, and `bridge/info`.
   - `lamp/color` comes, and neither wakes the wall nor raises an alarm (`wakesFor`, `alarmsIn`).
5. The full suite and `flutter analyze`.

## 4. Release

This ships as 3.18.1 (169), Android only. iOS 3.17.0 is still in review, and iOS gets its own go.

Changelog: "Devices whose Zigbee2MQTT name has a "/" in it (like kitchen/lamp) now show their state in the Devices list, in scenes and on the wall display."

Before the upload, the emulator runs against a stand-in hub with "/" names. One screenshot of the Devices list on 3.18.1 goes to the owner first.

## 5. Not in this fix

- The `attribute` output type, where Zigbee2MQTT sends no JSON. A note in the app, or reading it, comes only if this customer turns out to have it.
- Moving `isDeviceReport` and `commandTarget` onto `reportName`.
- The Engine's `gatesUsedBy` loose end (§1).

## 6. What changed since rev 1 (the first review, 7/10)

| The review's point | Where it went |
|---|---|
| The `attribute_and_json` claims had no tests | §3 items 2 and 4 |
| Edge rows of the table (`a/set/b`, `set/lamp`, `$base/`, `bridge_lamp`) | §2 rules 1–4, §3 item 1 |
| A nested `bridge` part (a second Zigbee2MQTT) | §2 rule 2: rev 2 refused `bridge` in any part; rev 3 narrowed it to the first part (§7) |
| The starting replay (last-known values, `/get` echoes) | §3 item 2 |
| This customer's cause isn't proven | §1, last paragraph |
| A third copy of the rule | §2 last paragraph, §5 |
| Stale doc comments; the `isNotEmpty` guard | §2, the three listeners |
| The Engine claim was too broad | §1 |
| The "before" screenshot isn't needed | §4 |
| The availability check runs twice | §2, the three listeners |

## 7. What changed since rev 2 (the second review, 8/10)

| The review's point | Where it went |
|---|---|
| The list tests never drove the symptom, and several couldn't fail; the real-clock reason didn't hold | §3 item 2: a refresher whose `askedAt` says 20 s ago, "Not responding" before and not after, the can't-fail assertions moved to items 1 and 3 |
| Name the harness; stored messages need generation −1 | §3 item 2: `FakeHub` with a `latestUnder` override |
| `bridge` in any part hides `garden/bridge` | §2 rule 2: the first part only, with the reasons |
| The wall alarms for any object with an alarm's property | §2, the wall |
| The `living` and `living/temperature` clash | §2, accepted |
| More rebuilds of the scene form; `connect_diagnostics` lists names too; exact `bridge` on purpose; name the "/" relay in the availability test | §2, §1, §2 rule 2, §3 item 2 |

## 8. What changed since rev 3 (the third review, 8/10)

| The review's point | Where it went |
|---|---|
| Which topics the stand-in `askedAt` answers for; sensors must not read "Not responding" | §3 item 2: the real `request()` with `askedAt` 20 s earlier, and a sensor assertion |
| Rule 3 also refused a one-part `availability` | §2 rule 3, §3 item 1 |
| Emit timing: the devices from a retained `bridge/devices` | §3 item 2 |
| Keep the `bridge/` return first in `take()` | §2, the three listeners |
| Zigbee2MQTT's pattern is a prefix check, not "the same"; `garden/bridge/lamp` after a restart | §2 rule 2, §2 the accepted gap |
